class_name Boss
extends CharacterBody3D
## Lord Quackington: a 6 m rubber duck with a crown. Host runs the brain and damage;
## every peer plays telegraphs from _begin_attack RPCs and follows replicated position.

signal defeated
signal enraged

const BASE_HP := 1500
const WALK := 3.2
const SLAM_RADIUS := 9.0
const SLAM_SPEED := 12.0
const CHARGE_SPEED := 22.0
const SPIN_RADIUS := 5.0
const RAIN_COUNT := 8
const RAIN_RADIUS := 1.7
const YELLOW := Color("ffd84a")
const ORANGE := Color("ff8a1f")

var team := 2
var hit_radius := 2.3 ## targets this big are easier to reach
var attack_reach := 60.0 ## host-trusted: boss attacks are area attacks
var lock_height := 3.2
var stats := CombatStats.new()
var brain := BossBrain.new(1234)
var awake := false
var home := Vector3.ZERO
var arena_radius := 19.0

var net_pos := Vector3.ZERO
var net_yaw := 0.0

var _time := 0.0
var _attack: StringName = &""
var _attack_t := 0.0
var _target: Node3D
var _dir := Vector3.FORWARD
var _hit_ids := {}
var _damage_log: Array = [] ## [time, attacker, amount]
var _rain_spots: Array = []
var _rain_done := false
var _enraged := false

var visual: Node3D
var body_pivot: Node3D
var mats: Array[ShaderMaterial] = []
var _flash := 0.0
var _squash := 0.0
var _telegraphs: Array[Node3D] = []


func _ready() -> void:
	add_to_group(&"lockable")
	add_to_group(&"bosses")
	collision_layer = 2
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 2.0
	cap.height = 5.0
	cs.shape = cap
	cs.position.y = 2.5
	add_child(cs)
	add_child(Hurtbox.make(self, 2.3, 5.6, 2.8))
	_build_duck()
	stats.died.connect(_on_died)
	home = position
	net_pos = position
	var sync := MultiplayerSynchronizer.new()
	var cfg := SceneReplicationConfig.new()
	for prop in ["net_pos", "net_yaw"]:
		var path := NodePath(".:" + prop)
		cfg.add_property(path)
		cfg.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
		cfg.property_set_spawn(path, true)
	sync.replication_config = cfg
	add_child(sync)


func set_player_count(n: int) -> void:
	stats.max_health = int(BASE_HP * (1.0 + 0.6 * maxi(n - 1, 0)))
	stats.heal_full()


func is_dead() -> bool:
	return stats.is_dead()


func note_attacker(attacker: Node3D, amount: int) -> void:
	if attacker != null:
		_damage_log.append([_time, attacker, amount])


## Players hit the boss through the normal hit path.
func receive_hit(attack_id: StringName, from_pos: Vector3, mult := 1.0, attacker: Node3D = null, _trusted := false, _kb_mult := 1.0) -> int:
	var d := Attacks.get_def(attack_id)
	if d == null or is_dead():
		return 0
	var applied := stats.take_damage(int(round(d.damage * mult)), false)
	if applied > 0:
		_flash = 1.0
		_squash = 0.12
		var at := from_pos.lerp(global_position + Vector3.UP * 2.5, 0.6)
		FxSpawner.spawn(&"hit_spark", at)
		Sfx.play(&"squeak", at, 0.25)
		if d.heavy:
			FxSpawner.popup_word(at, null, true)
		if attacker != null and attacker.has_method("is_local_player") and attacker.is_local_player():
			Juice.hitstop(d.hitstop * 0.7)
		if not awake and multiplayer.is_server():
			wake()
	return applied


func wake() -> void:
	if awake:
		return
	if multiplayer.is_server():
		_wake.rpc()


@rpc("authority", "call_local", "reliable")
func _wake() -> void:
	awake = true
	brain.next_time = _time + 1.5
	Sfx.play(&"quack", global_position, 0.0)


## Host: full heal, back to the middle, asleep.
func reset() -> void:
	_reset.rpc()


@rpc("authority", "call_local", "reliable")
func _reset() -> void:
	stats.heal_full()
	awake = false
	_attack = &""
	_enraged = false
	brain = BossBrain.new(1234)
	global_position = home
	net_pos = home
	velocity = Vector3.ZERO
	body_pivot.rotation = Vector3.ZERO
	_clear_telegraphs()
	reset_physics_interpolation()


func _physics_process(dt: float) -> void:
	_time += dt
	_animate(dt)
	if not multiplayer.is_server():
		global_position = global_position.lerp(net_pos, clampf(14.0 * dt, 0.0, 1.0))
		visual.rotation.y = lerp_angle(visual.rotation.y, net_yaw, clampf(10.0 * dt, 0.0, 1.0))
		if _attack != &"":
			_attack_t += dt
		_update_attack_fx(dt)
		return
	if is_dead():
		return
	velocity.y -= 25.0 * dt
	if awake:
		_think(dt)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	move_and_slide()
	# Never leave the island.
	var flat := Vector3(global_position.x, 0, global_position.z) - Vector3(home.x, 0, home.z)
	if flat.length() > arena_radius - 2.0:
		var clamped := home + flat.normalized() * (arena_radius - 2.0)
		global_position = Vector3(clamped.x, global_position.y, clamped.z)
		if _attack == &"charge":
			_end_attack()
	net_pos = global_position
	net_yaw = visual.rotation.y
	_update_attack_fx(dt)


func _think(dt: float) -> void:
	_target = _pick_target()
	if _target == null:
		velocity.x = 0.0
		velocity.z = 0.0
		return
	if not _enraged and stats.health < stats.max_health * 0.5:
		_enraged = true
		enraged.emit()
	var to := _target.global_position - global_position
	to.y = 0.0
	if _attack == &"":
		_face(to, dt, 4.0)
		var d := to.length()
		if d > SPIN_RADIUS - 1.0:
			var v := to.normalized() * WALK * (1.3 if brain.phase2 else 1.0)
			velocity.x = v.x
			velocity.z = v.z
		else:
			velocity.x = 0.0
			velocity.z = 0.0
		var pick := brain.choose(d, float(stats.health) / stats.max_health, _time)
		if pick != &"":
			var data := {}
			match pick:
				&"charge", &"slam":
					data = {"dir": to.normalized() if to.length() > 0.1 else -visual.global_basis.z}
				&"squeak_rain":
					data = {"spots": _rain_targets()}
			_begin_attack.rpc(pick, data)
	else:
		_run_attack(dt, to)


func _pick_target() -> Node3D:
	# Whoever hurt us most in the last 5 s, else the nearest living player.
	while not _damage_log.is_empty() and _time - _damage_log[0][0] > 5.0:
		_damage_log.pop_front()
	var totals := {}
	for e in _damage_log:
		var a = e[1] # untyped: may be a freed player who left
		if is_instance_valid(a) and not (a.has_method("is_dead") and a.is_dead()):
			totals[a] = totals.get(a, 0) + e[2]
	var best: Node3D = null
	var best_v := 0
	for a in totals:
		if totals[a] > best_v:
			best_v = totals[a]
			best = a
	if best != null:
		return best
	var nearest: Node3D = null
	var nd := INF
	for p in get_tree().get_nodes_in_group(&"players"):
		if p is Node3D and not p.is_dead():
			var d: float = p.global_position.distance_to(global_position)
			if d < nd:
				nd = d
				nearest = p
	return nearest


func _rain_targets() -> Array:
	var spots := []
	var ps := get_tree().get_nodes_in_group(&"players").filter(func(p): return not p.is_dead())
	for i in RAIN_COUNT:
		var base: Vector3 = ps[i % ps.size()].global_position if ps.size() > 0 else global_position
		var off := Vector3(randf_range(-4.5, 4.5), 0, randf_range(-4.5, 4.5))
		if i < ps.size():
			off *= 0.2 # one lands right on each player
		var p := base + off
		p.y = 0.0
		spots.append(p)
	return spots


@rpc("authority", "call_local", "reliable")
func _begin_attack(attack: StringName, data: Dictionary) -> void:
	_attack = attack
	_attack_t = 0.0
	_hit_ids = {}
	_clear_telegraphs()
	match attack:
		&"slam":
			_telegraphs.append(_ring_decal(global_position, SLAM_RADIUS, Color(1, 0.2, 0.25, 0.35)))
			Sfx.play(&"quack", global_position, 0.0)
		&"charge":
			_dir = data.get("dir", Vector3.FORWARD)
			_telegraphs.append(_lane_decal(global_position, _dir, 26.0))
		&"spin":
			_telegraphs.append(_ring_decal(global_position, SPIN_RADIUS, Color(1, 0.5, 0.1, 0.35)))
		&"squeak_rain":
			_rain_spots = data.get("spots", [])
			_rain_done = false
			for s in _rain_spots:
				_telegraphs.append(_ring_decal(s, RAIN_RADIUS, Color(0.1, 0.05, 0.2, 0.45)))
			Sfx.play(&"quack", global_position, 0.0)


func _run_attack(dt: float, to: Vector3) -> void:
	_attack_t += dt
	match _attack:
		&"slam":
			velocity.x = 0.0
			velocity.z = 0.0
			if _attack_t >= 0.8:
				var r := (_attack_t - 0.8) * SLAM_SPEED
				for p in _living_players():
					var d := _flat_dist(p)
					if absf(d - r) < 0.9 and p.grounded():
						_hit(p, &"boss_slam")
				if r > SLAM_RADIUS:
					_end_attack()
		&"charge":
			if _attack_t < 0.6:
				velocity.x = 0.0
				velocity.z = 0.0
				_face(_dir, dt, 10.0)
			elif _attack_t < 1.9:
				velocity.x = _dir.x * CHARGE_SPEED
				velocity.z = _dir.z * CHARGE_SPEED
				for p in _living_players():
					if _flat_dist(p) < 3.0:
						_hit(p, &"boss_charge")
				if get_slide_collision_count() > 0 and _attack_t > 0.8:
					for i in get_slide_collision_count():
						var n := get_slide_collision(i).get_normal()
						if absf(n.y) < 0.5:
							Juice.shake_at(global_position, 0.3, 0.4, 30.0)
							_end_attack()
							return
			else:
				_end_attack()
		&"spin":
			velocity.x = 0.0
			velocity.z = 0.0
			if _attack_t >= 0.5:
				for p in _living_players():
					if _flat_dist(p) < SPIN_RADIUS:
						_hit(p, &"boss_spin")
			if _attack_t >= 1.1:
				_end_attack()
		&"squeak_rain":
			velocity.x = 0.0
			velocity.z = 0.0
			_face(to, dt, 3.0)
			if _attack_t >= 1.0 and not _rain_done:
				_rain_done = true
				for s in _rain_spots:
					for p in _living_players():
						var d := Vector2(p.global_position.x - s.x, p.global_position.z - s.z).length()
						if d < RAIN_RADIUS:
							_hit(p, &"boss_duckling")
			if _attack_t >= 2.4:
				_end_attack()


func _end_attack() -> void:
	_end.rpc()


@rpc("authority", "call_local", "reliable")
func _end() -> void:
	_attack = &""
	_clear_telegraphs()


func _hit(p: Node3D, id: StringName) -> void:
	var key := p.get_instance_id()
	if _hit_ids.has(key):
		return
	_hit_ids[key] = true
	Net.resolve_hit(self, p, id)


func _living_players() -> Array:
	return get_tree().get_nodes_in_group(&"players").filter(func(p): return p is Actor and not p.is_dead())


func _flat_dist(p: Node3D) -> float:
	return Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length()


func _face(dir: Vector3, dt: float, speed: float) -> void:
	if dir.length() < 0.01:
		return
	var yaw := atan2(-dir.x, -dir.z)
	visual.rotation.y = lerp_angle(visual.rotation.y, yaw, clampf(speed * dt, 0.0, 1.0))


func _on_died() -> void:
	_clear_telegraphs()
	_attack = &""
	FxSpawner.spawn(&"ko_stars", global_position + Vector3.UP * 6.0)
	FxSpawner.spawn(&"shockwave", global_position)
	Sfx.play(&"ko", global_position, 0.0)
	Sfx.play(&"quack", global_position, 0.0)
	defeated.emit()


# --- visuals ------------------------------------------------------------------

func _update_attack_fx(_dt: float) -> void:
	match _attack:
		&"slam":
			if _attack_t >= 0.8:
				if _telegraphs.size() == 1:
					FxSpawner.spawn(&"shockwave", global_position)
					Juice.shake_at(global_position, 0.35, 0.35, 25.0)
					Sfx.play(&"bonk", global_position, 0.0)
					_squash = -0.35
					_telegraphs.append(_ring_wave(global_position))
				var wave: Node3D = _telegraphs[-1]
				var r := (_attack_t - 0.8) * SLAM_SPEED
				wave.scale = Vector3(r, 1.0, r)
			else:
				_squash = lerpf(_squash, 0.25, 0.1) # crouch before the jump
		&"charge":
			if _attack_t < 0.6:
				visual.position.x = sin(_time * 60.0) * 0.08
			else:
				visual.position.x = 0.0
				if fmod(_attack_t, 0.12) < 0.02:
					FxSpawner.spawn(&"dust", global_position)
		&"spin":
			if _attack_t >= 0.5:
				body_pivot.rotation.y += 0.6
			else:
				_flash = maxf(_flash, 0.4 * (1.0 if fmod(_attack_t, 0.16) < 0.08 else 0.0))
		&"squeak_rain":
			if _attack_t >= 1.0 and _telegraphs.size() == _rain_spots.size():
				for s in _rain_spots:
					_telegraphs.append(_duckling(s))
					FxSpawner.spawn(&"land_puff", s)
				Sfx.play(&"squeak", global_position, 0.3)
		_:
			visual.position.x = 0.0
			body_pivot.rotation.y = lerp_angle(body_pivot.rotation.y, 0.0, 0.2)


func _animate(dt: float) -> void:
	_squash = lerpf(_squash, 0.0, clampf(6.0 * dt, 0.0, 1.0))
	var bob := sin(_time * (5.0 if awake else 1.5)) * (0.06 if awake else 0.03)
	body_pivot.scale = Vector3(1.0 + _squash * 0.6, 1.0 - _squash + bob, 1.0 + _squash * 0.6)
	if is_dead():
		body_pivot.rotation.z = lerpf(body_pivot.rotation.z, PI * 0.5, clampf(3.0 * dt, 0.0, 1.0))
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt * 6.0)
	for m in mats:
		m.set_shader_parameter("flash", _flash)


func _build_duck() -> void:
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	body_pivot = Node3D.new()
	visual.add_child(body_pivot)
	var body := _part(BeanRig._sphere(2.4, 3.4), YELLOW, Vector3(0, 1.9, 0.3), 0.06)
	body.scale = Vector3(1.0, 0.9, 1.25)
	var tail := _part(BeanRig._cone(0.9, 1.6), YELLOW, Vector3(0, 2.8, 2.9), 0.05)
	tail.rotation_degrees = Vector3(-60, 0, 0)
	var head := _part(BeanRig._sphere(1.55, 3.1), YELLOW, Vector3(0, 4.6, -1.0), 0.06)
	var beak := _part(BeanRig._sphere(0.95, 0.8), ORANGE, Vector3(0, 4.25, -2.4), 0.05)
	beak.scale = Vector3(1.2, 0.7, 1.3)
	var beak2 := _part(BeanRig._sphere(0.8, 0.6), ORANGE.darkened(0.1), Vector3(0, 3.9, -2.2), 0.05)
	beak2.scale = Vector3(1.0, 0.6, 1.2)
	for sx in [-1.0, 1.0]:
		var eye := _part(BeanRig._sphere(0.42, 0.84), Color.WHITE, Vector3(0.65 * sx, 5.05, -2.15), 0.04)
		var pupil := _part(BeanRig._sphere(0.2, 0.3), BeanRig.INK, Vector3(0.62 * sx, 5.0, -2.52))
		pupil.scale = Vector3(1, 1, 0.5)
		var brow := _part(BeanRig._box(Vector3(0.7, 0.14, 0.2)), BeanRig.INK, Vector3(0.65 * sx, 5.55, -2.25))
		brow.rotation.z = 0.35 * -sx
		var wing := _part(BeanRig._sphere(0.9, 1.8), YELLOW.darkened(0.08), Vector3(2.2 * sx, 2.1, 0.4), 0.05)
		wing.scale = Vector3(0.35, 0.8, 1.2)
	var crown := Node3D.new()
	crown.position = Vector3(0, 6.0, -0.9)
	crown.rotation.z = 0.18
	body_pivot.add_child(crown)
	var band := MeshInstance3D.new()
	band.mesh = BeanRig._cyl(0.75, 0.45)
	_mat(band, Color("ffc21a"), 0.04)
	crown.add_child(band)
	for k in 5:
		var a := TAU * k / 5.0
		var spike := MeshInstance3D.new()
		spike.mesh = BeanRig._cone(0.2, 0.6)
		spike.position = Vector3(cos(a) * 0.62, 0.5, sin(a) * 0.62)
		_mat(spike, Color("ffc21a"), 0.03)
		crown.add_child(spike)
	var gem := MeshInstance3D.new()
	gem.mesh = BeanRig._sphere(0.15, 0.3)
	gem.position = Vector3(0, 0.05, -0.78)
	_mat(gem, Color("ff3d6e"))
	crown.add_child(gem)


func _part(mesh: Mesh, color: Color, pos: Vector3, outline := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	_mat(mi, color, outline)
	body_pivot.add_child(mi)
	return mi


func _mat(mi: MeshInstance3D, color: Color, outline := 0.0) -> void:
	var m := Toon.material(color, outline > 0.0, outline)
	mi.material_override = m
	mats.append(m)


func _ring_decal(at: Vector3, radius: float, color: Color) -> Node3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = 0.05
	c.radial_segments = 48
	mi.mesh = c
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.no_depth_test = false
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(mi)
	mi.global_position = Vector3(at.x, 0.06, at.z)
	var tw := mi.create_tween().set_loops()
	tw.tween_property(m, "albedo_color:a", color.a * 1.8, 0.15)
	tw.tween_property(m, "albedo_color:a", color.a, 0.15)
	return mi


func _lane_decal(at: Vector3, dir: Vector3, length: float) -> Node3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(4.5, 0.05, length)
	mi.mesh = b
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1, 0.2, 0.25, 0.35)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(mi)
	var center := at + dir.normalized() * length * 0.5
	mi.global_position = Vector3(center.x, 0.07, center.z)
	mi.rotation.y = atan2(dir.x, dir.z)
	return mi


func _ring_wave(at: Vector3) -> Node3D:
	var mi := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.92
	t.outer_radius = 1.0
	t.rings = 48
	mi.mesh = t
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1, 1, 1)
	mi.material_override = m
	get_parent().add_child(mi)
	mi.global_position = Vector3(at.x, 0.35, at.z)
	return mi


func _duckling(at: Vector3) -> Node3D:
	var root := Node3D.new()
	get_parent().add_child(root)
	root.global_position = Vector3(at.x, 0.0, at.z)
	var b := MeshInstance3D.new()
	b.mesh = BeanRig._sphere(0.5, 0.8)
	b.position.y = 0.4
	b.material_override = Toon.material(YELLOW, true, 0.03)
	root.add_child(b)
	var h := MeshInstance3D.new()
	h.mesh = BeanRig._sphere(0.32, 0.64)
	h.position = Vector3(0, 0.95, -0.2)
	h.material_override = Toon.material(YELLOW, true, 0.03)
	root.add_child(h)
	var bk := MeshInstance3D.new()
	bk.mesh = BeanRig._sphere(0.16, 0.12)
	bk.position = Vector3(0, 0.9, -0.52)
	bk.material_override = Toon.material(ORANGE)
	root.add_child(bk)
	root.rotation.y = randf() * TAU
	var tw := root.create_tween()
	tw.tween_property(root, "scale", Vector3(1.4, 0.6, 1.4), 0.08).from(Vector3(0.6, 1.6, 0.6))
	tw.tween_property(root, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_BACK)
	return root


func _clear_telegraphs() -> void:
	for t in _telegraphs:
		if is_instance_valid(t):
			t.queue_free()
	_telegraphs.clear()
