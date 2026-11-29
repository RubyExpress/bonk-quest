extends TestCase
## The big Brawl arena: landmarks, pickup spots, ring timing, 12 clear spawns.


func _built() -> Array:
	var root := add(Node3D.new()) as Node3D
	var spots: Array = BrawlMap.build(root)
	await wait_physics(2)
	return [root, spots]


func test_spot_counts() -> void:
	var spots: Array = (await _built())[1]
	var counts := {}
	for s in spots:
		counts[s.cat] = counts.get(s.cat, 0) + 1
	assert_eq(counts.get(&"heal", 0), 10)
	assert_eq(counts.get(&"power", 0), 4)
	assert_eq(counts.get(&"weapon", 0), 6)
	assert_eq(counts.get(&"life", 0), 3)
	assert_eq(counts.get(&"mallet", 0), 1)


func test_spots_are_on_something() -> void:
	var b := await _built()
	var root: Node3D = b[0]
	var space := root.get_world_3d().direct_space_state
	for s in b[1]:
		var from: Vector3 = s.pos + Vector3.UP * 0.5
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 1.5)
		var hit := space.intersect_ray(q)
		assert_true(not hit.is_empty(), "floor under %s spot at %s" % [s.cat, s.pos])
		if not hit.is_empty():
			assert_true(from.y - hit.position.y <= 1.0, "%s spot at %s floats" % [s.cat, s.pos])


func test_spots_are_not_inside_geometry() -> void:
	var b := await _built()
	var root: Node3D = b[0]
	var space := root.get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = 0.4
	for s in b[1]:
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.transform = Transform3D(Basis(), s.pos + Vector3.UP * 0.9)
		assert_true(space.intersect_shape(q, 1).is_empty(), "%s spot at %s is buried" % [s.cat, s.pos])


func test_raised_spots_have_paths() -> void:
	var spots: Array = (await _built())[1]
	var raised := 0
	for s in spots:
		if s.pos.y <= 1.5:
			continue
		raised += 1
		assert_true(not s.path.is_empty(), "%s spot at %s has a way up" % [s.cat, s.pos])
		var prev: Vector3 = s.path[0] if not s.path.is_empty() else s.pos
		assert_true(prev.y < 0.5, "path starts on the ground")
		for w in s.path + [s.pos]:
			assert_true(prev.distance_to(w) < 12.0, "waypoint gap %s -> %s" % [prev, w])
			prev = w
	assert_true(raised == 7, "lives, mallet and some power-ups are up high (got %d)" % raised)


func test_raised_paths_are_walkable() -> void:
	# Every waypoint after the first must have floor under it (ramps, decks, roofs).
	var b := await _built()
	var space := (b[0] as Node3D).get_world_3d().direct_space_state
	for s in b[1]:
		for w in s.path:
			var from: Vector3 = w + Vector3.UP * 0.6
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 1.5))
			assert_true(not hit.is_empty(), "floor under waypoint %s" % [w])


func test_ring_round_length() -> void:
	var r := RingSchedule.new(RingSchedule.BRAWL_STAGES, 90.0)
	assert_near(r.radius_at(0.0), 90.0, 0.001)
	assert_true(r.total_time() >= 130.0 and r.total_time() <= 180.0, "total %f" % r.total_time())
	assert_near(r.radius_at(r.total_time() + 1.0), 0.0, 0.001)


func test_twelve_fighters_spawn_clear() -> void:
	Net.leave()
	var b: Node = load("res://modes/brawl.tscn").instantiate()
	add(b)
	assert_true(await until(func(): return b.started, 3.0))
	await wait_frames(2)
	var f: Array = b.fighters()
	assert_eq(f.size(), 12)
	for i in f.size():
		for j in range(i + 1, f.size()):
			var d := Vector2(f[i].global_position.x - f[j].global_position.x, f[i].global_position.z - f[j].global_position.z).length()
			assert_true(d >= 15.0, "fighters %d and %d only %.1f m apart" % [i, j, d])
	assert_near(b.ring.radius_at(0.0), 90.0, 0.001, "Brawl uses the big ring")
	Net.leave()


func test_spawn_check_sees_level_geometry_at_match_start() -> void:
	# Spawn points are chosen in the very first frames; the level's collision must already count.
	Net.leave()
	var b: Node = load("res://modes/brawl.tscn").instantiate()
	add(b)
	var tower := BrawlMap._polar(BrawlMap.TOWER_ANGLES[0], BrawlMap.TOWER_RADIUS) + Vector3.UP * 0.3
	var seen := [null]
	# Connected after the mode's own handler, so this runs in the same frame, right after spawning.
	Net.all_ready.connect(func():
		b._taken.clear()
		seen[0] = b.is_clear(tower), CONNECT_ONE_SHOT)
	assert_true(await until(func(): return b.started, 3.0))
	b._taken.clear()
	assert_true(not b.is_clear(tower), "inside a watchtower is not clear (after start)")
	assert_true(seen[0] != null, "probe ran at spawn time")
	assert_true(seen[0] == false, "inside a watchtower is not clear (at spawn time)")
	Net.leave()
