extends TestCase
## Road hazards: moving platform, swinging hammers, crumbling floor.

const ARENA := preload("res://modes/boss_arena.tscn")


func _arena() -> Node:
	Net.leave()
	var a := ARENA.instantiate()
	add(a)
	assert_true(await until(func(): return a.started and a.boss != null, 3.0), "arena started")
	await wait_physics(2)
	for n in tree.get_nodes_in_group(&"npcs"):
		n.source = null
	return a


func _put(p: Actor, at: Vector3) -> void:
	p.global_position = at
	p.net_pos = at
	p.velocity = Vector3.ZERO


func test_platform_pos_ping_pongs() -> void:
	var A := Vector3(0, 0, 10)
	var B := Vector3(0, 0, 0)
	assert_true(Hazards.platform_pos(A, B, 4.0, 0.0).is_equal_approx(A))
	assert_true(Hazards.platform_pos(A, B, 4.0, 2.0).distance_to(B) < 0.01)
	assert_true(Hazards.platform_pos(A, B, 4.0, 4.0).distance_to(A) < 0.01)
	assert_true(Hazards.platform_pos(A, B, 4.0, 1.0).distance_to(Vector3(0, 0, 5)) < 0.01, "halfway at a quarter period")


func test_hammer_angle_swings_both_ways() -> void:
	var lo := 0.0
	var hi := 0.0
	for k in 100:
		var ang := Hazards.hammer_angle(2.0, 0.0, k * 0.02)
		lo = minf(lo, ang)
		hi = maxf(hi, ang)
	assert_near(hi, deg_to_rad(70.0), 0.02)
	assert_near(lo, -deg_to_rad(70.0), 0.02)


func test_player_rides_moving_platform() -> void:
	var a := await _arena()
	var p: Actor = a.players()[0]
	var plat: Dictionary = a.course.platforms[0]
	a.course_time = 0.0
	await wait_physics(2)
	var start: Vector3 = plat.node.global_position + Vector3.UP * 0.4
	_put(p, start)
	await wait_physics(90)
	var moved := Vector2(p.global_position.x - start.x, p.global_position.z - start.z).length()
	assert_true(moved > 2.0, "carried %.1f m" % moved)
	assert_true(p.global_position.y > -1.0, "still on it")
	Net.leave()


## Park the course clock so hammer i is about to swing through its lowest point.
func _just_before_bottom(a: Node, i: int) -> Vector3:
	var h: Dictionary = a.course.hammers[i]
	# angle = 70° * sin(TAU * (t / period + phase)); bottom when the sine is 0 -> t = (n/2 - phase) * period
	var t_bottom: float = (1.0 - h.phase) * h.period
	a.course_time = t_bottom - 0.12 * h.period
	return h.pivot + Vector3.DOWN * (h.length + 1.0) # feet under the head


func test_hammer_knocks_player() -> void:
	var a := await _arena()
	var p: Actor = a.players()[0]
	var feet := _just_before_bottom(a, 0)
	_put(p, feet)
	assert_true(await until(func(): return p.stats.health < p.stats.max_health, 1.0), "hit by the hammer")
	assert_eq(p.stats.max_health - p.stats.health, 10)
	await wait_physics(1)
	var flat := Vector2(p.velocity.x, p.velocity.z).length()
	assert_true(flat > 8.0, "knocked sideways (%.1f m/s)" % flat)
	Net.leave()


func test_dodge_through_hammer_is_safe() -> void:
	var a := await _arena()
	var p: Actor = a.players()[0]
	var feet := _just_before_bottom(a, 0)
	_put(p, feet)
	p.move_state.invuln_left = 2.0
	await wait_physics(40)
	assert_eq(p.stats.health, p.stats.max_health, "iframes beat the hammer")
	Net.leave()


func test_tile_crumbles_and_returns() -> void:
	var a := await _arena()
	var p: Actor = a.players()[0]
	var tile: StaticBody3D = a.course.tiles[0]
	_put(p, tile.global_position + Vector3.UP * 0.3)
	await wait_physics(30)
	assert_true(a.tile_solid(0), "still there at 0.5 s")
	await wait_physics(30)
	assert_true(not a.tile_solid(0), "gone at 1.0 s")
	await wait_physics(240)
	assert_true(a.tile_solid(0), "back at 5.0 s")
	Net.leave()


func test_reset_restores_crumbled_tiles() -> void:
	var a := await _arena()
	var p: Actor = a.players()[0]
	var tile: StaticBody3D = a.course.tiles[0]
	_put(p, tile.global_position + Vector3.UP * 0.3)
	await wait_physics(72)
	assert_true(not a.tile_solid(0), "crumbled")
	a.reset_step(3)
	await wait_physics(2)
	assert_true(a.tile_solid(0), "back for the retry")
	Net.leave()
