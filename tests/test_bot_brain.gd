extends TestCase

const ACTOR := preload("res://actors/actor.tscn")


func _fighters(target_at: Vector3) -> Array:
	var root := Node3D.new()
	add(root)
	var me: Actor = ACTOR.instantiate()
	var foe: Actor = ACTOR.instantiate()
	for a in [me, foe]:
		a.add_to_group(&"fighters")
		root.add_child(a)
	me.global_position = Vector3.ZERO
	foe.global_position = target_at
	return [me, foe]


func test_bot_returns_to_ring() -> void:
	var f := _fighters(Vector3(52, 0, 0))
	f[0].global_position = Vector3(50, 0, 0)
	var b := BotBrain.new(1)
	b.ring = RingSchedule.new()
	b.time_fn = func(): return 40.0 # radius 40
	var it := b.poll(f[0], 1.0 / 60.0)
	assert_true(it.move.wish_dir.dot(Vector3(-1, 0, 0)) > 0.9, "heads to center: %s" % it.move.wish_dir)
	assert_true(not it.light, "doesn't stop to fight outside the ring")


func test_bot_attacks_in_range() -> void:
	var f := _fighters(Vector3(0, 0, -1.5))
	var b := BotBrain.new(2)
	var it := b.poll(f[0], 1.0 / 60.0)
	assert_true(it.light or it.heavy, "swings at a close enemy")


func test_bot_chases() -> void:
	var f := _fighters(Vector3(0, 0, -15))
	var b := BotBrain.new(3)
	var it := b.poll(f[0], 1.0 / 60.0)
	assert_true(it.move.wish_dir.dot(Vector3(0, 0, -1)) > 0.9)
	assert_true(it.move.sprint, "sprints when far")


func test_bot_dodges_windup_sometimes() -> void:
	var f := _fighters(Vector3(0, 0, -2.5))
	f[1].net_phase = AttackRunner.Phase.WINDUP
	var dodges := 0
	for i in 200:
		var b := BotBrain.new(1000 + i)
		if b.poll(f[0], 1.0 / 60.0).move.dodge_pressed:
			dodges += 1
	assert_true(dodges >= 50 and dodges <= 90, "dodged %d / 200" % dodges)


# --- pickups ---------------------------------------------------------------------

func _p(index: int, kind: StringName, pos: Vector3, weapon := &"", available := true) -> Dictionary:
	return {"index": index, "kind": kind, "pos": pos, "weapon": weapon, "available": available, "path": []}


func test_hurt_bot_prefers_heal() -> void:
	var list := [_p(0, &"speed", Vector3(5, 0, 0)), _p(1, &"heal", Vector3(20, 0, 0))]
	assert_eq(BotBrain.choose_pickup(0.3, false, &"baguette", Vector3.ZERO, list, 90.0, {}, 50.0), 1)
	assert_eq(BotBrain.choose_pickup(1.0, false, &"baguette", Vector3.ZERO, list, 90.0, {}, 50.0), 0, "healthy: the close power-up")


func test_bot_wants_lives_and_mallet_from_further() -> void:
	var list := [_p(0, &"speed", Vector3(5, 0, 0)), _p(1, &"life", Vector3(25, 0, 0))]
	assert_eq(BotBrain.choose_pickup(1.0, false, &"baguette", Vector3.ZERO, list, 90.0, {}, 50.0), 1)
	assert_eq(BotBrain.choose_pickup(1.0, true, &"baguette", Vector3.ZERO, list, 90.0, {}, 50.0), 0, "already has a life")
	var m := [_p(2, &"mallet", Vector3(0, 8.5, 25), &"mega_mallet")]
	assert_eq(BotBrain.choose_pickup(1.0, false, &"baguette", Vector3.ZERO, m, 90.0, {}, 50.0), 2)
	assert_eq(BotBrain.choose_pickup(1.0, false, &"mega_mallet", Vector3.ZERO, m, 90.0, {}, 50.0), -1, "already holds it")


func test_bot_ignores_pickup_outside_storm() -> void:
	var list := [_p(0, &"heal", Vector3(58, 0, 0))]
	assert_eq(BotBrain.choose_pickup(0.2, false, &"baguette", Vector3(50, 0, 0), list, 60.0, {}, 50.0), -1)


func test_bot_skips_banned_and_taken() -> void:
	var list := [_p(0, &"heal", Vector3(5, 0, 0)), _p(1, &"heal", Vector3(9, 0, 0)), _p(2, &"heal", Vector3(2, 0, 0), &"", false)]
	assert_eq(BotBrain.choose_pickup(0.2, false, &"baguette", Vector3.ZERO, list, 90.0, {0: 5.0}, 50.0), 1)


func test_bot_fights_instead_of_shopping_when_enemy_close() -> void:
	var list := [_p(0, &"speed", Vector3(5, 0, 0)), _p(1, &"weapon", Vector3(6, 0, 0), &"fish")]
	assert_eq(BotBrain.choose_pickup(1.0, false, &"baguette", Vector3.ZERO, list, 90.0, {}, 4.0), -1)
	assert_eq(BotBrain.choose_pickup(1.0, false, &"fish", Vector3.ZERO, [list[1]], 90.0, {}, 50.0), -1, "same weapon isn't worth it")


func test_climb_starts_from_a_waypoint_at_your_height() -> void:
	var b := BotBrain.new(5)
	b._goal_path = [Vector3(20, 0, 0), Vector3(10, 2.5, 0), Vector3(2, 5, 0), Vector3(0, 5, 0), Vector3(-5, 5, 0)]
	assert_eq(b._closest_waypoint(Vector3(-5, 0, 0)), 0, "standing under the bridge: start at the bottom of the ramp")
	assert_eq(b._closest_waypoint(Vector3(10, 2.6, 0)), 1, "already halfway up the ramp")
	assert_eq(b._closest_waypoint(Vector3(-1, 5.1, 0)), 3, "already on the bridge")


func test_bot_reaches_tower_pickup() -> void:
	Net.leave()
	var b: Node = load("res://modes/brawl.tscn").instantiate()
	add(b)
	assert_true(await until(func(): return b.started, 3.0))
	await wait_physics(2)
	var bots: Array = b.get_tree().get_nodes_in_group(&"bots")
	var climber: Actor = bots[0]
	for f in b.fighters():
		if f != climber:
			f.source = null
			f.set_physics_process(false)
			f.global_position = BrawlMap._polar(210.0, 60.0) + Vector3.UP * 0.3 # far side of the map
	var life := -1
	for i in b.spots.size():
		if b.spots[i].cat == &"life":
			life = i
			break
	var path: Array = b.spots[life].path
	climber.global_position = path[0] + Vector3(0, 0.3, 0) + (path[0] - path[1]).normalized() * 6.0
	climber.net_pos = climber.global_position
	climber.source._goal = -1 # forget anything chosen at its old spawn point
	assert_true(await until(func(): return climber.has_life, 25.0), "bot climbed the watchtower and took the extra life")
	Net.leave()
