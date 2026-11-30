class_name Arrow
extends Node3D
## A slow, bright, straight arrow. Every peer flies its own copy; the host decides hits.

const SPEED := 14.0
const MAX_RANGE := 30.0

var id := 0
var dir := Vector3.FORWARD
var traveled := 0.0
var last_pos := Vector3.ZERO


func _ready() -> void:
	var shaft := MeshInstance3D.new()
	shaft.mesh = BeanRig._cyl(0.05, 0.9)
	shaft.material_override = _glow(Color("ff9a1f"))
	shaft.rotation.x = PI * 0.5
	add_child(shaft)
	var tip := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 0.12
	cm.height = 0.25
	tip.mesh = cm
	tip.material_override = _glow(Color("fff1c1"))
	tip.rotation.x = -PI * 0.5
	tip.position.z = -0.55
	add_child(tip)
	var glow := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.44
	glow.mesh = sm
	var gm := _glow(Color(1.0, 0.6, 0.15, 0.35))
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.material_override = gm
	glow.position.z = -0.4
	add_child(glow)
	last_pos = global_position
	if dir.length() > 0.01:
		look_at(global_position + dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD)


func _glow(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m


func _physics_process(dt: float) -> void:
	last_pos = global_position
	global_position += dir * SPEED * dt
	traveled += SPEED * dt
	if traveled > MAX_RANGE + 2.0:
		queue_free() # every peer cleans up its own copy if the host's "gone" never arrives
