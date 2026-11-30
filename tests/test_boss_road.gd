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
