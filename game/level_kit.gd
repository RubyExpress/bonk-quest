class_name LevelKit
extends RefCounted
## Builds lighting, sky and simple level geometry in code (no imported assets).

const SKY_SHADER := preload("res://fx/sky.gdshader")
const EDGE_SHADER := preload("res://fx/edge_post.gdshader")


static func setup_environment(root: Node3D, edges := true) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.58, 0.85)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15
	env.fog_enabled = true
	env.fog_light_color = Color(0.95, 0.82, 0.8)
	env.fog_density = 0.0025
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	root.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	sun.rotation_degrees = Vector3(-52, 35, 0)
	root.add_child(sun)

	if edges:
		var quad := MeshInstance3D.new()
		quad.name = "EdgePost"
		var qm := QuadMesh.new()
		qm.size = Vector2(2, 2)
		var em := ShaderMaterial.new()
		em.shader = EDGE_SHADER
		# Draw first among transparent things: this pass repaints the screen from the
		# opaque-only screen texture, so anything see-through drawn before it is erased.
		em.render_priority = Material.RENDER_PRIORITY_MIN
		qm.material = em
		quad.mesh = qm
		quad.extra_cull_margin = 16384.0
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(quad)


static func box(root: Node3D, size: Vector3, pos: Vector3, color: Color, rot_deg := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees = rot_deg
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = Toon.material(color)
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	shape.shape = bs
	body.add_child(shape)
	root.add_child(body)
	return body


static func ground(root: Node3D, size: float, color: Color) -> StaticBody3D:
	var g := box(root, Vector3(size, 1.0, size), Vector3(0, -0.5, 0), color)
	g.name = "Ground"
	(g.get_child(0) as MeshInstance3D).material_override = Toon.checker(color, 2.0)
	return g


static func ramp(root: Node3D, size: Vector3, pos: Vector3, angle_deg: float, yaw_deg: float, color: Color) -> StaticBody3D:
	return box(root, size, pos, color, Vector3(angle_deg, yaw_deg, 0))


static func cylinder(root: Node3D, radius: float, height: float, pos: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var mesh := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	mesh.mesh = cm
	mesh.material_override = Toon.material(color)
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = radius
	cs.height = height
	shape.shape = cs
	body.add_child(shape)
	root.add_child(body)
	return body
