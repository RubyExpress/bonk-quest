# Bonk Quest First Slice Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Godot 4.7 game two people can play on two computers on the same Wi-Fi. It has tight movement, Souls-lite melee, a silly bean customizer, a co-op Boss Arena with leveling, and a PvP Brawl with bots and a shrinking ring.

**Architecture:** Game rules live in plain `RefCounted` classes under `core/`, testable without a scene: movement, combat stats, attacks, leveling, customization, boss brain, ring and bots. One reusable `Actor` scene (a CharacterBody3D) drives players, bots and minions, fed by an `InputSource` (devices for humans, brains for AI), so bots move exactly like players. Networking uses Godot's high-level multiplayer over ENet. Each peer owns its own actor's movement. The host (peer 1) owns NPCs and the boss, and decides every hit.

**Tech Stack:** Godot 4.7.2-stable, GDScript only, Jolt physics, Forward+ renderer with OpenGL fallback, ENet. No third-party addons or downloaded assets.

**Spec:** `docs/2026-11-25-first-slice-design.md`

## Global Constraints

- Engine: Godot 4.7.2-stable. Language: GDScript with static types on all function signatures.
- No third-party addons, plugins or downloaded assets. All meshes are built from primitives and shaders in code or `.tscn`.
- Targets: Windows (x86_64) and macOS (universal). Two players on the same LAN. Port `7777` UDP.
- Each peer is authoritative for its own actor's movement. Host (peer id `1`) is authoritative for hits, damage, NPCs, the boss, the ring and mode state.
- Friendly fire: off in Boss Arena, on in Brawl.
- Look: toon shading, outlines, bright palette. Nothing realistic or gritty.
- All time-based logic uses `delta`, so it behaves the same at 60 Hz and 144 Hz.
- Tests: `godot --headless --path . -s res://tests/run_tests.gd` must exit 0. Screenshots: `xvfb-run -a godot --path . -s res://tools/shoot.gd -- --scene=<res path> --frames=<n> --out=<png>`.

## Review Focus

1. **Host quits or Wi-Fi drops mid-match.** The client returns to the main menu with "Lost connection to host" and doesn't crash or freeze. (Test in Task 6: `test_client_handles_server_close`.)
2. **Wrong IP or host not running.** Joining fails within 5 s with "Couldn't reach host" instead of hanging. (Task 6: `test_join_timeout`.)
3. **Different monitor refresh rates (Mac 60 Hz vs PC 144 Hz).** Movement speed and jump height match. (Task 2: `test_framerate_independence`.)
4. **Junk or old customization data from disk or network** (missing keys, out-of-range sliders, unknown hat ids). Clamp and fall back to defaults, never crash. (Task 4: `test_from_dict_sanitizes`.)
5. **Both players die in Boss Arena, or the last two Brawl fighters die on the same tick.** The arena resets cleanly, or the round ends as a draw, and the game never gets stuck. (Task 8: `test_wipe_resets_arena`; Task 9: `test_simultaneous_death_is_draw`.)

---

## File Structure

```
project.godot                 # autoloads Net, Game; input map; Jolt; renderer
core/                         # pure rules, no scene dependencies
  movement_tuning.gd          # Resource: movement numbers
  move_state.gd  move_input.gd  movement_model.gd
  combat_stats.gd  attack_def.gd  attacks.gd  attack_runner.gd
  leveling.gd  customization.gd  part_catalog.gd
  boss_brain.gd  ring_schedule.gd  bot_brain.gd  minion_brain.gd
  actor_intent.gd  input_source.gd
actors/
  actor.tscn  actor.gd        # CharacterBody3D shared by players/bots/minions
  player_input.gd             # InputSource from keyboard/mouse/gamepad
  player_camera.gd            # third-person spring-arm camera + lock-on
  bean_rig.gd                 # builds + procedurally animates the bean from Customization
  boss.tscn  boss.gd          # Lord Quackington, giant rubber duck
combat/ hitbox.gd  hurtbox.gd  juice.gd (hit-stop, shake)
net/ net.gd                   # autoload "Net"
game/ game.gd                 # autoload "Game": local profile, current mode, scene flow
modes/ mode_base.gd  boss_arena.tscn/.gd  brawl.tscn/.gd  sandbox.tscn
ui/ main_menu.tscn/.gd  customizer.tscn/.gd  lobby.tscn/.gd  hud.tscn/.gd  theme.tres
fx/ toon.gdshader  outline.gdshader  sky.gdshader  fx_spawner.gd
audio/ sfx.gd                 # procedurally generated placeholder blips/bonks
tests/ run_tests.gd  test_case.gd  test_*.gd
tools/ shoot.gd               # screenshot harness
export_presets.cfg  README.md
```

---

### Task 1: Project skeleton, test runner, screenshot tool, look baseline

**Files:**
- Create: `project.godot`, `tests/run_tests.gd`, `tests/test_case.gd`, `tests/test_smoke.gd`, `tools/shoot.gd`, `fx/toon.gdshader`, `fx/outline.gdshader`, `fx/sky.gdshader`, `modes/sandbox.tscn`, `.gitignore` (ignore `.godot/`)

**Interfaces:**
- Produces: `TestCase` (`extends RefCounted`) with `assert_true(cond: bool, msg := "")`, `assert_eq(a, b, msg := "")`, `assert_near(a: float, b: float, tol: float, msg := "")`, and `var tree: SceneTree`. Test methods are named `test_*` and may `await`. The runner accepts `-- --only=<file stem>`.
- Produces: `fx/toon.gdshader` (uniforms `albedo: vec4`, `bands: int = 3`, `rim_strength: float = 0.4`) and `fx/outline.gdshader` (inverted-hull, uniforms `outline_color`, `thickness = 0.03`). Both use `next_pass` on actor materials.
- Produces: `tools/shoot.gd` args `--scene`, `--frames` (default 90), `--out`, and an optional `--setup=<res path to script with static func setup(root: Node) -> void>`.

- [ ] **Step 1:** Write `tests/test_smoke.gd` with `test_math_works` (`assert_eq(1 + 1, 2)`) and `test_failure_is_reported_when_expected`, which checks that `TestCase.assert_eq(1, 2)` records a failure in a throwaway instance.
- [ ] **Step 2:** Run `godot --headless --path . -s res://tests/run_tests.gd`. Expected: errors, because the runner doesn't exist yet.
- [ ] **Step 3:** Implement the runner. It globs `res://tests/test_*.gd`, runs each `test_*` method with `await`, prints `PASS name` / `FAIL name: msg`, and ends with `RESULT passed=N failed=M` and `quit(1 if failed else 0)`. In `project.godot`, set the Jolt physics engine, the Forward+ renderer, `rendering/rendering_device/fallback_to_opengl3=true`, and a 1280x720 window. Write the three shaders and `sandbox.tscn` (a 60x60 checker ground, a few ramps and boxes, the sky shader with a warm sun, glow on).
- [ ] **Step 4:** Run the tests. Expected: `RESULT passed=2 failed=0`, exit code 0. Run `shoot.gd` on the sandbox. Expected: the PNG shows banded toon lighting and outlined boxes. Look at it.
- [ ] **Step 5:** Commit `chore: project skeleton, test runner, look baseline`.

### Task 2: Movement model

**Files:** Create `core/movement_tuning.gd`, `core/move_state.gd`, `core/move_input.gd`, `core/movement_model.gd`. Test: `tests/test_movement_model.gd`.

**Interfaces:**
- `MoveState`: `velocity: Vector3`, `on_floor: bool`, `mode: int` (enum `Mode {GROUND, AIR, DODGE, SLIDE, DASH}`), `mode_time: float`, `jumps_used: int`, `dash_available: bool`, `time_since_floor: float`, `jump_buffer: float`, `facing: Vector3 = Vector3.FORWARD`, and `func is_invulnerable() -> bool`.
- `MoveInput`: `wish_dir: Vector3` (world space, length 0..1), `sprint: bool`, `jump_pressed: bool`, `dodge_pressed: bool`, `crouch_pressed: bool`, `can_sprint: bool = true`, `can_dodge: bool = true`.
- `MovementModel.step(s: MoveState, i: MoveInput, dt: float) -> Array[StringName]` mutates `s` and returns events from `&"jumped", &"double_jumped", &"dodged", &"dashed", &"slid", &"landed"`. It never touches physics. The caller sets `s.on_floor` before and applies `s.velocity` with `move_and_slide()` after.
- Tuning defaults: walk 6.0, sprint 9.5, ground accel 60, air accel 20, jump 9.0, double jump 8.0, gravity 25, fall gravity multiplier 1.6, coyote 0.12 s, jump buffer 0.12 s. Dodge: 13 m/s for 0.35 s, invulnerable for the first 0.25 s, along `wish_dir`, or backwards if there is no input. Air dash: when dodge is pressed in the air, 16 m/s for 0.18 s with no gravity, once per airtime. Slide: on the ground, when sprinting at 8 m/s or more and crouch is pressed, speed becomes `max(speed, 11)`, decays with friction 8, and ends after 0.7 s or below 4 m/s.

- [ ] **Step 1:** Write the tests in `tests/test_movement_model.gd`. Use a helper `sim(seconds, dt, input_fn)`.
  - `test_reaches_walk_speed`: horizontal speed is within 0.05 of 6.0 after 1 s.
  - `test_sprint_reaches_sprint_speed`: within 0.05 of 9.5.
  - `test_jump_from_ground`: `velocity.y == 9.0` and the events contain `jumped`.
  - `test_double_jump_once`: the second press in the air gives `double_jumped`, and a third press does nothing.
  - `test_coyote_jump`: 0.1 s after leaving the floor, a press gives `jumped` (a ground jump). At 0.2 s it gives `double_jumped`.
  - `test_jump_buffer`: a press 0.1 s before landing jumps on the landing frame.
  - `test_dodge_iframes`: `is_invulnerable()` is true at 0.1 s and false at 0.3 s, speed is near 13, and `can_dodge=false` blocks the dodge.
  - `test_air_dash_once_per_airtime`: dashes are available again after `landed`.
  - `test_slide_needs_speed`: walking and pressing crouch doesn't slide. Sprinting does, and the slide ends by 0.7 s.
  - `test_framerate_independence`: 1 s at dt=1/60 vs dt=1/144. Horizontal distance is within 2% and jump apex height is within 3%.
- [ ] **Step 2:** Run with `--only=test_movement_model`. Expected: everything fails because the classes are missing.
- [ ] **Step 3:** Implement the four files.
- [ ] **Step 4:** Run the tests. Expected: all pass.
- [ ] **Step 5:** Commit `feat: movement model`.

### Task 3: Actor, player input, camera, sandbox play

**Files:** Create `core/actor_intent.gd`, `core/input_source.gd`, `actors/actor.gd`, `actors/actor.tscn`, `actors/player_input.gd`, `actors/player_camera.gd`. Modify `project.godot` (input map) and `modes/sandbox.tscn` (spawns a local player). Test: `tests/test_actor.gd`.

**Interfaces:**
- `ActorIntent`: `move: MoveInput`, `light: bool`, `heavy: bool`, `lock_toggle: bool`, `look_delta: Vector2`.
- `InputSource` (base class): `func poll(actor: Actor, dt: float) -> ActorIntent`.
- `Actor extends CharacterBody3D`: `var source: InputSource`, `var model: MovementModel`, `var move_state: MoveState`, `var stats: CombatStats` (Task 5), `var team: int`, `var lock_target: Node3D`, `signal moved_event(e: StringName)`, and `func _physics_process(dt)`, which polls the source, steps the model, calls `move_and_slide()` and emits events. It faces `wish_dir`, or the lock target when locked.
- Input actions, keyboard/mouse plus gamepad: `move_*` (WASD / left stick), `sprint` (Shift / L3), `jump` (Space / A), `dodge` (Alt and right mouse / B), `crouch` (Ctrl / R3 tap), `attack_light` (LMB / RB), `attack_heavy` (F / RT), `lock_on` (MMB or Q / R3 hold), `pause` (Esc / Start). Mouse look plus right stick.
- `PlayerInput` converts the stick or keys into a camera-relative `wish_dir`. `PlayerCamera` uses a SpringArm3D (length 4.5, collision on) and soft lag, and while locked frames the target 30% up the screen. It captures the mouse when the window is focused and releases it on `pause` or focus loss.

- [ ] **Step 1:** Write tests in `tests/test_actor.gd`. Each test instances `actor.tscn` on a static floor in the test tree, using a scripted `InputSource` subclass.
  - `test_actor_moves_forward`: after 1 s of physics frames, the actor is more than 5 m along -Z.
  - `test_actor_jumps_and_lands`: the `landed` event arrives within 1.5 s.
  - `test_actor_faces_lock_target`.
- [ ] **Step 2:** Run the tests. Expected: they fail.
- [ ] **Step 3:** Implement the files and the input map, and wire the sandbox with a local `PlayerInput` and camera.
- [ ] **Step 4:** Run the tests and expect them to pass. Then take a screenshot of the sandbox with a setup script that holds forward and jump for 40 frames, and check that the actor is mid-air in view.
- [ ] **Step 5:** Commit `feat: actor, player input, camera`.

### Task 4: Customization data, bean rig, customizer screen

**Files:** Create `core/customization.gd`, `core/part_catalog.gd`, `actors/bean_rig.gd`, `ui/customizer.tscn`, `ui/customizer.gd`, `ui/theme.tres`, `game/game.gd` (the autoload `Game`). Test: `tests/test_customization.gd`.

**Interfaces:**
- `Customization`: `display_name: String = "Bean"` (1–16 chars, trimmed), `body_color: Color`, `head_scale: float` (0.6–2.0, default 1.0), `height: float` (0.6–1.6), `belly: float` (0.6–1.6), `hat: StringName`, `face: StringName`, `weapon: StringName`, `func to_dict() -> Dictionary`, `static func from_dict(d: Dictionary) -> Customization`, and `static func random(rng: RandomNumberGenerator) -> Customization`.
- `PartCatalog`: hats are `none, cone, viking, propeller, traffic_cone, crown, chef`. Faces are `googly, derp, angry, sleepy, shades`. Weapons are `baguette, fish, spoon, pool_noodle`. It provides `static func is_valid(kind: StringName, id: StringName) -> bool`.
- `BeanRig extends Node3D`: `func apply(c: Customization) -> void`, which builds a capsule body, a sphere head, stubby legs and arms, a face, a hat and a weapon held in the right hand, all with the toon and outline materials. It also has `func animate(speed: float, mode: int, on_floor: bool, dt: float) -> void` (waddle, squash on land, stretch on jump, roll spin on dodge), `func play_swing(phase: int, t: float) -> void` and `func flash() -> void`.
- `Game` autoload: `var profile: Customization` (loaded from and saved to `user://profile.cfg`), `func save_profile() -> void`, and `func goto(scene_path: String) -> void`.
- The customizer screen has a rotating preview of the bean, sliders and pickers for every field, a name box, Randomize, and Save & Back.

- [ ] **Step 1:** Write tests in `tests/test_customization.gd`.
  - `test_round_trip`: `from_dict(c.to_dict())` gives equal fields.
  - `test_from_dict_sanitizes`: `{head_scale: 99, hat: "bazooka", display_name: ""}` gives `head_scale 2.0`, `hat &"none"` and `display_name "Bean"`. An empty `{}` gives the defaults. Wrong types, like `head_scale: "big"`, give the defaults.
  - `test_random_is_valid`: 100 random profiles all pass `is_valid`.
  - `test_rig_apply_builds_parts`: after `apply`, the rig has child nodes named `Body`, `Head`, `Hat`, `Weapon`.
- [ ] **Step 2:** Run the tests. Expected: they fail.
- [ ] **Step 3:** Implement the files. Give the actor scene a `BeanRig` child that applies `Game.profile` for local players, and call `rig.animate` from `Actor._physics_process`.
- [ ] **Step 4:** Run the tests and expect them to pass. Take screenshots of `ui/customizer.tscn` with three different seeded random profiles, and check that the hats, faces and proportions look clearly different and funny.
- [ ] **Step 5:** Commit `feat: customization and bean rig`.

### Task 5: Combat core and juice

**Files:** Create `core/combat_stats.gd`, `core/attack_def.gd`, `core/attacks.gd`, `core/attack_runner.gd`, `combat/hitbox.gd`, `combat/hurtbox.gd`, `combat/juice.gd`, `fx/fx_spawner.gd`, `audio/sfx.gd`. Modify `actors/actor.gd` and `actors/actor.tscn`. Test: `tests/test_combat.gd`.

**Interfaces:**
- `CombatStats`: `max_health: int = 100`, `health`, `max_stamina: float = 100`, `stamina`, `regen_per_sec = 35`, `regen_delay = 0.6`, `damage_mult = 1.0`, `func spend(cost: float) -> bool` (allowed if `stamina > 0`, clamped at 0, resets the regen delay), `func tick(dt: float) -> void`, `func take_damage(amount: int, invulnerable: bool) -> int` (returns the damage applied), `func is_dead() -> bool`, `func heal_full() -> void`, and `signal died`.
- Stamina costs: sprint 12/s, dodge 20, air dash 15, light attack 12, heavy attack 25. `Actor` sets `can_dodge` and `can_sprint` from `stamina > 0`, and calls `spend` on the events.
- `AttackDef` (Resource): `id: StringName`, `damage: int`, `stamina_cost: float`, `windup`, `active`, `recovery` (seconds), `knockback: float`, `hitstop: float`, `next_light: StringName`. In `Attacks`, `light1` is 10 dmg with timings .12/.10/.22 and knockback 3, chaining to `light2`. `light2` is 10 dmg, .10/.10/.22, kb 3, chaining to `light3`. `light3` is 16 dmg, .16/.12/.35, kb 8, hitstop .08. `heavy` is 25 dmg, .40/.15/.45, kb 10, hitstop .12. Hitstop is .05 unless stated. `static func get_def(id: StringName) -> AttackDef`.
- `AttackRunner`: `func try_start(id: StringName, stats: CombatStats) -> bool`, `func buffer_light() -> void` (buffered during recovery, it chains to `next_light`), `func tick(dt: float) -> int` (returns the phase enum `IDLE, WINDUP, ACTIVE, RECOVERY`), and `var current: AttackDef`. The actor can't move-input during WINDUP and ACTIVE, except to rotate at 30% speed. A dodge cancels RECOVERY only.
- `Hitbox` (Area3D on the weapon) is enabled only in ACTIVE and hits each hurtbox once per swing. `Hurtbox` (Area3D on the actor) has `owner_actor`. On overlap, the attacker's peer calls `Net.report_hit(target_path: NodePath, attack_id: StringName)` (Task 6). Until Task 6 lands, the sandbox applies hits locally through `Juice` and `Actor.receive_hit(attack_id, from_pos: Vector3)`.
- `Juice` autoload: `func hitstop(seconds: float) -> void` (time scale 0.05, ignored if already stopped) and `func shake(strength: float, duration: float) -> void`. `FxSpawner`: `spawn(kind: StringName, pos: Vector3)` for `hit_spark, dust, land_puff, ko_stars`. `Sfx`: `play(kind: StringName, pos: Vector3)` uses AudioStreamWAV sounds generated at startup: `bonk, whoosh, boing, squeak, ko`.

- [ ] **Step 1:** Write tests in `tests/test_combat.gd`.
  - `test_spend_allows_into_zero`: with stamina at 5, `spend(20)` returns true and leaves stamina at 0. Then `spend` returns false.
  - `test_regen_after_delay`: no regen at 0.5 s, and regen at 0.6 s or later at 35/s.
  - `test_invulnerable_takes_no_damage`.
  - `test_death_signal_once`: overkill twice still emits `died` only once.
  - `test_light_combo_chains`: buffering during light1 recovery starts light2, then light3, and light3 doesn't chain.
  - `test_attack_needs_stamina`.
  - `test_phases_follow_timings`: with heavy, the phase is ACTIVE at 0.45 s and IDLE after 1.0 s.
- [ ] **Step 2:** Run the tests. Expected: they fail.
- [ ] **Step 3:** Implement. Add a training dummy actor (no source, 300 hp, respawns) to the sandbox.
- [ ] **Step 4:** Run the tests and expect them to pass. Take a screenshot mid-heavy on the dummy, and check that the swing pose, the hit spark and the dummy's flash are visible.
- [ ] **Step 5:** Commit `feat: combat core and juice`.

### Task 6: Networking, lobby, synced players

**Files:** Create `net/net.gd` (the autoload `Net`), `ui/lobby.tscn`, `ui/lobby.gd`, `modes/mode_base.gd`. Modify `actors/actor.tscn` (MultiplayerSynchronizer), `actors/actor.gd`, `combat/hitbox.gd`, `game/game.gd`. Test: `tests/test_net.gd`.

**Interfaces:**
- `Net`: `const PORT := 7777`, `const JOIN_TIMEOUT := 5.0`, `signal connected_ok`, `signal connection_failed(reason: String)`, `signal peer_joined(id: int)`, `signal peer_left(id: int)`, `signal server_closed`, `var profiles: Dictionary` (peer id to Customization dict), `func host(port := PORT) -> Error`, `func join(ip: String, port := PORT) -> Error`, `func leave() -> void`, `func is_host() -> bool`, `func local_ip_addresses() -> PackedStringArray` (shown in the lobby so the host can read out their IP), `func report_hit(target_path: NodePath, attack_id: StringName) -> void` (an RPC to the host, which validates the target exists, isn't dead, isn't invulnerable, the friendly-fire rule and a distance of 4 m or less, then calls `apply_hit.rpc(...)`), and `@rpc("authority","call_local","reliable") func apply_hit(target_path, attack_id, from_pos)`.
- On connect, each side sends its profile with `@rpc("any_peer","reliable") func submit_profile(d: Dictionary)`, which passes through `Customization.from_dict` and is then rebroadcast by the host. Failure reasons, exactly: `"Couldn't reach host"` (timeout) and `"Lost connection to host"` (server closed mid-session).
- `ModeBase extends Node3D` has a `MultiplayerSpawner` for actors, and `func spawn_player(peer_id: int, at: Vector3) -> Actor` (host only; the actor is named `str(peer_id)` with multiplayer authority `peer_id`). Remote actors get no InputSource and only interpolate the synced `position`, `rotation.y`, `move_state.mode`, `attack phase/id`. The camera attaches only to the local actor.
- Lobby: Host, or Join with an IP field and the last IP remembered. The host sees connected players with their names and colors, and a mode pick (Boss Arena / Brawl) with Start. On `server_closed`, show the reason and go back to the main menu.

- [ ] **Step 1:** Write tests in `tests/test_net.gd`. They use two `SceneMultiplayer` instances in one process on separate tree branches, with ports 17777 and up.
  - `test_host_and_join_loopback`: both sides see each other within 2 s.
  - `test_profiles_exchanged`: the client sees the host's `display_name` and the host sees the client's.
  - `test_bad_profile_sanitized`: a client submitting `{head_scale: 99}` is stored as 2.0.
  - `test_join_timeout`: joining 127.0.0.1:17999 with no host emits `connection_failed("Couldn't reach host")` within 6 s.
  - `test_client_handles_server_close`: the host leaves and the client emits `server_closed` within 3 s.
  - `test_host_rejects_far_hit`: a reported hit at more than 4 m isn't applied.
- [ ] **Step 2:** Run the tests. Expected: they fail.
- [ ] **Step 3:** Implement. Route hitbox overlaps through `Net.report_hit`. In single-player, `Net` is an offline peer and the same path applies locally.
- [ ] **Step 4:** Run the tests and expect them to pass. Then do a real two-process check: start one headless instance with `-- --autohost`, and one under xvfb with `-- --autojoin=127.0.0.1`. Take a screenshot from the client and check that two differently customized beans are visible.
- [ ] **Step 5:** Commit `feat: LAN multiplayer and lobby`.

### Task 7: Minions, leveling, HUD

**Files:** Create `core/leveling.gd`, `core/minion_brain.gd`, `ui/hud.tscn`, `ui/hud.gd`. Modify `actors/actor.gd`. Test: `tests/test_leveling.gd`, `tests/test_minion_brain.gd`.

**Interfaces:**
- `Leveling`: `level := 1`, `xp := 0`, `unspent := 0`, `static func xp_to_next(level: int) -> int` (`50 + 25 * (level - 1)`), `func add_xp(n: int) -> int` (returns the levels gained, with each level adding 1 to `unspent`), `func spend(stat: StringName) -> bool` for `&"vigor"` (+10 max hp), `&"endurance"` (+8 max stamina) and `&"strength"` (+0.08 damage multiplier), and `func apply_to(stats: CombatStats) -> void`. XP is 20 per minion and 300 for the boss, given to every living player on the host and synced.
- `MinionBrain extends InputSource`: a goblin bean (a small rig, green, 40 hp, `team=2`) that chases the nearest player within 18 m. It light-attacks within 1.8 m if it has stamina, then waits 0.8–1.4 s before its next attack, seeded. It runs only on the host, and the actors sync like any remote actor.
- HUD: health bar, stamina bar, level and XP bar, a lock-on marker, a "LEVEL UP! (+1 point)" popup with three stat buttons (also shown in the pause menu), a boss bar slot (hidden unless set), and center messages (`show_banner(text: String, seconds: float)`).

- [ ] **Step 1:** Write tests.
  - `test_xp_curve` (`xp_to_next(1) == 50`, `xp_to_next(4) == 125`).
  - `test_multi_level_gain`: 200 XP from level 1 gives 2 levels with 25 XP left over.
  - `test_spend_requires_points`.
  - `test_apply_vigor`: one point raises max_health to 110.
  - `test_minion_chases_and_attacks`: a brain with the target at 10 m outputs `wish_dir` toward it, and at 1.5 m outputs `light=true`.
  - `test_minion_cooldown`: no second attack within 0.8 s.
- [ ] **Step 2:** Run the tests. Expected: they fail.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the tests and expect them to pass. Take a screenshot of the sandbox with 3 minions and the HUD visible.
- [ ] **Step 5:** Commit `feat: minions, leveling, HUD`.

### Task 8: Boss and Boss Arena mode

**Files:** Create `core/boss_brain.gd`, `actors/boss.tscn`, `actors/boss.gd`, `modes/boss_arena.tscn`, `modes/boss_arena.gd`. Test: `tests/test_boss_brain.gd`, `tests/test_boss_arena.gd`.

**Interfaces:**
- The boss is **Lord Quackington**, a 6 m tall rubber duck with a crown, 1500 hp, scaled ×1.6 for 2 players.
- `BossBrain`: `func _init(seed: int)`, and `func choose(dist: float, hp_ratio: float, time: float) -> StringName`, which returns `&""` while on cooldown. Attacks:
  - `slam`: 0.8 s telegraph with a red ring decal, then a shockwave ring expanding to 9 m at 12 m/s for 30 dmg. You can jump or dodge through it.
  - `charge`: 0.6 s wind-up, then a 22 m/s rush along the line to the target for 25 dmg.
  - `spin`: 360° melee within 5 m for 20 dmg, 0.5 s telegraph.
  - `squeak_rain` (phase 2 only): 8 falling rubber ducklings at random spots near players, 15 dmg each, each with a shadow telegraph of 1 s.
  - Phase 2 starts below 50% hp: cooldowns ×0.7, and a "HE'S MAD NOW" banner. Selection: `spin` if dist < 5, otherwise a weighted pick of `slam`/`charge` (and `squeak_rain` in phase 2). It never picks the same attack 3 times in a row. Base cooldown 1.6 s.
  - Target: whoever damaged it most in the last 5 s, otherwise the nearest player.
- `Boss` runs on the host only. It syncs position, yaw, current attack and telegraph time, and receives hits through the same `Net.apply_hit` path (its hurtbox `owner_actor` is the boss, which exposes `stats` and `receive_hit`).
- Boss Arena: a round island arena 40 m across with pillars and low ramps (for movement play), a fog wall entry, and 4 minions at the start. The boss wakes when any player passes the entry. Players are respawned with the boss healed when all players are dead ("YOU DIED" banner for 3 s; levels are kept). On a win: "DUCK DEFEATED" banner, +300 XP, and a Return to Lobby button.

- [ ] **Step 1:** Write tests.
  - `test_spin_when_close`.
  - `test_no_triple_repeat`: over 200 choices with a fixed seed, no 3 picks in a row are the same.
  - `test_rain_only_phase2`.
  - `test_phase2_cooldown_shorter`.
  - `test_wipe_resets_arena`: a headless arena with 2 players with `health=0` resets within 3.5 s, with the boss at full hp and both players alive at the spawn.
- [ ] **Step 2:** Run the tests. Expected: they fail.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the tests and expect them to pass. Take screenshots during the slam telegraph and the charge, and check that the telegraphs read clearly (rule: you can tell what is about to hit you).
- [ ] **Step 5:** Commit `feat: Lord Quackington and Boss Arena`.

### Task 9: Brawl mode (PvP, bots, shrinking ring)

**Files:** Create `core/ring_schedule.gd`, `core/bot_brain.gd`, `modes/brawl.tscn`, `modes/brawl.gd`. Test: `tests/test_ring.gd`, `tests/test_bot_brain.gd`, `tests/test_brawl.gd`.

**Interfaces:**
- `RingSchedule`: `func _init(stages: Array)`. The default stages are `[{hold: 20, shrink: 15, to: 40}, {hold: 20, shrink: 15, to: 22}, {hold: 15, shrink: 12, to: 8}, {hold: 10, shrink: 10, to: 0}]` from a start radius of 60. It provides `func radius_at(t: float) -> float` (linear during a shrink), `func is_outside(p: Vector3, center: Vector3, t: float) -> bool`, and a constant of 8 dmg/s outside the ring.
- `BotBrain extends InputSource`: `func _init(seed: int)`. It picks a target: the nearest living other actor, re-evaluated every 1 s. When outside the ring or within 4 m of the edge, it moves toward the center first. It light-attacks within 2.2 m when stamina is above 25, and heavy-attacks with 20% chance instead. It reacts to an enemy within 3.5 m who is in WINDUP by dodging, with 35% chance. It sprints when the target is more than 8 m away and jumps over obstacles if blocked for 0.4 s. Bots use the normal `Actor` scene with random customizations. The display name is `Bot <Silly Name>` from a list of 20 names.
- Brawl: an arena 120 m across with cover, ramps and a central tower. Two players plus 6 bots, with friendly fire on. There are no respawns, and spectators follow the camera of a random living fighter. The last fighter standing wins with a "WINNER WINNER BEAN DINNER: <name>" banner. If the last fighters all die on the same tick, it's "DRAW. Everyone lost." Afterwards, there's a button to return to the lobby.

- [ ] **Step 1:** Write tests.
  - `test_ring_radius_schedule`: 60 at t=0 and t=20, 50 at t=27.5, 40 at t=35, 0 at the end.
  - `test_outside_detection`.
  - `test_bot_returns_to_ring`.
  - `test_bot_attacks_in_range`.
  - `test_bot_dodges_windup_sometimes`: with a fixed seed, it dodges in 25–45% of 200 trials.
  - `test_last_standing_wins`.
  - `test_simultaneous_death_is_draw`.
- [ ] **Step 2:** Run the tests. Expected: they fail.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the tests and expect them to pass. Then run a headless bots-only Brawl at 4× time scale and check that it finishes with a winner or a draw within 3 real minutes. Take screenshots mid-fight and of the ring.
- [ ] **Step 5:** Commit `feat: Brawl mode with bots and ring`.

### Task 10: Main menu, flow, polish, packaging

**Files:** Create `ui/main_menu.tscn`, `ui/main_menu.gd`, `export_presets.cfg`, `README.md`. Modify `project.godot` (main scene, app name "Bonk Quest", icon generated from the bean), `game/game.gd`. Test: `tests/test_flow.gd`.

**Interfaces:**
- Main menu: Play Together (goes to the lobby), Practice (single player: choose Boss Arena or Brawl with bots), Customize, and Quit. A bean with your profile bobs idly in the background.
- Pause (Esc / Start): resume, level-up points, mouse sensitivity (saved), invert Y, leave match. In multiplayer, pausing doesn't freeze the game.
- Export presets: "Windows Desktop" (x86_64, `bonk_quest.exe`) and "macOS" (universal, unsigned, `bonk_quest.app`).
- README: how to install Godot 4.7.2 and press Play, how to host and join (read out the IP shown in the lobby, and allow the firewall prompt on Mac and Windows), controls, and how to export builds later.

- [ ] **Step 1:** Write tests in `tests/test_flow.gd`.
  - `test_all_scenes_load`: every `.tscn` under `res://` instantiates without errors.
  - `test_practice_boss_arena_starts`: offline, it spawns 1 player and a boss.
  - `test_leave_match_returns_to_menu`.
- [ ] **Step 2:** Run the tests. Expected: they fail.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the full test suite and expect `failed=0`. Take screenshots of the menu, customizer, lobby, Boss Arena and Brawl, and look at them all together for a consistent look.
- [ ] **Step 5:** Commit `feat: main menu, flow, packaging`.
