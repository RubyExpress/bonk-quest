class_name BeanRig
extends Node3D
## Builds a chunky bean character from primitives and animates it procedurally.
## Node names Body, Head, Hat, Weapon are stable (tests and hitboxes rely on them).

const SKIN_DARK := 0.82
const INK := Color(0.09, 0.06, 0.14)
const WHITE := Color(0.98, 0.97, 0.95)
const FADE_SHADER := preload("res://fx/toon_fade.gdshader")

var look: Customization
var mats: Array[ShaderMaterial] = []
var fade := 1.0 ## 1 = solid; below 1 the bean is see-through (your own bean, when it hides the view)
var _outlines := {} ## ShaderMaterial -> its outline next_pass, kept while faded

var body: Node3D ## squash/stretch pivot at the feet
var torso: MeshInstance3D
var head: Node3D
var hat: Node3D
var hand: Node3D ## right hand pivot (shoulder)
var left_arm: Node3D
var legs: Array[Node3D] = []
var weapon: Node3D
var pupils: Array[Node3D] = []
var propeller: Node3D

var _phase := 0.0
var _squash := 0.0
var _squash_vel := 0.0
var _roll := -1.0
var _flash := 0.0
var _swing_x := 0.0
var _swing_target := 0.0
var _last_mode := -1
var _torso_h := 1.0
var _leg_h := 0.3


func apply(c: Customization) -> void:
	look = c
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	mats.clear()
	_outlines.clear()
	legs.clear()
	pupils.clear()
	propeller = null

	var col := c.body_color
	var dark := col * Color(SKIN_DARK, SKIN_DARK, SKIN_DARK)
	_leg_h = 0.3 * c.height
	_torso_h = 1.12 * c.height
	var torso_r := 0.34 * c.belly

	body = Node3D.new()
	body.name = "Body"
	add_child(body)

	torso = _mesh(body, _capsule(torso_r, maxf(_torso_h, torso_r * 2.0 + 0.01)), col, true)
	torso.name = "Torso"
	torso.position.y = _leg_h + _torso_h * 0.5

	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(0.16 * side * c.belly, _leg_h + 0.05, 0)
		body.add_child(leg)
		var lm := _mesh(leg, _capsule(0.11, _leg_h + 0.12), dark, true)
		lm.position.y = -(_leg_h + 0.12) * 0.5 + 0.06
		var foot := _mesh(leg, _sphere(0.14, 0.12), dark, true)
		foot.position = Vector3(0, -_leg_h, -0.06)
		legs.append(leg)

	var shoulder_y := _leg_h + _torso_h * 0.72
	left_arm = _arm(Vector3(-(torso_r + 0.06), shoulder_y, 0), dark)
	hand = _arm(Vector3(torso_r + 0.06, shoulder_y, 0), dark)
	hand.name = "Hand"

	var head_r := 0.32 * c.head_scale
	head = Node3D.new()
	head.name = "Head"
	head.position.y = _leg_h + _torso_h + head_r * 0.45
	body.add_child(head)
	_mesh(head, _sphere(head_r, head_r * 2.0), col, true)
	_build_face(c.face, head_r)
	hat = Node3D.new()
	hat.name = "Hat"
	hat.position.y = head_r * 0.82
	head.add_child(hat)
	_build_hat(c.hat, head_r)

	weapon = Node3D.new()
	weapon.name = "Weapon"
	weapon.position = Vector3(0, -0.42, -0.05)
	weapon.rotation_degrees = Vector3(-90, 0, 0)
	hand.add_child(weapon)
	_build_weapon(c.weapon)
	if fade < 1.0:
		var f := fade
		fade = 1.0
		set_fade(f)


var _shield: Node3D
var _shield_mat: ShaderMaterial


## A big wooden board carried in front (shield goblins).
func add_shield() -> void:
	_shield = Node3D.new()
	_shield.position = Vector3(0, 0.72, -0.48)
	body.add_child(_shield)
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.95, 1.05, 0.12)
	board.mesh = bm
	_shield_mat = Toon.material(Color("a8743f"), true, 0.03)
	board.material_override = _shield_mat
	mats.append(_shield_mat)
	_shield.add_child(board)
	for y in [-0.3, 0.3]:
		var band := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(1.0, 0.1, 0.14)
		band.mesh = b
		band.material_override = Toon.material(Color("9aa0ad"), true)
		band.position.y = y
		_shield.add_child(band)


func flash_shield() -> void:
	if _shield_mat == null:
		return
	_shield_mat.set_shader_parameter("flash", 0.9)
	var tw := create_tween()
	tw.tween_method(func(v): _shield_mat.set_shader_parameter("flash", v), 0.9, 0.0, 0.2)


## Guard broken: the shield droops; back up when it recovers.
func set_shield_down(down: bool) -> void:
	if _shield != null:
		_shield.rotation.x = -1.1 if down else 0.0
		_shield.position.y = 0.35 if down else 0.72


## Replace just the held weapon's mesh (weapon swaps mid-match).
func rebuild_weapon(id: StringName) -> void:
	for ch in weapon.get_children():
		weapon.remove_child(ch)
		ch.queue_free()
	_build_weapon(id)
	if fade < 1.0:
		var f := fade
		fade = 1.0
		set_fade(f)


## See-through amount for every part. Solid beans keep the cheaper opaque shader and outlines.
func set_fade(a: float) -> void:
	a = clampf(a, 0.0, 1.0)
	var was_solid := fade >= 0.999
	var solid := a >= 0.999
	fade = 1.0 if solid else a
	for m in mats:
		if solid:
			if not was_solid:
				m.shader = Toon.TOON_SHADER
				if _outlines.has(m):
					m.next_pass = _outlines[m]
		else:
			if was_solid:
				if m.next_pass != null:
					_outlines[m] = m.next_pass
					m.next_pass = null
				m.shader = FADE_SHADER
			m.set_shader_parameter("alpha", fade)


## Rough radius of the widest part (belly or head), for line-of-sight checks.
func view_radius() -> float:
	if look == null:
		return 0.5
	return maxf(0.34 * look.belly, 0.32 * look.head_scale) + 0.08


## Total visual height (for name tags, lock-on markers).
func top_height() -> float:
	if head == null:
		return 1.8
	return head.position.y + 0.32 * look.head_scale + 0.35


func land_squash(strength := 1.0) -> void:
	_squash_vel -= 6.0 * strength


func jump_stretch() -> void:
	_squash_vel += 5.0


func flash() -> void:
	_flash = 1.0


func play_swing(phase: int, t: float, heavy := false) -> void:
	# phase: 0 idle, 1 windup, 2 active, 3 recovery (AttackRunner.Phase)
	# Arm angle about X: 0 hangs down, PI points straight up (weapon then points back).
	var up := 2.9 if heavy else 2.1
	var down := 0.05 if heavy else 0.25
	match phase:
		1:
			_swing_target = lerpf(0.0, up, clampf(t, 0.0, 1.0))
		2:
			_swing_target = lerpf(up, down, clampf(t * 1.6, 0.0, 1.0))
		3:
			_swing_target = lerpf(down, 0.0, clampf(t, 0.0, 1.0))
		_:
			_swing_target = 0.0


func animate(speed: float, mode: int, on_floor: bool, dt: float) -> void:
	if body == null:
		return
	var M := MoveState.Mode
	var moving := clampf(speed / 6.0, 0.0, 1.6)
	_phase += dt * (4.0 + speed * 1.6)
	var waddle := sin(_phase) * moving

	# Squash spring.
	_squash_vel += (-_squash * 90.0 - _squash_vel * 9.0) * dt
	_squash += _squash_vel * dt
	var s := clampf(_squash, -0.4, 0.4)
	body.scale = Vector3(1.0 - s * 0.5, 1.0 + s, 1.0 - s * 0.5)

	var target_pitch := 0.0
	var target_roll := waddle * 0.12
	if mode == M.DODGE:
		if _last_mode != M.DODGE:
			_roll = 0.0
		_roll += dt / 0.35
		target_pitch = -_roll * TAU
	elif mode == M.SLIDE:
		target_pitch = 0.55
	elif mode == M.DASH:
		target_pitch = -0.5
	else:
		_roll = -1.0
		target_pitch = -0.08 * moving
	_last_mode = mode
	if mode == M.DODGE:
		body.rotation.x = target_pitch
		body.position.y = 0.45 * sin(clampf(_roll, 0.0, 1.0) * PI) * 0.6
	else:
		body.rotation.x = lerp_angle(body.rotation.x, target_pitch, clampf(14.0 * dt, 0.0, 1.0))
		body.position.y = lerpf(body.position.y, -0.25 if mode == M.SLIDE else 0.0, clampf(12.0 * dt, 0.0, 1.0))
	body.rotation.z = lerpf(body.rotation.z, target_roll, clampf(10.0 * dt, 0.0, 1.0))

	var airborne := not on_floor and mode != M.SLIDE
	for k in legs.size():
		var sign := 1.0 if k == 0 else -1.0
		var leg_target := sin(_phase) * 0.8 * moving * sign
		if airborne:
			leg_target = 0.5 * sign + sin(_phase * 2.0) * 0.4
		legs[k].rotation.x = lerpf(legs[k].rotation.x, leg_target, clampf(16.0 * dt, 0.0, 1.0))
	var arm_target := -sin(_phase) * 0.7 * moving
	if airborne:
		arm_target = 2.4 + sin(_phase * 3.0) * 0.5 # flail
	left_arm.rotation.x = lerpf(left_arm.rotation.x, arm_target, clampf(14.0 * dt, 0.0, 1.0))
	left_arm.rotation.z = lerpf(left_arm.rotation.z, -0.5 if airborne else -0.15, clampf(10.0 * dt, 0.0, 1.0))
	var right_idle := sin(_phase) * 0.5 * moving
	_swing_x = lerpf(_swing_x, _swing_target + (0.0 if _swing_target != 0.0 else right_idle), clampf(30.0 * dt, 0.0, 1.0))
	hand.rotation.x = _swing_x

	head.rotation.z = sin(_phase * 0.5) * 0.06 + waddle * 0.08
	for p in pupils:
		var home: Vector3 = p.get_meta("home")
		var jig := Vector3(sin(_phase * 1.7 + home.x * 40.0), cos(_phase * 2.3 + home.y * 30.0), 0) * 0.025 * (0.3 + moving)
		p.position = home + jig
	if propeller != null:
		propeller.rotation.y += dt * (30.0 if airborne else 8.0)

	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt * 8.0)
		for m in mats:
			m.set_shader_parameter("flash", _flash)


# --- builders -------------------------------------------------------------

func _arm(at: Vector3, color: Color) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	body.add_child(pivot)
	var m := _mesh(pivot, _capsule(0.09, 0.46), color, true)
	m.position.y = -0.2
	var fist := _mesh(pivot, _sphere(0.11, 0.22), color, true)
	fist.position.y = -0.42
	return pivot


func _build_face(face: StringName, r: float) -> void:
	var front := -r * 0.88
	var eye_y := r * 0.18
	var eye_x := r * 0.38
	match face:
		&"googly", &"angry", &"derp":
			var sizes := [0.3, 0.3]
			if face == &"derp":
				sizes = [0.36, 0.22]
			for k in 2:
				var sx := -1.0 if k == 0 else 1.0
				var er: float = r * sizes[k]
				var eye := _mesh(head, _sphere(er, er * 2.0), WHITE, true, 0.015)
				eye.position = Vector3(eye_x * sx, eye_y, front + er * 0.3)
				var pupil := Node3D.new()
				head.add_child(pupil)
				var off := Vector3(0, 0, 0)
				if face == &"derp":
					off = Vector3(0.4 * sx, 0.3 * (1 if k == 0 else -1), 0) * er
				var home := eye.position + Vector3(0, 0, -er * 0.78) + off
				pupil.set_meta("home", home)
				pupil.position = home
				_mesh(pupil, _sphere(er * 0.5, er * 0.6), INK)
				pupils.append(pupil)
				if face == &"angry":
					var brow := _mesh(head, _box(Vector3(er * 2.4, er * 0.45, er * 0.5)), INK)
					brow.position = eye.position + Vector3(0, er * 1.15, -er * 0.4)
					brow.rotation.z = 0.45 * -sx
			if face == &"derp":
				var tongue := _mesh(head, _capsule(r * 0.1, r * 0.45), Color("ff6f91"), true, 0.01)
				tongue.position = Vector3(r * 0.1, -r * 0.42, front + 0.02)
				tongue.rotation.x = 0.4
			else:
				var mouth := _mesh(head, _box(Vector3(r * 0.5, r * 0.07, r * 0.1)), INK)
				mouth.position = Vector3(0, -r * 0.38, front + r * 0.12)
		&"sleepy":
			for sx in [-1.0, 1.0]:
				var lid := _mesh(head, _box(Vector3(r * 0.42, r * 0.08, r * 0.1)), INK)
				lid.position = Vector3(eye_x * sx, eye_y, front + r * 0.06)
				lid.rotation.z = 0.15 * sx
			var o := _mesh(head, _sphere(r * 0.12, r * 0.2), INK)
			o.position = Vector3(0, -r * 0.35, front + r * 0.1)
		&"shades":
			var glasses := _mesh(head, _box(Vector3(r * 1.5, r * 0.32, r * 0.12)), INK)
			glasses.position = Vector3(0, eye_y, front - r * 0.02)
			var glint := _mesh(head, _box(Vector3(r * 0.18, r * 0.06, r * 0.02)), WHITE)
			glint.position = glasses.position + Vector3(-r * 0.4, r * 0.06, -r * 0.07)
			var smirk := _mesh(head, _box(Vector3(r * 0.45, r * 0.07, r * 0.1)), INK)
			smirk.position = Vector3(r * 0.12, -r * 0.38, front + r * 0.12)
			smirk.rotation.z = 0.25


func _build_hat(id: StringName, r: float) -> void:
	match id:
		&"cone":
			var c := _mesh(hat, _cone(r * 0.5, r * 1.5), Color("ffe14d"), true)
			c.position.y = r * 0.65
			c.rotation.z = 0.15
			var pom := _mesh(hat, _sphere(r * 0.18, r * 0.36), Color("ff5c8a"), true)
			pom.position = Vector3(-r * 0.2, r * 1.42, 0)
		&"viking":
			var dome := _mesh(hat, _sphere(r * 0.86, r * 1.0), Color("b9b6c8"), true)
			dome.position.y = -r * 0.05
			for sx in [-1.0, 1.0]:
				var horn := _mesh(hat, _cone(r * 0.2, r * 0.9), WHITE, true)
				horn.position = Vector3(r * 0.85 * sx, r * 0.35, 0)
				horn.rotation.z = -0.9 * sx
		&"propeller":
			var cap := _mesh(hat, _sphere(r * 0.78, r * 0.8), Color("5aa9ff"), true)
			cap.position.y = -r * 0.05
			var stick := _mesh(hat, _cyl(r * 0.05, r * 0.4), INK)
			stick.position.y = r * 0.45
			propeller = Node3D.new()
			propeller.position.y = r * 0.66
			hat.add_child(propeller)
			var c1 := Color("ff5c5c")
			var c2 := Color("ffe14d")
			for k in 2:
				var blade := _mesh(propeller, _box(Vector3(r * 1.4, r * 0.04, r * 0.22)), c1 if k == 0 else c2, true, 0.012)
				blade.rotation.y = k * PI * 0.5
		&"traffic_cone":
			var base := _mesh(hat, _box(Vector3(r * 1.3, r * 0.12, r * 1.3)), Color("ff7a1a"), true)
			base.position.y = 0.0
			var cone := _mesh(hat, _cone(r * 0.5, r * 1.8), Color("ff7a1a"), true)
			cone.position.y = r * 0.95
			var band := _mesh(hat, _cyl(r * 0.33, r * 0.25), WHITE)
			band.position.y = r * 0.9
		&"crown":
			var ring := _mesh(hat, _cyl(r * 0.5, r * 0.3), Color("ffd23d"), true)
			ring.position.y = r * 0.05
			for k in 5:
				var a := TAU * k / 5.0
				var spike := _mesh(hat, _cone(r * 0.12, r * 0.35), Color("ffd23d"), true, 0.012)
				spike.position = Vector3(cos(a) * r * 0.42, r * 0.35, sin(a) * r * 0.42)
			var gem := _mesh(hat, _sphere(r * 0.1, r * 0.2), Color("ff3d6e"))
			gem.position = Vector3(0, r * 0.08, -r * 0.5)
		&"chef":
			var tube := _mesh(hat, _cyl(r * 0.5, r * 0.8), WHITE, true)
			tube.position.y = r * 0.35
			var puff := _mesh(hat, _sphere(r * 0.72, r * 0.9), WHITE, true)
			puff.position.y = r * 0.95


func _build_weapon(id: StringName) -> void:
	build_weapon_mesh(weapon, id, mats)


## Builds a weapon's meshes under parent (held weapons and pickups share this).
## The handle end is at the origin and the weapon points up +Y.
static func build_weapon_mesh(parent: Node3D, id: StringName, mats_out: Array = []) -> void:
	match id:
		&"baguette":
			var b := _smesh(parent, mats_out, _capsule(0.09, 1.05), Color("e3a857"), true)
			b.position.y = 0.42
			for k in 4:
				var cut := _smesh(parent, mats_out, _box(Vector3(0.12, 0.03, 0.04)), Color("f6dca0"))
				cut.position = Vector3(0, 0.12 + k * 0.2, -0.085)
				cut.rotation.z = 0.6
		&"fish":
			var f := _smesh(parent, mats_out, _capsule(0.13, 0.75), Color("ff9a3c"), true)
			f.position.y = 0.48
			f.scale = Vector3(0.6, 1, 1)
			var tail := _smesh(parent, mats_out, _cone(0.16, 0.25), Color("ff9a3c"), true)
			tail.position.y = 0.05
			tail.rotation.x = PI
			var eye := _smesh(parent, mats_out, _sphere(0.035, 0.07), INK)
			eye.position = Vector3(0, 0.72, -0.1)
			var handle := _smesh(parent, mats_out, _cyl(0.035, 0.2), Color("5aa9ff"))
			handle.position.y = -0.05
		&"spoon":
			var handle := _smesh(parent, mats_out, _cyl(0.04, 0.8), Color("c9cbd8"), true)
			handle.position.y = 0.3
			var bowl := _smesh(parent, mats_out, _sphere(0.2, 0.4), Color("dfe1ee"), true)
			bowl.position.y = 0.82
			bowl.scale = Vector3(1, 1.3, 0.35)
		&"pool_noodle":
			var n := _smesh(parent, mats_out, _cyl(0.08, 1.3), Color("ff4fd8"), true)
			n.position.y = 0.6
		&"mega_mallet":
			var handle := _smesh(parent, mats_out, _cyl(0.05, 1.1), Color("8a5a33"), true)
			handle.position.y = 0.45
			var head := _smesh(parent, mats_out, _box(Vector3(0.62, 0.36, 0.36)), Color("c98a4b"), true, 0.03)
			head.position.y = 1.05
			for side in [-1.0, 1.0]:
				var band := _smesh(parent, mats_out, _box(Vector3(0.07, 0.4, 0.4)), Color("ffd23f"), true)
				band.position = Vector3(0.22 * side, 1.05, 0)


func _mesh(parent: Node3D, m: Mesh, color: Color, outline := false, thickness := 0.022) -> MeshInstance3D:
	return _smesh(parent, mats, m, color, outline, thickness)


static func _smesh(parent: Node3D, mats_out: Array, m: Mesh, color: Color, outline := false, thickness := 0.022) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	var mat := Toon.material(color, outline, thickness)
	mi.material_override = mat
	mats_out.append(mat)
	parent.add_child(mi)
	return mi


static func _sphere(r: float, h: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	s.radial_segments = 24
	s.rings = 12
	return s


static func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = maxf(h, r * 2.0 + 0.001)
	c.radial_segments = 20
	c.rings = 6
	return c


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func _cyl(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 20
	return c


static func _cone(r: float, h: float) -> CylinderMesh:
	var c := _cyl(r, h)
	c.top_radius = 0.0
	return c
