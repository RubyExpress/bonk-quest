extends TestCase

const ARENA := preload("res://modes/boss_arena.tscn")


func _arena() -> Node:
	Net.leave()
	var a := ARENA.instantiate()
	add(a)
	await until(func(): return a.started and a.boss != null, 3.0)
	return a


func test_arena_spawns_player_boss_minions() -> void:
	var a = await _arena()
	assert_eq(a.players().size(), 1)
	assert_true(a.boss != null)
	assert_eq(tree.get_nodes_in_group(&"npcs").size(), 14, "4 bridge goblins + 10 in the fort")
	Net.leave()


func test_boss_wakes_when_player_passes_entry() -> void:
	var a = await _arena()
	assert_true(not a.boss.awake)
	a.players()[0].global_position = Vector3(0, 1, 15)
	assert_true(await until(func(): return a.boss.awake, 1.0), "woke up")
	Net.leave()


func test_wipe_resets_arena() -> void:
	var a = await _arena()
	var p: Actor = a.players()[0]
	a.boss.stats.take_damage(200, false)
	p.stats.take_damage(9999, false)
	assert_true(p.is_dead())
	var reset := func(): return not p.is_dead() and a.boss.stats.health == a.boss.stats.max_health
	assert_true(await until(reset, 3.5), "reset within 3.5 s")
	assert_true(p.global_position.distance_to(a.spawn_point(0)) < 1.5, "back at spawn")
	Net.leave()
