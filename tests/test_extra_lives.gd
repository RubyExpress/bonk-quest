extends TestCase
## Extra lives: KO'd with a life → back inside the storm 2 s later; round end waits for them.


func _brawl() -> Node:
	Net.leave()
	var b: Node = load("res://modes/brawl.tscn").instantiate()
	add(b)
	assert_true(await until(func(): return b.started and b.local_actor != null, 3.0), "brawl started")
	await wait_physics(2)
	for f in b.fighters():
		if f != b.local_actor:
			f.source = null # bots stand still so nothing else happens
	return b


func _bots(b: Node) -> Array:
	return b.fighters().filter(func(f): return f != b.local_actor)


func _ko(a: Actor) -> void:
	Net.force_hit(a, &"fall")


func test_life_respawns_inside_storm() -> void:
	var b := await _brawl()
	var me: Actor = b.local_actor
	me.apply_pickup(&"life", &"")
	_ko(me)
	await wait_physics(3)
	assert_true(me.is_dead(), "KO'd")
	assert_true(not me.has_life, "life used up")
	assert_true(await until(func(): return not me.is_dead(), 3.0), "back in the match")
	var r: float = b.ring.radius_at(b.match_time)
	assert_true(Vector2(me.global_position.x, me.global_position.z).length() < r, "inside the storm")
	assert_true(me.protect_left > 0.0, "briefly protected")
	assert_eq(me.stats.health, me.stats.max_health)
	Net.leave()


func test_no_life_is_final() -> void:
	var b := await _brawl()
	var me: Actor = b.local_actor
	var bots := _bots(b)
	for i in range(1, bots.size()):
		_ko(bots[i])
	_ko(me)
	assert_true(await until(func(): return b._over, 2.0), "round over")
	assert_eq(b.last_result.winner, bots[0].look.display_name)
	await wait_physics(150)
	assert_true(me.is_dead(), "no life, no comeback")
	Net.leave()


func test_pending_respawn_blocks_result() -> void:
	var b := await _brawl()
	var me: Actor = b.local_actor
	me.apply_pickup(&"life", &"")
	_ko(me)
	await wait_physics(2)
	for bot in _bots(b):
		_ko(bot)
	await wait_physics(30)
	assert_true(not b._over, "can't end while someone is coming back")
	assert_true(await until(func(): return b._over, 3.0), "ends once they're back")
	assert_eq(b.last_result.winner, me.look.display_name)
	assert_true(not b.last_result.draw)
	Net.leave()


func test_no_respawn_when_storm_closed() -> void:
	var b := await _brawl()
	var me: Actor = b.local_actor
	b.match_time = b.ring.total_time() + 1.0
	me.apply_pickup(&"life", &"")
	_ko(me)
	await wait_physics(150)
	assert_true(me.is_dead(), "nowhere left to respawn")
	Net.leave()


func test_local_player_respawn_restores_camera() -> void:
	var b := await _brawl()
	var me: Actor = b.local_actor
	me.apply_pickup(&"life", &"")
	_ko(me)
	assert_true(await until(func(): return not me.is_dead(), 3.5), "respawned")
	await wait_frames(3)
	assert_true(b.camera.target == me, "camera back on your own bean")
	Net.leave()


func test_can_respawn_rule() -> void:
	assert_true(BrawlRules.can_respawn(10.0))
	assert_true(BrawlRules.can_respawn(3.0))
	assert_true(not BrawlRules.can_respawn(2.9))
