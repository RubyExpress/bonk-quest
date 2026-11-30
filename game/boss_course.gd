class_name BossCourse
extends RefCounted
## The road to Lord Quackington, built from boxes, cylinders and ramps. Players start far out
## at +Z and travel toward the duck's island at the origin:
##
##   START CAMP 🔥 · 1 Goblin Bridge · 🔥 · 2 Hop Gardens · 🔥 · 3 Goblin Fort · 🔥 · 4 The Gauntlet · 🔥 · fog wall · duck
##
## build() returns everything the mode needs to run the road (see the keys at the bottom).

const STEP_NAMES := ["GOBLIN BRIDGE", "HOP GARDENS", "GOBLIN FORT", "THE GAUNTLET"]
const HOP_GAPS := [2.5, 3.5, 4.5, 7.0]
const DASH_GAP := 11.0
const GAUNTLET_Y := 0.5 ## the gauntlet walkway sits half a meter above the last campfire's pad

# Key z positions (travel goes toward smaller z).
const START_Z := 218.5
const PAD1_Z := 191.0
const PAD2_Z := 133.5
const FORT_Z := 111.0 ## yard center; yard spans 98..124
const PAD3_Z := 88.5
const PAD4_Z := 36.5 ## the old spawn platform, right before the island bridge


static func build(root: Node3D) -> Dictionary:
	var P := Toon.PALETTE
	var stone: Color = P.stone
	var wood: Color = P.wood
	var out := {
		"campfires": [], "steps": [], "platforms": [], "hammers": [], "tiles": [],
		"gate": null, "dash_gap": {}, "hop_gaps": HOP_GAPS.duplicate(), "signs": [],
	}

	# --- start camp and step 1: Goblin Bridge -------------------------------------------
	_pad(root, 6.5, START_Z, stone)
	out.campfires.append(Vector3(0, 0, START_Z + 2.5))
	_bridge(root, 196.0, 212.0, 4.5, wood)
	out.steps.append({"name": STEP_NAMES[0], "enemies": [
		_e(&"goblin", -1.8, 208.0), _e(&"goblin", 1.8, 208.0), _e(&"goblin", -1.0, 202.0), _e(&"goblin", 1.0, 199.0),
	]})
	_sign(root, out, STEP_NAMES[0], Vector3(3.2, 1.6, 212.5))

	# --- step 2: Hop Gardens ------------------------------------------------------------
	_pad(root, 5.0, PAD1_Z, stone)
	out.campfires.append(Vector3(0, 0, PAD1_Z))
	var edge := PAD1_Z - 5.0 # front edge of campfire 1's pad
	var xs := [0.0, 1.5, -1.5, 0.0]
	var grass: Color = P.grass
	for k in HOP_GAPS.size():
		var near: float = edge - HOP_GAPS[k]
		var center := near - 2.0
		var island := LevelKit.cylinder(root, 2.0, 4.0, Vector3(xs[k], -2.0, center), grass)
		(island.get_child(0) as MeshInstance3D).material_override = Toon.checker(grass, 1.0)
		edge = center - 2.0
	# Moving platform across the last 14 m to campfire 2's pad.
	var pad2_edge := PAD2_Z + 5.0
	var a := Vector3(0, -0.25, edge - 2.0)
	var b := Vector3(0, -0.25, pad2_edge + 2.0)
	out.platforms.append({"node": _moving_platform(root, a, P.yellow), "a": a, "b": b, "period": 6.0})
	out.steps.append({"name": STEP_NAMES[1], "enemies": []})
	_sign(root, out, STEP_NAMES[1], Vector3(3.2, 1.6, PAD1_Z - 3.0))

	# --- step 3: Goblin Fort ------------------------------------------------------------
	_pad(root, 5.0, PAD2_Z, stone)
	out.campfires.append(Vector3(0, 0, PAD2_Z))
	_bridge(root, 124.0, 128.8, 4.5, wood)
	var yard := LevelKit.box(root, Vector3(26, 1, 26), Vector3(0, -0.5, FORT_Z), P.sand)
	(yard.get_child(0) as MeshInstance3D).material_override = Toon.checker(P.sand, 2.0)
	var wall := stone.darkened(0.15)
	for side in [-1.0, 1.0]:
		LevelKit.box(root, Vector3(1, 4, 26), Vector3(12.5 * side, 2, FORT_Z), wall) # east / west
		LevelKit.box(root, Vector3(10.5, 4, 1), Vector3(7.75 * side, 2, 123.5), wall) # north, beside the way in
		LevelKit.box(root, Vector3(10.5, 4, 1), Vector3(7.75 * side, 2, 98.5), wall) # south, beside the gate
		# Archer walkways along the side walls, with a ramp down to the yard.
		LevelKit.box(root, Vector3(3, 0.5, 12), Vector3(10.5 * side, 2.75, 112), wood)
		BrawlMap.ramp_between(root, Vector3(10.5 * side, 3.0, 106.2), Vector3(10.5 * side, 0.0, 99.6), 2.6, wood)
	out.gate = LevelKit.box(root, Vector3(5, 4, 1), Vector3(0, 2, 98.5), P.wood.darkened(0.35))
	out.gate.name = "FortGate"
	out.steps.append({"name": STEP_NAMES[2], "enemies": [
		_e(&"goblin", -5.0, 118.0), _e(&"goblin", 5.0, 118.0), _e(&"goblin", -3.0, 112.0),
		_e(&"goblin", 3.0, 112.0), _e(&"goblin", -6.0, 106.0), _e(&"goblin", 6.0, 106.0),
		_e(&"archer", -10.5, 114.0, 3.0), _e(&"archer", 10.5, 114.0, 3.0),
		_e(&"shield", -1.5, 101.5), _e(&"shield", 1.5, 101.5),
	]})
	_sign(root, out, STEP_NAMES[2], Vector3(3.2, 1.6, 126.0))

	# --- step 4: The Gauntlet -----------------------------------------------------------
	_bridge(root, 93.0, 98.2, 4.5, wood)
	_pad(root, 4.5, PAD3_Z, stone)
	out.campfires.append(Vector3(0, 0, PAD3_Z))
	var gy := GAUNTLET_Y
	BrawlMap.ramp_between(root, Vector3(0, 0, PAD3_Z - 4.3), Vector3(0, gy, 81.0), 2.4, wood)
	# Hammer walkway z 81..70 with three pendulums.
	LevelKit.box(root, Vector3(2.4, 1, 11), Vector3(0, gy - 0.5, 75.5), wood)
	var hp := [[79.0, 2.4, 0.0], [75.5, 2.0, 0.35], [72.0, 1.7, 0.7]]
	for h in hp:
		var pivot := Vector3(0, gy + 6.0, h[0])
		out.hammers.append({"pivot": pivot, "length": 5.2, "axis": Vector3(0, 0, 1), "period": h[1], "phase": h[2], "node": _hammer(root, pivot, 5.2)})
		for sx in [-1.0, 1.0]:
			LevelKit.box(root, Vector3(0.4, gy + 7.0, 0.4), Vector3(3.6 * sx, (gy + 7.0) * 0.5 - 0.5, h[0]), stone)
		LevelKit.box(root, Vector3(7.6, 0.4, 0.4), Vector3(0, gy + 6.2, h[0]), stone)
	# Crumbling tiles z 70..62.
	for k in 4:
		var t := LevelKit.box(root, Vector3(2.4, 0.5, 1.9), Vector3(0, gy - 0.25, 69.0 - k * 2.0), P.orange.lightened(0.15))
		t.name = "Tile%d" % k
		out.tiles.append(t)
	# Run-up and the air-dash gap down to campfire 4's pad.
	var takeoff_z := PAD4_Z + 6.5 + DASH_GAP
	LevelKit.box(root, Vector3(2.4, 1, 62.0 - takeoff_z), Vector3(0, gy - 0.5, (62.0 + takeoff_z) * 0.5), wood)
	out.dash_gap = {"takeoff": Vector3(0, gy, takeoff_z), "landing": Vector3(0, 0, PAD4_Z + 6.5)}
	out.steps.append({"name": STEP_NAMES[3], "enemies": []})
	_sign(root, out, STEP_NAMES[3], Vector3(2.8, 1.6, PAD3_Z - 3.0))
	_sign(root, out, "AIR DASH!\nJump, jump again, then RMB", Vector3(2.2, gy + 1.8, takeoff_z + 2.0), 0.9)

	# --- last campfire on the old spawn platform ----------------------------------------
	_pad(root, 6.5, PAD4_Z, stone)
	out.campfires.append(Vector3(0, 0, PAD4_Z + 1.5))
	return out


static func _e(kind: StringName, x: float, z: float, y := 0.0) -> Dictionary:
	return {"kind": kind, "pos": Vector3(x, y + 0.2, z)}


static func _pad(root: Node3D, r: float, z: float, color: Color) -> void:
	var c := LevelKit.cylinder(root, r, 4.0, Vector3(0, -2, z), color)
	(c.get_child(0) as MeshInstance3D).material_override = Toon.checker(color, 1.5)


static func _bridge(root: Node3D, z0: float, z1: float, width: float, color: Color) -> void:
	var len := z1 - z0
	var mid := (z0 + z1) * 0.5
	LevelKit.box(root, Vector3(width, 1.0, len), Vector3(0, -0.5, mid), color)
	for sx in [-1.0, 1.0]:
		LevelKit.box(root, Vector3(0.3, 0.8, len), Vector3((width * 0.5 + 0.15) * sx, 0.4, mid), color.darkened(0.2))


static func _moving_platform(root: Node3D, at: Vector3, color: Color) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = true
	body.name = "MovingPlatform"
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3, 0.5, 3)
	col.shape = shape
	body.add_child(col)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = shape.size
	mi.mesh = bm
	mi.material_override = Toon.material(color, true)
	body.add_child(mi)
	root.add_child(body)
	body.global_position = at
	return body


static func _hammer(root: Node3D, pivot: Vector3, length: float) -> Node3D:
	var arm := Node3D.new()
	arm.name = "Hammer"
	root.add_child(arm)
	arm.global_position = pivot
	var rod := MeshInstance3D.new()
	rod.mesh = BeanRig._cyl(0.12, length)
	rod.material_override = Toon.material(Color("8a5a33"), true)
	rod.position.y = -length * 0.5
	arm.add_child(rod)
	var head := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.75
	hm.bottom_radius = 0.75
	hm.height = 1.9
	head.mesh = hm
	head.material_override = Toon.material(Color("c94b4b"), true, 0.04)
	head.position.y = -length
	head.rotation.x = PI * 0.5 # barrel lies along the walkway
	arm.add_child(head)
	return arm


static func _sign(root: Node3D, out: Dictionary, text: String, at: Vector3, size := 1.3) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = 0.01 * size
	l.outline_size = 18
	l.modulate = Color("ffe14d")
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = false
	root.add_child(l)
	l.global_position = at
	out.signs.append(l)
