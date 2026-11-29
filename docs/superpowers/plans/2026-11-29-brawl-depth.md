# Brawl Depth Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Upgrade Brawl in place with a bigger multi-level map, 12 fighters, weapon stats, pickups (heal, speed, Big Bonk, weapons, extra lives, Mega Mallet), extra-life respawns, pickup-seeking bots, and HUD support.

**Architecture:** Pure rule classes (`Weapons`, `PickupRules`, `BrawlRules`, `BotBrain.choose_pickup`) carry the testable logic. The host owns every pickup and life decision and broadcasts results by RPC. Pickup nodes are built identically on every peer from a fixed map layout and addressed by index, so nothing needs a spawner. Weapon stats become per-weapon variants of the existing attack defs (`"light1@spoon"`), so the existing host hit validation and replication carry them unchanged.

**Tech Stack:** Godot 4.7.2, GDScript, the existing headless test runner (`tests/run.sh`), and the screenshot harness (`tools/shoot.gd`).

**Spec:** `docs/superpowers/specs/2026-11-29-brawl-depth-design.md`

## Global Constraints

- Everything is built in code from primitives. No imported assets.
- Online is host-authoritative. Clients never apply a pickup, swap, life or respawn on their own.
- Arena radius 90 m. 12 fighters. The online human cap stays 8 (`Net.MAX_PLAYERS`).
- Weapon table (damage, speed, reach, knockback): baguette 1.0/1.0/1.0/1.0; fish 0.75/1.35/0.9/0.8; spoon 1.3/0.75/1.0/1.6; pool_noodle 0.9/1.0/1.45/0.9; mega_mallet 1.6/0.95/1.2/1.8.
- Heal +50 HP. Speed +40% move speed for 10 s. Big Bonk 1.5x damage and knockback for 10 s.
- Pickups respawn after 25 s; extra lives after 45 s. The Mega Mallet appears once, 30 s into the round. Spots outside the storm don't respawn.
- One extra life max. Respawn about 2 s after the KO, inside the storm, with about 2 s of invulnerability. No respawn once the storm radius is below 3 m.
- The full test suite stays green: `GODOT=... bash tests/run.sh` prints `RESULT ... failed=0`.

## Review Focus

1. Two fighters touching one pickup on the same tick: exactly one gets it. (Task 5: `test_one_grab_per_pickup`)
2. The KO'd fighter is the local player: after respawning, the camera returns to their own bean instead of staying on a spectated bot. (Task 6: `test_local_player_respawn_restores_camera`)
3. Everyone else dies while one fighter is waiting to respawn: no draw or win is declared until the respawn resolves. (Task 6: `test_pending_respawn_blocks_result`)
4. Swapping weapons mid-swing: the current swing finishes or cancels cleanly, with no error, and the next swing uses the new weapon. (Task 1: `test_swap_mid_swing_is_clean`)
5. A client (not the host) grabs Speed: their own simulated movement gets faster, not just the host's copy. (Task 5: `test_client_pickup_applies_on_owner`, loopback)

---

### Task 1: Weapon stats as attack variants

**Files:**
- Create: `core/weapons.gd`
- Modify: `core/attacks.gd`, `actors/actor.gd` (`_handle_attacks`, `LUNGE` lookup, new `set_weapon`), `net/net.gd` (nothing if `attack_reach` is set on the actor)
- Test: `tests/test_weapons.gd`

**Interfaces:**
- Produces: `Weapons.STATS: Dictionary` (StringName -> `{damage, speed, reach, knockback}`); `Weapons.get_stats(id: StringName) -> Dictionary` (unknown ids return baguette); `Attacks.variant(base: StringName, weapon: StringName) -> StringName` (returns `&"light1@spoon"`, or `base` for baguette); `Attacks.base_id(id: StringName) -> StringName`; `Actor.weapon: StringName`; `Actor.heavy_attack: StringName`; `Actor.set_weapon(id: StringName) -> void` (sets light/heavy ids, `attack_scale = reach`, `attack_reach = (reach - 1.0) * 1.6`, and rebuilds only the rig's weapon mesh).

- [ ] **Step 1: Write failing tests** in `tests/test_weapons.gd`:
  - `test_variant_scales_base`: `Attacks.get_def(Attacks.variant(&"light1", &"spoon"))` has damage `round(10*1.3)=13`, windup `0.12/0.75`, knockback `3.0*1.6`.
  - `test_variant_chains_stay_on_weapon`: the `next_light` of `light1@fish` is `&"light2@fish"`.
  - `test_baguette_is_base`: `Attacks.variant(&"heavy", &"baguette") == &"heavy"`.
  - `test_noodle_hit_passes_host_reach`: a noodle actor 4.9 m from its target, `Net.resolve_hit` returns true; a baguette actor at the same distance returns false.
  - `test_swap_mid_swing_is_clean`: start a light swing, call `set_weapon(&"spoon")` during the windup, tick 60 physics frames with no errors, and the next swing's `runner.current.id` is `&"light1@spoon"`.
- [ ] **Step 2: Run** `bash tests/run.sh --only=test_weapons`. Expected: the script fails to load.
- [ ] **Step 3: Implement** `Weapons`, then `Attacks.variant`. Build variants lazily in `get_def` when the id contains `@`, by scaling the base def. `next_light` maps through `variant`.
- [ ] **Step 4: Implement** `Actor.set_weapon`. Call it from `set_look` using `look.weapon`. Replace the literal `&"heavy"` in `_handle_attacks` with `heavy_attack`. Change the `LUNGE` lookup to use `Attacks.base_id`.
- [ ] **Step 5: Run** `bash tests/run.sh`. Expected: `failed=0`.
- [ ] **Step 6: Commit** with the message "Weapon stats as attack variants".

### Task 2: Buffs, heal, spawn protection, knockback multiplier

**Files:**
- Modify: `actors/actor.gd`, `net/net.gd` (`resolve_hit`, `_apply_hit`), `core/movement_tuning.gd` (none; duplicate it instead)
- Test: `tests/test_buffs.gd`

**Interfaces:**
- Produces: `Actor.buffs: Dictionary` (StringName `&"speed"` / `&"bonk"` -> seconds left); `Actor.add_buff(kind: StringName, seconds: float)`; `Actor.heal(amount: int)`; `Actor.protect_left: float`; `Actor.protect(seconds: float)`; `Actor.has_life: bool`; `Actor.hit_mult() -> float` (`stats.damage_mult * (1.5 if bonk else 1.0)`); `Actor.knock_mult() -> float`. `Net._apply_hit` gains a `kb_mult: float` argument. `Actor.receive_hit(attack_id, from_pos, mult := 1.0, attacker = null, trusted := false, kb_mult := 1.0)`.
- Speed: while `&"speed"` is active, `model.tuning` is a duplicate with `walk_speed` and `sprint_speed` x1.4. The original is restored when it expires.
- Protection: `receive_hit` returns 0 while `protect_left > 0`, even when `trusted`. `resolve_hit` rejects the hit too. The rig blinks (visibility toggles at 10 Hz) while protected.

- [ ] **Step 1: Write failing tests:**
  - `test_heal_caps_at_max`: heal 50 from 70/100 gives 100.
  - `test_speed_buff_expires`: walk speed is 8.4 during the buff and back to 6.0 after 10.1 s of ticks.
  - `test_bonk_multiplies_damage_and_knockback`: the host-resolved light1 does 15 damage, and knockback speed is 1.5x the unbuffed hit.
  - `test_protected_ignores_ring_damage`: `Net.force_hit(a, &"ring")` with `protect(2.0)` leaves health unchanged.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement** the buff ticking in `Actor._physics_process` on every peer, so timers stay aligned. Then `hit_mult`/`knock_mult` in `resolve_hit` (the attacker's), passing `kb_mult` through `_apply_hit` into `receive_hit`.
- [ ] **Step 4: Run** the full suite. Expected: `failed=0`.
- [ ] **Step 5: Commit** with the message "Buffs, heal, spawn protection".

### Task 3: Mega Mallet and weapon meshes for pickups

**Files:**
- Modify: `core/part_catalog.gd`, `actors/bean_rig.gd`
- Test: `tests/test_weapons.gd` (append)

**Interfaces:**
- Produces: `PartCatalog.PICKUP_WEAPONS := {&"mega_mallet": "Mega Mallet"}`; `PartCatalog.weapon_name(id) -> String` (covers both tables); `BeanRig.build_weapon_mesh(parent: Node3D, id: StringName) -> void` (static; used by the rig and by pickups). The Mallet is a big wooden handle with a chunky gold-banded head, outlined.
- The customizer keeps listing only `PartCatalog.WEAPONS`, so the Mallet stays out of it.

- [ ] **Step 1: Failing test** `test_mallet_builds_and_is_not_customizable`: `BeanRig.build_weapon_mesh(node, &"mega_mallet")` adds at least 2 children; `&"mega_mallet"` is not in `PartCatalog.ids(&"weapon")`; `Customization.from_dict({"weapon": "mega_mallet"}).weapon != &"mega_mallet"`.
- [ ] **Step 2: Run.** FAIL. **Step 3: Implement.** **Step 4: Run** the full suite, `failed=0`. **Step 5: Commit** with the message "Mega Mallet".

### Task 4: Big map, ring timing, 12 fighters

**Files:**
- Create: `game/brawl_map.gd`
- Modify: `modes/brawl.gd` (`build_level` calls the map; `FIGHTERS = 12`; `ARENA_RADIUS = 90.0`; `SPAWN_RADIUS = Vector2(60, 75)`), `core/ring_schedule.gd` (new `BRAWL_STAGES`; the default stays for existing tests)
- Test: `tests/test_brawl_map.gd`

**Interfaces:**
- Produces: `BrawlMap.build(root: Node3D) -> Array[Dictionary]`, the pickup spots. Each spot is `{pos: Vector3, cat: StringName, path: Array[Vector3]}`, with `cat` one of `&"heal" &"power" &"weapon" &"life" &"mallet"`. `path` holds the ground-to-spot waypoints for raised spots (empty on the ground). Spot counts: heal 10, power 4, weapon 6, life 3, mallet 1.
- `RingSchedule.BRAWL_STAGES = [{hold 25, shrink 20, to 62}, {hold 20, shrink 18, to 38}, {hold 18, shrink 15, to 18}, {hold 12, shrink 12, to 0}]`, start radius 90.
- Landmarks per the spec: a 2-story keep at the center (ground floor open, stairs, second floor, roof balcony; the mallet spot is on the roof), 3 watchtowers at about 45 m with ramps and a pickup on top, rooftop bridges between 4 tall crates, and scattered cover. The layout is seeded (fixed).

- [ ] **Step 1: Failing tests:**
  - `test_spot_counts`: the counts above.
  - `test_spots_are_on_something`: a downward ray from 0.5 m above each spot hits the floor within 1 m.
  - `test_raised_spots_have_paths`: every spot with `pos.y > 1.5` has a non-empty `path`, and each consecutive waypoint pair is under 12 m apart.
  - `test_ring_round_length`: `RingSchedule.new(RingSchedule.BRAWL_STAGES, 90.0).total_time()` is between 130 and 180.
  - `test_twelve_fighters_spawn_clear`: a practice Brawl starts with 12 fighters, every pair at least 4 m apart.
- [ ] **Step 2: Run.** FAIL. **Step 3: Implement** `BrawlMap` with `LevelKit` boxes and ramps. **Step 4: Run** the full suite, and render `tools/setups/brawl_storm.gd` plus an overhead shot to eyeball the layout. **Step 5: Commit** with the message "Big Brawl map".

### Task 5: Pickups

**Files:**
- Create: `core/pickup_rules.gd`, `game/pickup.gd`
- Modify: `modes/brawl.gd`
- Test: `tests/test_pickups.gd`

**Interfaces:**
- Produces: `PickupRules.KINDS` (`&"heal" &"speed" &"bonk" &"weapon" &"life" &"mallet"`); `PickupRules.can_take(kind: StringName, a: Actor) -> bool` (life is refused when `has_life`, heal is refused at full health, and weapon is refused when it's the same weapon); `PickupRules.roll(cat: StringName, rng) -> Dictionary` (`{kind, weapon}`; power rolls speed or bonk, and weapon rolls one of the 4 regular weapons); `PickupRules.RESPAWN := {default 25.0, life 45.0}`; `PickupRules.MALLET_DELAY := 30.0`.
- `Pickup` (Node3D): `index: int`, `kind`, `weapon`, `available: bool`, `set_contents(kind, weapon)`, `set_available(on)`, with spin, bob and glow visuals per kind.
- Brawl (host): checks each living fighter against available pickups within 1.3 m every physics tick, in a fixed order, so only one fighter gets each pickup. Then `_take.rpc(index, actor_path, kind, weapon)` (all peers hide it and apply the effect) and `_restock.rpc(index, kind, weapon)` after the respawn delay, if the spot is inside the storm. Weapon swaps call `_drop.rpc(id, pos, old_weapon)`, which creates a dynamic `Pickup` (index >= 1000, no respawn, removed after 30 s).
- Brawl exposes `pickup_list() -> Array` for bots: `{index, pos, kind, available, path}`.

- [ ] **Step 1: Failing tests:**
  - `test_can_take_rules`: the three refusals above.
  - `test_heal_pickup_heals`: in practice Brawl, set the player to 40 HP and move them onto a heal spot. After 5 physics frames they're at 90 HP and the pickup is unavailable.
  - `test_one_grab_per_pickup`: two fighters on one spot in the same frame, and exactly one gets the effect.
  - `test_weapon_swap_drops_old`: a fish pickup gives `weapon == &"fish"`, and a new available pickup holding the old weapon exists.
  - `test_no_restock_outside_storm`: a spot at radius 80 isn't restocked when the ring is at 38.
  - `test_client_pickup_applies_on_owner`: using `test_net`'s loopback helpers, the client's actor grabs speed and the client's own `model.tuning.walk_speed` is 8.4.
- [ ] **Step 2: Run.** FAIL. **Step 3: Implement** the rules, the node and the Brawl wiring. Mallet: hidden until `match_time >= 30`, then restocked once. **Step 4: Run** the full suite and render a pickup close-up. **Step 5: Commit** with the message "Brawl pickups".

### Task 6: Extra lives and round end

**Files:**
- Modify: `modes/brawl.gd`, `core/brawl_rules.gd`
- Test: `tests/test_extra_lives.gd`

**Interfaces:**
- Produces: `BrawlRules.can_respawn(ring_radius: float) -> bool` (true when radius >= 3.0); `Brawl._respawning: Dictionary` (actor -> seconds left, host). The host's `died` handler: if `has_life` and `can_respawn`, clear the life with `_set_life.rpc(path, false)` and queue the actor. After 2.0 s, pick a spot with `is_clear` inside `radius - 3`, call `revive_everywhere`, then `_protect.rpc(path, 2.0)` and show a toast. Otherwise the KO is final. The win check counts `living_fighters()` plus `_respawning` keys.
- `_update_spectator` puts the camera back on `local_actor` when it's alive again.

- [ ] **Step 1: Failing tests:**
  - `test_life_respawns_inside_storm`: the player has a life and is killed. 2.5 s later they're alive, with no life, inside the ring, and protected.
  - `test_no_life_is_final`: the round ends with the other fighter winning.
  - `test_pending_respawn_blocks_result`: everyone else dies while the player is pending, and the round isn't over until the player is back. The player then wins.
  - `test_no_respawn_when_storm_closed`: with `match_time` past the final shrink, a life doesn't save you.
  - `test_local_player_respawn_restores_camera`: `camera.target == local_actor` after the respawn.
- [ ] **Step 2: Run.** FAIL. **Step 3: Implement.** **Step 4: Run** the full suite. **Step 5: Commit** with the message "Extra lives".

### Task 7: Bots that want pickups

**Files:**
- Modify: `core/bot_brain.gd`, `modes/brawl.gd` (gives each brain `pickups_fn = pickup_list`)
- Test: `tests/test_bot_brain.gd` (append)

**Interfaces:**
- Produces: `static BotBrain.choose_pickup(health_frac: float, has_life: bool, weapon: StringName, pos: Vector3, pickups: Array, ring_radius: float, banned: Dictionary) -> int` (the index, or -1). Priority: heal when `health_frac < 0.5` and within 30 m; life (if not held) or mallet within 30 m; otherwise speed, bonk or weapon within 12 m when no fighter is within 6 m. A pickup is skipped if it lies outside `ring_radius - 4`, is banned, or is unavailable. The nearest one wins within a priority tier.
- The brain follows the pickup's `path` waypoints (advance when within 1.5 m), then the pickup itself. It bans an index for 10 s after 6 s without reaching it. The ring check still comes first, and being in melee range of an enemy still fights.

- [ ] **Step 1: Failing tests:** `test_hurt_bot_prefers_heal`, `test_bot_ignores_pickup_outside_storm`, `test_bot_skips_banned`, and `test_bot_reaches_tower_pickup` (in practice Brawl, a single bot with no enemies picks up the item on watchtower 1 within 20 s).
- [ ] **Step 2: Run.** FAIL. **Step 3: Implement.** **Step 4: Run** the full suite. **Step 5: Commit** with the message "Bots go for pickups".

### Task 8: HUD, name tags, toasts

**Files:**
- Modify: `ui/hud.gd`, `actors/actor.gd` (`_update_name_tag` shows "♥ " before the name when `has_life`), `modes/brawl.gd` (toasts)
- Test: `tests/test_pickups.gd` (append)

**Interfaces:**
- Hud: a bottom-left weapon label (`PartCatalog.weapon_name(actor.weapon)`), a row of buff bars under the stamina bar (one `HudBar` per active buff, labeled SPEED or BIG BONK and draining), and a "♥" next to the level label while `actor.has_life`. It reads the actor every frame; no new signals.
- Toasts: "Picked up <weapon>" and "EXTRA LIFE!" for the local player; "<name> grabbed the Mega Mallet!" for everyone; "EXTRA LIFE USED!" for the local player and "<name> is coming back!" for everyone else.

- [ ] **Step 1: Failing test** `test_hud_shows_weapon_and_life`: after giving the player a fish and a life, the HUD weapon label contains "Rubber Fish" and the life label is visible.
- [ ] **Step 2: Run.** FAIL. **Step 3: Implement.** **Step 4: Run** the full suite and render a HUD screenshot. **Step 5: Commit** with the message "Brawl HUD".

### Task 9: Whole-feature check

- [ ] Full suite green.
- [ ] Headless soak: run practice Brawl for 200 s of simulated time with 12 bots. The round ends with a winner, no script errors, and an average physics frame under 8 ms on this machine.
- [ ] Screenshots: overhead map, keep interior, a pickup close-up, and the HUD with a buff and a life.
- [ ] Copy changed files to Jake's project, re-export the Windows build, and push to GitHub.
