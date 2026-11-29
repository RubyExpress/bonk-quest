class_name FxSpawner
extends RefCounted
## One-shot cartoon effects. CPU particles so they work on every renderer.

const WORDS := ["BONK!", "WHAP!", "BOINK!", "SPLAT!", "POW!", "THWACK!", "BAP!"]


static func spawn(kind: StringName, pos: Vector3, parent: Node = null) -> void:
	if parent == null:
		parent = Engine.get_main_loop().current_scene
		if parent == null:
			return
	match kind:
		&"hit_spark":
			_burst(parent, pos, 14, Color("fff3a0"), 0.09, 7.0, 0.35, 0.0)
		&"dust":
			_burst(parent, pos, 6, Color(0.95, 0.88, 0.75, 0.9), 0.16, 1.5, 0.45, -1.0)
		&"land_puff":
			_burst(parent, pos + Vector3.UP * 0.1, 10, Color(1, 1, 1, 0.9), 0.14, 3.0, 0.4, -2.0, true)
		&"ko_stars":
			_burst(parent, pos, 8, Color("ffe14d"), 0.13, 2.5, 1.0, 1.5)
		&"shockwave":
			_burst(parent, pos + Vector3.UP * 0.2, 24, Color("ffffff"), 0.22, 10.0, 0.5, -4.0, true)


static func popup_word(pos: Vector3, parent: Node = null, big := false) -> void:
	if parent == null:
		parent = Engine.get_main_loop().current_scene
		if parent == null:
			return
	var l := Label3D.new()
	l.text = WORDS[randi() % WORDS.size()]
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 96 if big else 64
	l.outline_size = 24
	l.modulate = Color("ffe14d") if big else Color("ffffff")
	l.outline_modulate = Color(0.12, 0.08, 0.2)
	l.pixel_size = 0.006
	parent.add_child(l)
	l.global_position = pos + Vector3(randf_range(-0.3, 0.3), 0.4, 0)
	l.rotation.z = randf_range(-0.3, 0.3)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "global_position", l.global_position + Vector3.UP * 1.0, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "scale", Vector3.ONE * 1.3, 0.12).from(Vector3.ONE * 0.3)
	tw.tween_property(l, "modulate:a", 0.0, 0.25).set_delay(0.45)
	tw.chain().tween_callback(l.queue_free)


static func _burst(parent: Node, pos: Vector3, amount: int, color: Color, size: float, speed: float,
		life: float, gravity_y: float, flat := false) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 90.0 if flat else 180.0
	p.flatness = 0.9 if flat else 0.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, gravity_y, 0)
	p.damping_min = speed * 0.8
	p.damping_max = speed * 1.2
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	var m := SphereMesh.new()
	m.radius = size
	m.height = size * 2.0
	m.radial_segments = 8
	m.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material = mat
	p.mesh = m
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)
