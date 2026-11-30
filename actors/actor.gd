class_name Actor
extends CharacterBody3D
## Shared body for players, bots and minions. Driven by an InputSource.

signal moved_event(e: StringName)
signal died(actor: Actor)
signal hit_landed(target: Node3D, attack_id: StringName)
signal picked_up(kind: StringName, weapon: StringName)

const TURN_SPEED := 14.0
const LOCK_RANGE := 22.0
const SPRINT_COST := 12.0
const DODGE_COST := 20.0
const DASH_COST := 15.0
const STAGGER_TIME := 0.28
const SPEED_BUFF := 1.4
const BONK_BUFF := 1.5
const LUNGE := {&"light1": 2.5, &"light2": 2.5, &"light3": 4.0, &"heavy": 5.0, &"minion_poke": 1.5}

@export var team := 1

var source: InputSource
var model := MovementModel.new()
var move_state := MoveState.new()
var stats := CombatStats.new()
var runner := AttackRunner.new()
var lock_target: Node3D
var look: Customization
var rig: BeanRig
var hitbox: Hitbox
var hurtbox: Hurtbox
var stagger_left := 0.0
var attack_scale := 1.0 ## reach multiplier (minions are small)
var light_attack: StringName = &"light1"
var heavy_attack: StringName = &"heavy"
var weapon: StringName = &"baguette"
var attack_reach := 0.0 ## extra hit distance the host allows (long weapons)
var buffs := {} ## &"speed" / &"bonk" -> seconds left (kept in step on every peer by the mode's RPCs)
var protect_left := 0.0 ## after a respawn: can't be hurt, blinks
var has_life := false ## Brawl extra life
var shield := false ## shield goblin: blocks light hits from the front
var guard_break_left := 0.0 ## after a heavy to the shield: seconds the guard stays down
var _base_tuning: MovementTuning
var name_tag: Label3D
## Who deals damage on hits: set by mode/net. Callable(attacker: Actor, target: Node3D, attack_id: StringName)
var hit_router: Callable

var _last_phase := 0

# Replicated state (written by the authority, read by everyone else).
var net_pos := Vector3.ZERO
var net_vel := Vector3.ZERO
var net_yaw := 0.0
var net_mode := 0
var net_floor := true
var net_phase := 0
var net_attack: StringName = &""
var net_progress := 0.0

@onready var visual: Node3D = $Visual


func _ready() -> void:
	add_to_group(&"actors")
	add_to_group(&"lockable")
	collision_layer = 2
	collision_mask = 1
	rig = BeanRig.new()
	rig.name = "Rig"
	visual.add_child(rig)
	set_look(look if look != null else Customization.new())
	hurtbox = Hurtbox.make(self, 0.5, 1.7, 0.85)
	add_child(hurtbox)
	hitbox = Hitbox.make(self, 0.85 * attack_scale, Vector3(0, 0.95, -1.05 * attack_scale))
	visual.add_child(hitbox)
	hitbox.hit.connect(_on_hitbox_hit)
	moved_event.connect(_on_moved_event)
	stats.died.connect(_on_died)
	_setup_sync()
	net_pos = position


func _setup_sync() -> void:
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	var cfg := SceneReplicationConfig.new()
	for prop in ["net_pos", "net_vel", "net_yaw", "net_mode", "net_floor", "net_phase", "net_attack", "net_progress"]:
		var path := NodePath(".:" + prop)
		cfg.add_property(path)
		cfg.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
		cfg.property_set_spawn(path, true)
	sync.replication_config = cfg
	sync.replication_interval = 0.0
	# Children added after set_multiplayer_authority() don't inherit it: the owner must send.
	sync.set_multiplayer_authority(get_multiplayer_authority())
	add_child(sync)


func set_look(c: Customization) -> void:
	look = c
	if light_attack == &"light1" or Attacks.base_id(light_attack) == &"light1":
		set_weapon(c.weapon)
	if rig != null:
		rig.apply(c)
		_update_name_tag()


## Swap weapons: new attack variants and reach; the current swing finishes as it started.
func set_weapon(id: StringName) -> void:
	weapon = id if Weapons.STATS.has(id) else &"baguette"
	var w := Weapons.get_stats(weapon)
	if Attacks.base_id(light_attack) == &"light1":
		light_attack = Attacks.variant(&"light1", weapon)
	heavy_attack = Attacks.variant(&"heavy", weapon)
	attack_scale = float(w.reach)
	attack_reach = Weapons.extra_reach(weapon)
	if hitbox != null:
		hitbox.position = Vector3(0, 0.95, -1.05 * attack_scale)
	if look != null:
		look.weapon = weapon
	if rig != null and rig.weapon != null:
		rig.rebuild_weapon(weapon)


func _update_name_tag() -> void:
	if name_tag == null:
		name_tag = Label3D.new()
		name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		name_tag.font_size = 48
		name_tag.outline_size = 14
		name_tag.pixel_size = 0.005
		name_tag.outline_modulate = Color(0.12, 0.08, 0.2)
		add_child(name_tag)
	name_tag.text = ("♥ " if has_life else "") + look.display_name
	name_tag.position.y = rig.top_height() + 0.15
	name_tag.visible = not is_local()


## Owner → everyone: keep stat changes (level-ups) identical on every copy.
func push_stats() -> void:
	if is_multiplayer_authority() and multiplayer.has_multiplayer_peer() and Net.is_online():
		_sync_stats.rpc(stats.max_health, stats.health, stats.max_stamina, stats.damage_mult)


@rpc("authority", "call_remote", "reliable")
func _sync_stats(max_hp: int, hp: int, max_st: float, mult: float) -> void:
	stats.max_health = max_hp
	if not stats.is_dead():
		stats.health = clampi(hp, 1, max_hp)
	stats.max_stamina = max_st
	stats.damage_mult = mult


func is_dead() -> bool:
	return stats.is_dead()


# --- pickups: buffs, heals, protection -------------------------------------

func heal(amount: int) -> void:
	if not stats.is_dead():
		stats.health = mini(stats.max_health, stats.health + amount)


## Start or refresh a timed power-up.
func add_buff(kind: StringName, seconds: float) -> void:
	buffs[kind] = seconds
	if kind == &"speed":
		_apply_speed(true)


## The shield took a hit it blocks: flash it.
func on_blocked() -> void:
	if rig != null:
		rig.flash_shield()


func on_guard_broken(seconds: float) -> void:
	guard_break_left = seconds
	if rig != null:
		rig.set_shield_down(true)


func protect(seconds: float) -> void:
	protect_left = seconds


func tick_buffs(dt: float) -> void:
	for k in buffs.keys():
		buffs[k] -= dt
		if buffs[k] <= 0.0:
			buffs.erase(k)
			if k == &"speed":
				_apply_speed(false)
	if guard_break_left > 0.0:
		guard_break_left -= dt
		if guard_break_left <= 0.0 and rig != null:
			rig.set_shield_down(false)
	if protect_left > 0.0:
		protect_left -= dt
		if rig != null:
			rig.visible = protect_left <= 0.0 or fmod(protect_left, 0.1) > 0.05


func _apply_speed(on: bool) -> void:
	if on:
		if _base_tuning == null:
			_base_tuning = model.tuning
			var t: MovementTuning = _base_tuning.duplicate()
			t.walk_speed *= SPEED_BUFF
			t.sprint_speed *= SPEED_BUFF
			model.tuning = t
	elif _base_tuning != null:
		model.tuning = _base_tuning
		_base_tuning = null


## Host → everyone: this fighter collected a pickup. Applied on every copy so the owner
## (who simulates movement) and everyone else agree. Calls claimed by anyone but the host are ignored.
@rpc("any_peer", "call_local", "reliable")
func apply_pickup(kind: StringName, weapon_id: StringName) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	match kind:
		&"heal":
			heal(PickupRules.HEAL_AMOUNT)
		&"speed", &"bonk":
			add_buff(kind, PickupRules.BUFF_TIME)
		&"life":
			has_life = true
			if name_tag != null:
				_update_name_tag()
		&"weapon", &"mallet":
			set_weapon(weapon_id)
	picked_up.emit(kind, weapon_id)


## Damage multiplier this actor's hits carry (levels and Big Bonk).
func hit_mult() -> float:
	return stats.damage_mult * (BONK_BUFF if buffs.has(&"bonk") else 1.0)


func knock_mult() -> float:
	return BONK_BUFF if buffs.has(&"bonk") else 1.0


func is_local() -> bool:
	return source != null


## A human on this machine is driving this actor.
func is_local_player() -> bool:
	return source is PlayerInput


## On the floor, as seen by whoever simulates this actor.
func grounded() -> bool:
	return is_on_floor() if is_multiplayer_authority() else net_floor


func _physics_process(dt: float) -> void:
	stats.tick(dt)
	tick_buffs(dt)
	if not is_multiplayer_authority():
		_remote_physics(dt)
		return
	_simulate(dt)
	net_pos = global_position
	net_vel = velocity
	net_yaw = visual.rotation.y
	net_mode = move_state.mode
	net_floor = move_state.on_floor
	net_phase = runner.phase
	net_attack = runner.current.id if runner.current != null else &""
	net_progress = runner.phase_progress()


## Non-authority copy: smooth toward replicated state and animate from it.
func _remote_physics(dt: float) -> void:
	var predicted := net_pos + net_vel * dt
	if global_position.distance_to(predicted) > 4.0:
		global_position = predicted # teleport on big corrections (respawns)
		reset_physics_interpolation()
	else:
		global_position = global_position.lerp(predicted, clampf(18.0 * dt, 0.0, 1.0))
	visual.rotation.y = lerp_angle(visual.rotation.y, net_yaw, clampf(18.0 * dt, 0.0, 1.0))
	move_state.mode = net_mode
	if is_dead():
		rig.body.rotation.x = lerp_angle(rig.body.rotation.x, -PI * 0.5, clampf(8.0 * dt, 0.0, 1.0))
		return
	var d := Attacks.get_def(net_attack) if net_attack != &"" else null
	if d != null and net_phase != 0:
		rig.play_swing(net_phase, net_progress, d.heavy)
	else:
		rig.play_swing(0, 0.0)
	if net_phase == AttackRunner.Phase.ACTIVE and _last_phase != AttackRunner.Phase.ACTIVE:
		Sfx.play(&"whoosh", global_position)
	_last_phase = net_phase
	rig.animate(Vector2(net_vel.x, net_vel.z).length(), net_mode, net_floor, dt)


func _simulate(dt: float) -> void:
	if is_dead():
		_dead_physics(dt)
		return
	var intent: ActorIntent = source.poll(self, dt) if source != null else ActorIntent.new()
	if intent.lock_toggle:
		toggle_lock()
	if lock_target != null and (not is_instance_valid(lock_target) or (lock_target.has_method("is_dead") and lock_target.is_dead())):
		lock_target = null

	if stagger_left > 0.0:
		stagger_left -= dt
		_stagger_physics(dt)
		return

	_handle_attacks(intent)
	var mi := intent.move
	mi.can_dodge = stats.stamina > 0.0
	mi.can_sprint = stats.stamina > 0.0
	var ph := runner.phase
	if ph == AttackRunner.Phase.WINDUP or ph == AttackRunner.Phase.ACTIVE:
		# Committed: no moving, jumping or dodging; slow turn toward the stick.
		if mi.wish_dir.length() > 0.1:
			move_state.facing = move_state.facing.slerp(mi.wish_dir.normalized(), 0.08).normalized()
		mi.wish_dir = Vector3.ZERO
		mi.jump_pressed = false
		mi.dodge_pressed = false
		mi.crouch_pressed = false
		mi.sprint = false
	elif ph == AttackRunner.Phase.RECOVERY and mi.dodge_pressed:
		runner.cancel() # dodge-cancel recovery
	elif ph == AttackRunner.Phase.RECOVERY:
		mi.wish_dir *= 0.3

	move_state.on_floor = is_on_floor()
	move_state.velocity = velocity
	var events := model.step(move_state, mi, dt)
	if mi.sprint and mi.wish_dir.length() > 0.1 and move_state.mode == MoveState.Mode.GROUND:
		stats.spend(SPRINT_COST * dt)

	var new_phase := runner.tick(dt, stats)
	if new_phase == AttackRunner.Phase.ACTIVE and _last_phase != AttackRunner.Phase.ACTIVE:
		var lunge: float = LUNGE.get(Attacks.base_id(runner.current.id), 2.0)
		move_state.velocity += move_state.facing * lunge
		Sfx.play(&"whoosh", global_position)
	_last_phase = new_phase

	velocity = move_state.velocity
	move_and_slide()
	move_state.velocity = velocity
	_update_facing(dt)
	_update_combat_visuals()
	rig.animate(Vector2(velocity.x, velocity.z).length(), move_state.mode, move_state.on_floor, dt)
	for e in events:
		moved_event.emit(e)


func _handle_attacks(intent: ActorIntent) -> void:
	var busy := move_state.mode == MoveState.Mode.DODGE or move_state.mode == MoveState.Mode.DASH
	if busy:
		return
	if intent.heavy and runner.phase == AttackRunner.Phase.IDLE:
		runner.try_start(heavy_attack, stats)
	elif intent.light:
		if runner.phase == AttackRunner.Phase.IDLE:
			runner.try_start(_light_opener(), stats)
		else:
			runner.buffer_light()


func _light_opener() -> StringName:
	return light_attack


func _update_combat_visuals() -> void:
	var active := runner.phase == AttackRunner.Phase.ACTIVE
	if runner.current != null:
		hitbox.set_radius((1.15 if runner.current.heavy else 0.85) * attack_scale)
		rig.play_swing(runner.phase, runner.phase_progress(), runner.current.heavy)
	else:
		rig.play_swing(0, 0.0)
	# Only the side that simulates this actor detects its hits.
	hitbox.update(active and is_local(), runner.swing_id)


func _stagger_physics(dt: float) -> void:
	velocity.y -= model.tuning.gravity * dt
	var h := Vector2(velocity.x, velocity.z) * exp(-5.0 * dt)
	velocity.x = h.x
	velocity.z = h.y
	move_and_slide()
	move_state.velocity = velocity
	rig.animate(0.0, MoveState.Mode.AIR, is_on_floor(), dt)


func _dead_physics(dt: float) -> void:
	velocity.y -= model.tuning.gravity * dt
	velocity.x *= exp(-4.0 * dt)
	velocity.z *= exp(-4.0 * dt)
	move_and_slide()
	rig.body.rotation.x = lerp_angle(rig.body.rotation.x, -PI * 0.5, clampf(8.0 * dt, 0.0, 1.0))


func _update_facing(dt: float) -> void:
	var dir := move_state.facing
	var busy := move_state.mode == MoveState.Mode.DODGE or move_state.mode == MoveState.Mode.DASH
	if lock_target != null and not busy:
		dir = lock_target.global_position - global_position
		if runner.phase == AttackRunner.Phase.IDLE:
			dir.y = 0.0
			if dir.length() > 0.01:
				move_state.facing = dir.normalized()
	dir.y = 0.0
	if dir.length() < 0.01:
		return
	var yaw := atan2(-dir.x, -dir.z)
	visual.rotation.y = lerp_angle(visual.rotation.y, yaw, clampf(TURN_SPEED * dt, 0.0, 1.0))


func _on_hitbox_hit(target: Node3D) -> void:
	if runner.current == null:
		return
	var id := runner.current.id
	if hit_router.is_valid():
		hit_router.call(self, target, id)
	elif target.has_method("receive_hit"):
		target.receive_hit(id, global_position, hit_mult(), self, false, knock_mult())
	hit_landed.emit(target, id)


## Applies a resolved hit (damage already validated by whoever owns hit rules).
## trusted: the host already validated this hit, so every machine applies it the same way.
func receive_hit(attack_id: StringName, from_pos: Vector3, mult := 1.0, attacker: Node3D = null, trusted := false, kb_mult := 1.0) -> int:
	var d := Attacks.get_def(attack_id)
	if d == null or is_dead() or protect_left > 0.0:
		return 0
	var invuln := false if trusted else move_state.is_invulnerable()
	var applied := stats.take_damage(int(round(d.damage * mult)), invuln)
	if applied <= 0:
		return 0
	var dir := global_position - from_pos
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else -visual.global_basis.z
	velocity = dir * d.knockback * kb_mult + Vector3.UP * (2.0 + d.knockback * 0.35)
	move_state.velocity = velocity
	stagger_left = STAGGER_TIME + (0.15 if d.heavy else 0.0)
	runner.cancel()
	rig.flash()
	var at := global_position + Vector3.UP * 1.1
	FxSpawner.spawn(&"hit_spark", at)
	if d.heavy or d.knockback >= 8.0:
		FxSpawner.popup_word(at, null, true)
	Sfx.play(&"bonk", at)
	# Hit-stop slows the whole local game, so only when I'm part of the hit.
	var mine: bool = is_local_player() or (attacker != null and attacker.has_method("is_local_player") and attacker.is_local_player())
	if mine:
		Juice.hitstop(d.hitstop)
		Juice.shake_at(at, 0.12 if d.heavy else 0.06, 0.18)
	return applied


func _on_died() -> void:
	lock_target = null
	runner.cancel()
	FxSpawner.spawn(&"ko_stars", global_position + Vector3.UP * 1.6)
	Sfx.play(&"ko", global_position)
	died.emit(self)


func revive(at: Vector3) -> void:
	stats.heal_full()
	global_position = at
	velocity = Vector3.ZERO
	move_state = MoveState.new()
	stagger_left = 0.0
	net_pos = at
	rig.body.rotation = Vector3.ZERO
	reset_physics_interpolation()


func _on_moved_event(e: StringName) -> void:
	match e:
		&"landed":
			rig.land_squash()
			FxSpawner.spawn(&"land_puff", global_position)
		&"jumped":
			rig.jump_stretch()
			Sfx.play(&"boing", global_position, 0.15)
		&"double_jumped":
			rig.jump_stretch()
			Sfx.play(&"boing", global_position, 0.05)
			FxSpawner.spawn(&"land_puff", global_position)
		&"dodged":
			stats.spend(DODGE_COST)
			Sfx.play(&"whoosh", global_position)
			FxSpawner.spawn(&"dust", global_position)
		&"dashed":
			stats.spend(DASH_COST)
			Sfx.play(&"whoosh", global_position)
		&"slid":
			FxSpawner.spawn(&"dust", global_position)


func toggle_lock() -> void:
	if lock_target != null:
		lock_target = null
		return
	lock_target = find_lock_candidate()


func find_lock_candidate() -> Node3D:
	var best: Node3D = null
	var best_score := INF
	var fwd := -visual.global_basis.z
	for n in get_tree().get_nodes_in_group(&"lockable"):
		if n == self or not (n is Node3D):
			continue
		if n.has_method("is_dead") and n.is_dead():
			continue
		if "team" in n and n.team == team and team != 0:
			continue
		var to: Vector3 = n.global_position - global_position
		var d := to.length()
		if d > LOCK_RANGE:
			continue
		var score := d * (1.5 - fwd.dot(to.normalized()))
		if score < best_score:
			best_score = score
			best = n
	return best
