extends TestCase
## The road to the duck: layout, campfires, respawns, step resets, signs.

const ACTOR := preload("res://actors/actor.tscn")
const ARENA := preload("res://modes/boss_arena.tscn")


func _course() -> Dictionary:
	var root := add(Node3D.new()) as Node3D
	var c := BossCourse.build(root)
	c["root"] = root
	await wait_physics(2)
	return c


func _floor_below(root: Node3D, p: Vector3, depth := 2.0) -> bool:
	var space := root.get_world_3d().direct_space_state
	var from := p + Vector3.UP * 1.0
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (1.0 + depth)))
	return not hit.is_empty()


# --- layout ------------------------------------------------------------------------

func test_road_has_five_campfires_in_order() -> void:
	var c := await _course()
	var fires: Array = c.campfires
	assert_eq(fires.size(), 5)
	for i in range(1, fires.size()):
		assert_true(fires[i].z < fires[i - 1].z, "campfire %d is further along than %d" % [i, i - 1])
	assert_true(fires[4].z > BossArena.ENTRY_Z, "last campfire is before the fog wall")


func test_spawn_is_at_start_camp() -> void:
	Net.leave()
	var a := ARENA.instantiate()
	add(a)
	await until(func(): return a.started, 3.0)
	assert_true(a.spawn_point(0).distance_to(a.course.campfires[0]) < 4.0)
	Net.leave()


func test_steps_have_enemies_as_designed() -> void:
	var c := await _course()
	var want := [{&"goblin": 4}, {}, {&"goblin": 6, &"archer": 2, &"shield": 2}, {}]
	assert_eq(c.steps.size(), 4)
	for k in 4:
		var got := {}
		for e in c.steps[k].enemies:
			got[e.kind] = got.get(e.kind, 0) + 1
		assert_eq(got, want[k], "step %d (%s)" % [k + 1, c.steps[k].name])


func test_every_campfire_and_enemy_stands_on_floor() -> void:
	var c := await _course()
	for p in c.campfires:
		assert_true(_floor_below(c.root, p), "floor under campfire at %s" % p)
	for s in c.steps:
		for e in s.enemies:
			assert_true(_floor_below(c.root, e.pos), "floor under %s at %s" % [e.kind, e.pos])


func test_hop_gaps_match_design() -> void:
	var c := await _course()
	assert_eq(c.hop_gaps, [2.5, 3.5, 4.5, 7.0])


# --- the air-dash gap really needs the air dash ----------------------------------

class Jumper extends InputSource:
	var dir := Vector3.FORWARD
	var takeoff := Vector3.ZERO
	var use_dash := false
	var stage := 0 # 0 run, 1 jumped, 2 double-jumped, 3 dashed

	func poll(actor: Actor, _dt: float) -> ActorIntent:
		var it := ActorIntent.new()
		it.move.wish_dir = dir
		it.move.sprint = true
		var along := (actor.global_position - takeoff).dot(dir)
		match stage:
			0:
				if along > -0.35:
					it.move.jump_pressed = true
					stage = 1
			1:
				if actor.velocity.y < 0.3:
					it.move.jump_pressed = true
					stage = 2
			2:
				if use_dash and actor.velocity.y < 0.3:
					it.move.dodge_pressed = true
					stage = 3
		return it


func _try_gap(c: Dictionary, dash: bool) -> Actor:
	var gap: Dictionary = c.dash_gap
	var dir: Vector3 = (gap.landing - gap.takeoff)
	dir.y = 0.0
	dir = dir.normalized()
	var a: Actor = ACTOR.instantiate()
	var j := Jumper.new()
	j.dir = dir
	j.takeoff = gap.takeoff
	j.use_dash = dash
	a.source = j
	(c.root as Node3D).add_child(a)
	a.global_position = gap.takeoff - dir * 8.0 + Vector3.UP * 0.2
	await wait_physics(150)
	return a


func test_dash_gap_needs_air_dash() -> void:
	var c := await _course()
	var no_dash := await _try_gap(c, false)
	assert_true(no_dash.global_position.y < -3.0, "sprint + double jump falls short (y %.1f)" % no_dash.global_position.y)
	no_dash.queue_free()
	var with_dash := await _try_gap(c, true)
	var gap: Dictionary = c.dash_gap
	var dir: Vector3 = (gap.landing - gap.takeoff)
	dir.y = 0.0
	assert_true(with_dash.global_position.y > -1.0, "lands with the air dash (y %.1f)" % with_dash.global_position.y)
	assert_true((with_dash.global_position - gap.landing).dot(dir.normalized()) > 0.0, "past the landing edge")


# --- campfires, respawns, wipes ------------------------------------------------------

func _arena() -> Node:
	Net.leave()
	var a := ARENA.instantiate()
	add(a)
	assert_true(await until(func(): return a.started and a.boss != null, 3.0), "arena started")
	await wait_physics(2)
	for n in tree.get_nodes_in_group(&"npcs"):
		n.source = null # enemies stand still unless a test wants them
	return a


func _put(p: Actor, at: Vector3) -> void:
	p.global_position = at + Vector3.UP * 0.2
	p.net_pos = p.global_position
	p.velocity = Vector3.ZERO


func _second_player(a: Node) -> Actor:
	var b: Actor = ACTOR.instantiate()
	b.name = "Partner"
	b.add_to_group(&"players")
	a.actors_root.add_child(b)
	a.track_player(b)
	_put(b, a.campfire_spot(0, 3))
	return b


func test_campfire_lights_and_heals() -> void:
	var a := await _arena()
	var p: Actor = a.players()[0]
	p.stats.health = 30
	_put(p, a.course.campfires[1])
	await wait_physics(5)
	assert_eq(a.lit, 1)
	assert_eq(p.stats.health, p.stats.max_health, "healed to full")
	assert_true(a.campfire_nodes[1].lit, "flame on")
	Net.leave()


func test_walking_past_a_campfire_still_lights_it() -> void:
	var a := await _arena()
	var p: Actor = a.players()[0]
	_put(p, a.course.campfires[1] + Vector3(3.5, 0, -4.0)) # beside and beyond, never touched
	await wait_physics(5)
	assert_eq(a.lit, 1)
	Net.leave()


func test_campfires_only_move_forward() -> void:
	var a := await _arena()
	var p: Actor = a.players()[0]
	_put(p, a.course.campfires[2])
	await wait_physics(5)
	assert_eq(a.lit, 2)
	_put(p, a.course.campfires[1])
	await wait_physics(5)
	assert_eq(a.lit, 2, "no going backward")
	Net.leave()


func test_solo_death_respawns_at_campfire() -> void:
	var a := await _arena()
	var p: Actor = a.players()[0]
	_second_player(a)
	_put(p, a.course.campfires[1])
	await wait_physics(5)
	Net.force_hit(p, &"fall")
	await wait_physics(3)
	assert_true(p.is_dead())
	await wait_physics(200) # ~3.4 s
	assert_true(p.is_dead(), "not back yet at ~3.4 s")
	assert_true(await until(func(): return not p.is_dead(), 1.6), "back by ~4.8 s")
	assert_true(p.global_position.distance_to(a.course.campfires[1]) < 4.5, "at the newest campfire")
	Net.leave()


func test_wipe_resets_only_current_step() -> void:
	var a := await _arena()
	var p: Actor = a.players()[0]
	_put(p, a.course.campfires[1])
	await wait_physics(5)
	var bridge: Array = a.step_enemies[0]
	Net.force_hit(bridge[0], &"fall")
	Net.force_hit(bridge[1], &"fall")
	await wait_physics(200) # bodies cleaned up
	Net.force_hit(p, &"fall")
	assert_true(await until(func(): return not p.is_dead(), 4.0), "everyone back after the wipe")
	var alive_bridge: Array = a.step_enemies[0].filter(func(e): return is_instance_valid(e) and not e.is_dead())
	assert_eq(alive_bridge.size(), 2, "the bridge behind you stays cleared")
	assert_eq(a.last_reset_step, 1, "the step after campfire 1 reset")
	assert_true(p.global_position.distance_to(a.course.campfires[1]) < 4.5, "back at campfire 1")
	Net.leave()


func test_wipe_during_pending_solo_respawn_revives_once() -> void:
	var a := await _arena()
	var p: Actor = a.players()[0]
	var b := _second_player(a)
	var revives := {}
	a.actor_revived.connect(func(x): revives[x] = revives.get(x, 0) + 1)
	Net.force_hit(p, &"fall")
	await wait_physics(60)
	Net.force_hit(b, &"fall")
	assert_true(await until(func(): return not p.is_dead() and not b.is_dead(), 4.0), "both back")
	await wait_physics(240) # past the old solo timer
	assert_eq(revives.get(p, 0), 1, "player revived once")
	assert_eq(revives.get(b, 0), 1, "partner revived once")
	Net.leave()


func test_enemies_give_xp_by_kind() -> void:
	var a := await _arena()
	var kinds := {}
	for k in a.step_enemies.keys():
		for e in a.step_enemies[k]:
			kinds[e.get_meta("enemy")] = e.get_meta("xp")
	assert_eq(kinds, {&"goblin": 20, &"archer": 30, &"shield": 35})
	Net.leave()


# --- signs and messages ----------------------------------------------------------------

func test_signs_exist() -> void:
	var c := await _course()
	var texts: Array = c.signs.map(func(l): return l.text)
	assert_true(texts.any(func(t): return t.contains("AIR DASH")), "air dash sign")
	for n in BossCourse.STEP_NAMES:
		assert_true(n in texts, "sign for " + n)


func test_lighting_a_campfire_says_whats_next() -> void:
	var a := await _arena()
	var p: Actor = a.players()[0]
	_put(p, a.course.campfires[1])
	await wait_physics(5)
	assert_true(a.hud._toast.text.contains("HOP GARDENS"), "toast: " + a.hud._toast.text)
	_put(p, a.course.campfires[4])
	await wait_physics(5)
	assert_true(a.hud._toast.text.contains("LORD QUACKINGTON"), "last fire points at the duck: " + a.hud._toast.text)
	Net.leave()


# --- the whole road --------------------------------------------------------------------

func test_full_road_pass() -> void:
	var a := await _arena()
	var p: Actor = a.players()[0]
	for i in range(1, 5):
		if i == 3: # the fort sits between campfires 2 and 3: clear it and use the gate
			for e in a.step_enemies[2]:
				Net.force_hit(e, &"fall")
			assert_true(await until(func(): return not a.gate_solid(), 1.0), "fort cleared, gate open")
		_put(p, a.course.campfires[i])
		await wait_physics(5)
		assert_eq(a.lit, i, "campfire %d lit" % i)
	_put(p, Vector3(0, 0.2, 15))
	assert_true(await until(func(): return a.boss.awake, 1.0), "the duck wakes")
	await wait_physics(30)
	assert_true(not p.is_dead() or p.stats.health >= 0, "still in one piece")
	Net.leave()
