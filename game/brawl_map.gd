class_name BrawlMap
extends RefCounted
## The big Brawl arena (radius 90 m), built from boxes and ramps. Fixed layout, so every
## peer builds the identical map and pickup spots line up by index.
##
## build() returns the pickup spots: {pos, cat, path}. pos is the floor point the pickup sits on.
## path is the list of ground-to-spot waypoints bots follow for raised spots (empty on the ground).

const RADIUS := 90.0
const TOWER_ANGLES := [30.0, 150.0, 270.0] ## degrees
const TOWER_RADIUS := 45.0
const TOWER_SIZE := Vector3(5, 7, 5)
const BRIDGE_PAIRS := [[80.0, 100.0], [260.0, 280.0]]
const BRIDGE_RADIUS := 28.0
const BRIDGE_CRATE := Vector3(4, 5, 4)

const HEAL_SPOTS := [
	Vector3(0, 0, 0), Vector3(26, 0, -16), Vector3(-26, 0, 16), Vector3(14, 0, 40), Vector3(-40, 0, -30),
	Vector3(50, 0, -50), Vector3(-60, 0, 20), Vector3(62, 0, 25), Vector3(-15, 0, -62), Vector3(30, 0, 68),
]
const WEAPON_SPOTS := [
	Vector3(0, 0, -18), Vector3(40, 0, -10), Vector3(-45, 0, -8), Vector3(20, 0, 56), Vector3(-30, 0, 55), Vector3(66, 0, -30),
]
const GROUND_POWER_SPOT := Vector3(-20, 0, 36)


static func build(root: Node3D) -> Array:
	var P := Toon.PALETTE
	var spots: Array = []
	var ramps: Array = [] ## [a, b] pairs, for keeping cover crates off them
	var avoid: Array = [] ## [center, radius] circles cover crates stay out of

	var dirt := Color("d9a35f")
	var ground := LevelKit.cylinder(root, RADIUS + 4.0, 4.0, Vector3(0, -2, 0), dirt)
	(ground.get_child(0) as MeshInstance3D).material_override = Toon.checker(dirt, 3.0)

	_build_keep(root, spots, ramps, P)
	avoid.append([Vector3.ZERO, 12.5])

	# Watchtowers: an extra life on top of each, ramp running around the tower's side.
	for deg in TOWER_ANGLES:
		var a := deg_to_rad(deg)
		var c := Vector3(cos(a), 0, sin(a)) * TOWER_RADIUS
		var t := Vector3(-sin(a), 0, cos(a))
		LevelKit.box(root, TOWER_SIZE, c + Vector3.UP * TOWER_SIZE.y * 0.5, P.stone)
		LevelKit.box(root, Vector3(5.6, 0.4, 5.6), c + Vector3.UP * (TOWER_SIZE.y + 0.2), P.purple)
		var top := c + Vector3.UP * (TOWER_SIZE.y + 0.4)
		var b := c + t * 2.3 + Vector3.UP * (TOWER_SIZE.y + 0.4)
		var foot := c + t * 21.5
		ramp_between(root, foot, b, 2.6, P.wood)
		ramps.append([foot, b])
		avoid.append([c, 5.5])
		spots.append({"pos": top, "cat": &"life", "path": [foot + t * 1.0, foot.lerp(b, 0.33), foot.lerp(b, 0.66), b]})

	# Rooftop bridges: two tall crates joined by a plank, ramp up the near one, power-up on the far one.
	var bi := 0
	for pair in BRIDGE_PAIRS:
		var p1 := _polar(pair[0], BRIDGE_RADIUS)
		var p2 := _polar(pair[1], BRIDGE_RADIUS)
		var colors := [P.teal, P.orange]
		LevelKit.box(root, BRIDGE_CRATE, p1 + Vector3.UP * BRIDGE_CRATE.y * 0.5, colors[bi % 2])
		LevelKit.box(root, BRIDGE_CRATE, p2 + Vector3.UP * BRIDGE_CRATE.y * 0.5, colors[(bi + 1) % 2])
		var h := Vector3.UP * BRIDGE_CRATE.y
		ramp_between(root, p1 + h, p2 + h, 2.0, P.wood)
		var dir := (p1 - p2).normalized()
		var b := p1 + dir * 1.8 + h
		var foot := p1 + dir * 15.5
		ramp_between(root, foot, b, 2.6, P.wood)
		ramps.append([foot, b])
		avoid.append([p1, 4.0])
		avoid.append([p2, 4.0])
		spots.append({"pos": p2 + h, "cat": &"power", "path": [foot + dir, foot.lerp(b, 0.5), b, p1 + h, p1.lerp(p2, 0.5) + h]})
		bi += 1

	for p in HEAL_SPOTS:
		spots.append({"pos": p, "cat": &"heal", "path": []})
	for p in WEAPON_SPOTS:
		spots.append({"pos": p, "cat": &"weapon", "path": []})
	spots.append({"pos": GROUND_POWER_SPOT, "cat": &"power", "path": []})

	_scatter_cover(root, spots, ramps, avoid, P)
	return spots


## Two-story keep at the center: open ground floor with four doorways, a deck reached by
## ramps on the east and west, and a roof balcony (Mega Mallet) reached from the deck.
static func _build_keep(root: Node3D, spots: Array, ramps: Array, P: Dictionary) -> void:
	var wall: Color = P.stone
	for side in [-1.0, 1.0]:
		for half in [-1.0, 1.0]:
			LevelKit.box(root, Vector3(5, 4, 0.6), Vector3(5.5 * half, 2, 7.7 * side), wall)
			LevelKit.box(root, Vector3(0.6, 4, 5), Vector3(7.7 * side, 2, 5.5 * half), wall)
	# Deck (second floor), top at y = 4.5, with a low rail and gaps where the ramps land.
	LevelKit.box(root, Vector3(16, 0.5, 16), Vector3(0, 4.25, 0), P.purple)
	LevelKit.box(root, Vector3(16, 1, 0.4), Vector3(0, 5.0, -7.8), P.wood)
	LevelKit.box(root, Vector3(16, 1, 0.4), Vector3(0, 5.0, 7.8), P.wood)
	LevelKit.box(root, Vector3(0.4, 1, 11.8), Vector3(7.8, 5.0, -2.1), P.wood)
	LevelKit.box(root, Vector3(0.4, 1, 11.8), Vector3(-7.8, 5.0, 2.1), P.wood)
	var east_foot := Vector3(19.5, 0, 5.5)
	var east_top := Vector3(8.3, 4.5, 5.5)
	ramp_between(root, east_foot, east_top, 3.0, P.wood)
	ramps.append([east_foot, east_top])
	var west_foot := Vector3(-19.5, 0, -5.5)
	var west_top := Vector3(-8.3, 4.5, -5.5)
	ramp_between(root, west_foot, west_top, 3.0, P.wood)
	ramps.append([west_foot, west_top])
	# Roof: on four pillars, top at y = 8.5, low parapet, landing on the west for the roof ramp.
	for x in [-4.5, 4.5]:
		for z in [-4.5, 4.5]:
			LevelKit.box(root, Vector3(1, 4, 1), Vector3(x, 6.5, z), wall)
	LevelKit.box(root, Vector3(10, 0.5, 10), Vector3(0, 8.25, 0), P.yellow)
	LevelKit.box(root, Vector3(10, 0.8, 0.3), Vector3(0, 8.9, -4.85), P.orange)
	LevelKit.box(root, Vector3(10, 0.8, 0.3), Vector3(0, 8.9, 4.85), P.orange)
	LevelKit.box(root, Vector3(0.3, 0.8, 10), Vector3(4.85, 8.9, 0), P.orange)
	LevelKit.box(root, Vector3(0.3, 0.8, 6), Vector3(-4.85, 8.9, 2), P.orange)
	LevelKit.box(root, Vector3(2.6, 0.5, 4), Vector3(-6.2, 8.25, -3.0), P.yellow)
	var roof_foot := Vector3(-6.3, 4.5, 7.0)
	var roof_top := Vector3(-6.3, 8.5, -2.0)
	ramp_between(root, roof_foot, roof_top, 2.4, P.wood)

	var up_east := [east_foot + Vector3(1.5, 0, 0), east_foot.lerp(east_top, 0.5), Vector3(7.2, 4.5, 5.5)]
	spots.append({"pos": Vector3(6.0, 4.5, -6.0), "cat": &"power", "path": up_east})
	spots.append({"pos": Vector3(0, 8.5, 0), "cat": &"mallet", "path": up_east + [
		Vector3(-1, 4.5, 6.8), roof_foot + Vector3(0, 0, 0.4), roof_foot.lerp(roof_top, 0.5), roof_top, Vector3(-3, 8.5, -2.5),
	]})


static func _scatter_cover(root: Node3D, spots: Array, ramps: Array, avoid: Array, P: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9090
	var colors := [P.orange, P.teal, P.purple, P.pink, P.yellow, P.stone]
	var placed := 0
	var tries := 0
	while placed < 48 and tries < 2000:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(14.0, RADIUS - 5.0)
		var pos := Vector3(cos(a) * r, 0, sin(a) * r)
		var size := Vector3(rng.randf_range(1.5, 4.5), rng.randf_range(1.0, 3.2), rng.randf_range(1.5, 4.5))
		var reach := maxf(size.x, size.z) * 0.75
		if not _free(pos, reach, spots, ramps, avoid):
			continue
		LevelKit.box(root, size, pos + Vector3.UP * size.y * 0.5, colors[placed % colors.size()], Vector3(0, rng.randf() * 90.0, 0))
		placed += 1


static func _free(pos: Vector3, reach: float, spots: Array, ramps: Array, avoid: Array) -> bool:
	for s in spots:
		if _flat(pos - s.pos) < reach + 3.0:
			return false
		for w in s.path:
			if w.y < 0.5 and _flat(pos - w) < reach + 2.0:
				return false
	for c in avoid:
		if _flat(pos - c[0]) < reach + c[1]:
			return false
	for seg in ramps:
		if _seg_dist(pos, seg[0], seg[1]) < reach + 3.0:
			return false
	return true


## A walkable plank whose top surface runs from a to b.
static func ramp_between(root: Node3D, a: Vector3, b: Vector3, width: float, color: Color) -> StaticBody3D:
	var d := b - a
	var flat := Vector2(d.x, d.z).length()
	var pitch := atan2(d.y, flat)
	var yaw := atan2(d.x, d.z)
	var basis := Basis.from_euler(Vector3(-pitch, yaw, 0))
	var thick := 0.4
	var center := (a + b) * 0.5 - basis.y * (thick * 0.5)
	return LevelKit.box(root, Vector3(width, thick, d.length() + 0.6), center, color, Vector3(rad_to_deg(-pitch), rad_to_deg(yaw), 0))


static func _polar(deg: float, r: float) -> Vector3:
	var a := deg_to_rad(deg)
	return Vector3(cos(a) * r, 0, sin(a) * r)


static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


static func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var p2 := Vector2(p.x, p.z)
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var ab := b2 - a2
	var t := clampf((p2 - a2).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p2.distance_to(a2 + ab * t)
