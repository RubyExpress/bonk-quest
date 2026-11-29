extends TestCase
## Power-ups (speed, Big Bonk), heals and post-respawn protection on Actor.

const ACTOR := preload("res://actors/actor.tscn")


func _pair() -> Array:
	Net.leave()
	Net.start_offline()
	var root := add(Node3D.new()) as Node3D
	LevelKit.box(root, Vector3(40, 1, 40), Vector3(0, -0.5, 0), Color.WHITE)
	var a: Actor = ACTOR.instantiate()
	var t: Actor = ACTOR.instantiate()
	a.name = "A"
	t.name = "T"
	t.team = 2
	root.add_child(a)
	root.add_child(t)
	a.global_position = Vector3(0, 0.05, 0)
	t.global_position = Vector3(1.5, 0.05, 0)
	return [a, t]


func test_heal_caps_at_max() -> void:
	var a: Actor = _pair()[0]
	a.stats.health = 70
	a.heal(50)
	assert_eq(a.stats.health, 100)
	a.stats.health = 20
	a.heal(50)
	assert_eq(a.stats.health, 70)
	Net.leave()


func test_speed_buff_expires() -> void:
	var a: Actor = _pair()[0]
	var shared := a.model.tuning
	a.add_buff(&"speed", 10.0)
	assert_near(a.model.tuning.walk_speed, 8.4, 0.001)
	assert_near(a.model.tuning.sprint_speed, 9.5 * 1.4, 0.001)
	assert_near(shared.walk_speed, 6.0, 0.001, "the shared tuning is untouched")
	for i in 101:
		a.tick_buffs(0.1)
	assert_true(not a.buffs.has(&"speed"), "expired")
	assert_near(a.model.tuning.walk_speed, 6.0, 0.001)
	Net.leave()


func test_refreshing_a_buff_resets_its_timer() -> void:
	var a: Actor = _pair()[0]
	a.add_buff(&"bonk", 10.0)
	a.tick_buffs(8.0)
	a.add_buff(&"bonk", 10.0)
	assert_near(a.buffs[&"bonk"], 10.0, 0.001)
	Net.leave()


func test_bonk_multiplies_damage_and_knockback() -> void:
	var p := _pair()
	var a: Actor = p[0]
	var t: Actor = p[1]
	await wait_physics(2)
	assert_true(Net.resolve_hit(a, t, &"light1"))
	await wait_frames(2)
	assert_eq(t.stats.health, 90)
	var plain_kb := Vector2(t.velocity.x, t.velocity.z).length()
	t.stats.heal_full()
	t.velocity = Vector3.ZERO
	t.global_position = Vector3(1.5, 0.05, 0)
	await wait_physics(30)
	a.add_buff(&"bonk", 10.0)
	assert_near(a.hit_mult(), 1.5, 0.001)
	assert_true(Net.resolve_hit(a, t, &"light1"))
	await wait_frames(2)
	assert_eq(t.stats.health, 85)
	var bonk_kb := Vector2(t.velocity.x, t.velocity.z).length()
	assert_near(bonk_kb, plain_kb * 1.5, 0.05, "knockback x1.5")
	Net.leave()


func test_protected_ignores_ring_and_hits() -> void:
	var p := _pair()
	var a: Actor = p[0]
	var t: Actor = p[1]
	await wait_physics(2)
	t.protect(2.0)
	Net.force_hit(t, &"ring")
	await wait_frames(2)
	assert_eq(t.stats.health, 100, "ring can't hurt a protected bean")
	assert_true(not Net.resolve_hit(a, t, &"light1"), "host rejects hits on a protected bean")
	t.tick_buffs(2.1)
	assert_true(t.protect_left <= 0.0)
	assert_true(t.rig.visible, "blinking stops visible")
	Net.leave()
