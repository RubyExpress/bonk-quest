class_name Pickup
extends Node3D
## A floating, spinning pickup on a glowing pad with a light beam so it reads from far away.
## Pure visuals plus state; the Brawl host decides who takes it.

const COLORS := {
	&"heal": Color("ff4d6d"),
	&"speed": Color("ffe14d"),
	&"bonk": Color("ff8a1f"),
	&"life": Color("ff5cc8"),
	&"weapon": Color("4dd8cf"),
	&"mallet": Color("ffd23f"),
}

var index := 0
var kind: StringName = &""
var weapon: StringName = &""
var available := false
var blocked: Array = [] ## fighters standing here when it was dropped; each can grab it only after stepping away

var _icon: Node3D
var _pad: MeshInstance3D
var _beam: MeshInstance3D
var _t := 0.0


func _ready() -> void:
	_pad = MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.75
	pm.bottom_radius = 0.85
	pm.height = 0.12
	_pad.mesh = pm
	_pad.position.y = 0.06
	add_child(_pad)
	_beam = MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.25
	bm.bottom_radius = 0.6
	bm.height = 6.0
	bm.cap_top = false
	bm.cap_bottom = false
	_beam.mesh = bm
	_beam.position.y = 3.0
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)
	_icon = Node3D.new()
	_icon.position.y = 1.0
	add_child(_icon)
	_t = randf() * TAU
	_refresh()


func set_contents(k: StringName, w: StringName) -> void:
	kind = k
	weapon = w
	if is_inside_tree():
		_refresh()


func set_available(on: bool) -> void:
	available = on
	visible = on


func _refresh() -> void:
	for ch in _icon.get_children():
		_icon.remove_child(ch)
		ch.queue_free()
	visible = available
	if kind == &"":
		return
	var col: Color = COLORS.get(kind, Color.WHITE)
	var pad_mat := StandardMaterial3D.new()
	pad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pad_mat.albedo_color = col
	_pad.material_override = pad_mat
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.albedo_color = Color(col, 0.28 if kind == &"life" or kind == &"mallet" else 0.16)
	_beam.material_override = beam_mat
	_build_icon(col)


func _build_icon(col: Color) -> void:
	match kind:
		&"heal":
			_part(_box(Vector3(0.7, 0.24, 0.24)), col)
			_part(_box(Vector3(0.24, 0.7, 0.24)), col)
		&"speed":
			for k in 2:
				var a := _part(_box(Vector3(0.18, 0.5, 0.18)), col)
				a.position = Vector3(-0.12 + k * 0.28, 0.12, 0)
				a.rotation.z = -0.6
				var b := _part(_box(Vector3(0.18, 0.5, 0.18)), col)
				b.position = Vector3(-0.12 + k * 0.28, -0.12, 0)
				b.rotation.z = 0.6
		&"bonk":
			var s := SphereMesh.new()
			s.radius = 0.3
			s.height = 0.6
			_part(s, col)
			for d in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
				var spike := CylinderMesh.new()
				spike.top_radius = 0.0
				spike.bottom_radius = 0.1
				spike.height = 0.25
				var m := _part(spike, Color("fff1c1"))
				m.position = d * 0.36
				m.basis = Basis(Quaternion(Vector3.UP, d)) if d != Vector3.DOWN else Basis(Vector3.RIGHT, PI)
		&"life":
			for side in [-1.0, 1.0]:
				var lobe := SphereMesh.new()
				lobe.radius = 0.22
				lobe.height = 0.44
				var l := _part(lobe, col)
				l.position = Vector3(0.15 * side, 0.12, 0)
			var tip := CylinderMesh.new()
			tip.top_radius = 0.33
			tip.bottom_radius = 0.0
			tip.height = 0.45
			var t := _part(tip, col)
			t.position.y = -0.14
		&"weapon", &"mallet":
			var holder := Node3D.new()
			holder.rotation_degrees = Vector3(0, 0, 35)
			holder.position.y = -0.45
			holder.scale = Vector3.ONE * (0.75 if kind == &"mallet" else 0.85)
			_icon.add_child(holder)
			BeanRig.build_weapon_mesh(holder, weapon)


func _part(mesh: Mesh, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = Toon.material(col, true, 0.03)
	_icon.add_child(mi)
	return mi


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	_icon.rotation.y = _t * 2.0
	_icon.position.y = 1.0 + sin(_t * 2.5) * 0.15
