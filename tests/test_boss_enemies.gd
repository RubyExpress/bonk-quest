extends TestCase
## New road enemies: shield goblins, archer goblins, and the fort gate.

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


func _put(x: Actor, at: Vector3) -> void:
	x.global_position = at
	x.net_pos = at
	x.velocity = Vector3.ZERO


func _of_kind(a: Node, kind: StringName) -> Array:
	var out := []
	for k in a.step_enemies.keys():
		for e in a.step_enemies[k]:
			if is_instance_valid(e) and e.get_meta("enemy") == kind:
				out.append(e)
	return out


## Shield goblin on open ground facing +X, player 1.5 m away on the given side.
func _shield_duel(a: Node, side: Vector3) -> Array:
	var s: Actor = _of_kind(a, &"shield")[0]
	var p: Actor = a.players()[0]
	_put(s, Vector3(0, 0.2, 110))
	s.move_state.facing = Vector3.RIGHT
	_put(p, s.global_position + side * 1.5)
	await wait_physics(2)
	return [s, p]


func test_shield_goblin_is_built_as_shield() -> void:
	var a := await _arena()
	var s: Actor = _of_kind(a, &"shield")[0]
	assert_true(s.shield, "has a shield")
	assert_eq(s.stats.max_health, 60)
	Net.leave()


func test_shield_blocks_light_from_front() -> void:
	var a := await _arena()
	var d := await _shield_duel(a, Vector3.RIGHT)
	assert_true(not Net.resolve_hit(d[1], d[0], &"light1"), "blocked")
	await wait_frames(2)
	assert_eq(d[0].stats.health, 60)
	Net.leave()


func test_shield_hit_from_behind_lands() -> void:
	var a := await _arena()
	var d := await _shield_duel(a, Vector3.LEFT)
	assert_true(Net.resolve_hit(d[1], d[0], &"light1"))
	await wait_frames(2)
	assert_true(d[0].stats.health < 60)
	Net.leave()


func test_heavy_breaks_guard_then_light_lands() -> void:
	var a := await _arena()
	var d := await _shield_duel(a, Vector3.RIGHT)
	assert_true(Net.resolve_hit(d[1], d[0], &"heavy"), "heavy lands from the front")
	assert_true(d[0].guard_break_left > 2.0, "guard broken")
	await wait_physics(30)
	d[0].move_state.facing = Vector3.RIGHT
	var hp: int = d[0].stats.health
	assert_true(Net.resolve_hit(d[1], d[0], &"light1"), "light lands while the guard is down")
	await wait_frames(2)
	assert_true(d[0].stats.health < hp)
	Net.leave()


func test_gate_opens_when_fort_cleared() -> void:
	var a := await _arena()
	var fort: Array = a.step_enemies[2]
	assert_eq(fort.size(), 10)
	for i in 9:
		Net.force_hit(fort[i], &"fall")
	await wait_physics(30)
	assert_true(a.gate_solid(), "still shut with one goblin left")
	Net.force_hit(fort[9], &"fall")
	assert_true(await until(func(): return not a.gate_solid(), 0.6), "opens once the fort is clear")
	Net.leave()


func test_fort_wipe_refills_and_relocks() -> void:
	var a := await _arena()
	var p: Actor = a.players()[0]
	Net.force_hit(a.step_enemies[0][0], &"fall") # one bridge goblin down behind us
	_put(p, a.course.campfires[2] + Vector3.UP * 0.2)
	await wait_physics(5)
	assert_eq(a.lit, 2)
	var fort: Array = a.step_enemies[2]
	for i in 10:
		Net.force_hit(fort[i], &"fall")
	assert_true(await until(func(): return not a.gate_solid(), 0.6), "gate opened")
	Net.force_hit(p, &"fall")
	assert_true(await until(func(): return not p.is_dead(), 4.0), "back after the wipe")
	await wait_physics(3)
	var alive_fort: Array = a.step_enemies[2].filter(func(e): return is_instance_valid(e) and not e.is_dead())
	assert_eq(alive_fort.size(), 10, "fort refilled")
	assert_true(a.gate_solid(), "gate shut again")
	var alive_bridge: Array = a.step_enemies[0].filter(func(e): return is_instance_valid(e) and not e.is_dead())
	assert_eq(alive_bridge.size(), 3, "bridge behind you not refilled")
	Net.leave()


# --- archers ---------------------------------------------------------------------------

func _archer_duel(a: Node, archer_at: Vector3, player_at: Vector3) -> Array:
	var ar: Actor = _of_kind(a, &"archer")[0]
	var p: Actor = a.players()[0]
	_put(ar, archer_at)
	_put(p, player_at)
	ar.source = ar.get_meta("brain")
	await wait_physics(2)
	return [ar, p]


func test_archer_is_built_as_archer() -> void:
	var a := await _arena()
	var ar: Actor = _of_kind(a, &"archer")[0]
	assert_eq(ar.stats.max_health, 25)
	assert_true(ar.get_meta("brain") is ArcherBrain)
	Net.leave()


func test_archer_shoots_player_in_range() -> void:
	var a := await _arena()
	var d := await _archer_duel(a, Vector3(0, 0.2, 104), Vector3(0, 0.2, 116))
	var p: Actor = d[1]
	assert_true(await until(func(): return p.stats.health < p.stats.max_health, 3.5), "hit by an arrow")
	assert_eq(p.stats.max_health - p.stats.health, 12)
	Net.leave()


func test_archer_backs_off_when_close() -> void:
	var a := await _arena()
	var d := await _archer_duel(a, Vector3(0, 0.2, 110), Vector3(0, 0.2, 115))
	var ar: Actor = d[0]
	var p: Actor = d[1]
	var start := ar.global_position.distance_to(p.global_position)
	await wait_physics(60)
	assert_true(ar.global_position.distance_to(p.global_position) > start + 0.5, "kept its distance")
	Net.leave()


func test_roll_through_arrow() -> void:
	var a := await _arena()
	var d := await _archer_duel(a, Vector3(0, 0.2, 104), Vector3(0, 0.2, 116))
	var p: Actor = d[1]
	var rolled := [0]
	for i in 210: # 3.5 s
		await wait_physics(1)
		for arrow in a.arrows.values():
			if is_instance_valid(arrow) and arrow.global_position.distance_to(p.global_position + Vector3.UP) < 2.0:
				if p.move_state.invuln_left <= 0.0:
					rolled[0] += 1
				p.move_state.invuln_left = 0.3
	assert_true(rolled[0] >= 1, "an arrow came")
	assert_eq(p.stats.health, p.stats.max_health, "rolling through it is safe")
	Net.leave()


func test_archer_stays_on_walkway() -> void:
	var a := await _arena()
	var spot: Vector3 = a.course.steps[2].enemies.filter(func(e): return e.kind == &"archer")[0].pos
	var d := await _archer_duel(a, spot, Vector3(spot.x * 0.6, 0.2, spot.z))
	var ar: Actor = d[0]
	await wait_physics(180)
	assert_true(ar.global_position.y > 2.5, "still up on the walkway (y %.1f)" % ar.global_position.y)
	Net.leave()
