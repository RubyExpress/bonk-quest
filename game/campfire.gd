class_name Campfire
extends Node3D
## Bean Bonfire: a ring of stones and crossed logs. Unlit it's grey and quiet; lit it has a
## bouncing cartoon flame and a warm light. Pure visuals; the mode decides when it lights.

var index := 0
var lit := false

var _flame: Node3D
var _light: OmniLight3D
var _t := 0.0


func _ready() -> void:
	for k in 8:
		var a := TAU * k / 8.0
		var stone := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.22
		sm.height = 0.34
		stone.mesh = sm
		stone.material_override = Toon.material(Color("9a93a8"), true)
		stone.position = Vector3(cos(a) * 0.75, 0.12, sin(a) * 0.75)
		add_child(stone)
	for k in 2:
		var log_mi := MeshInstance3D.new()
		log_mi.mesh = BeanRig._cyl(0.11, 1.2)
		log_mi.material_override = Toon.material(Color("8a5a33"), true)
		log_mi.position.y = 0.15
		log_mi.rotation = Vector3(PI * 0.5, k * PI * 0.5, 0)
		add_child(log_mi)
	_flame = Node3D.new()
	_flame.position.y = 0.2
	add_child(_flame)
	for layer in [[0.42, 1.1, Color("ff7a1f")], [0.26, 0.8, Color("ffd23f")]]:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = layer[0]
		cm.height = layer[1]
		cone.mesh = cm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = layer[2]
		cone.material_override = m
		cone.position.y = layer[1] * 0.5
		_flame.add_child(cone)
	_light = OmniLight3D.new()
	_light.light_color = Color("ffb35c")
	_light.light_energy = 1.6
	_light.omni_range = 6.0
	_light.position.y = 1.0
	add_child(_light)
	set_lit(lit)


func set_lit(on: bool) -> void:
	lit = on
	if _flame != null:
		_flame.visible = on
		_light.visible = on


func _process(dt: float) -> void:
	if not lit:
		return
	_t += dt
	_flame.scale = Vector3(1.0 + sin(_t * 9.0) * 0.08, 1.0 + sin(_t * 7.0 + 1.0) * 0.15, 1.0 + cos(_t * 8.0) * 0.08)
