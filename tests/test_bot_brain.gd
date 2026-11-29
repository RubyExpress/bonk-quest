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
