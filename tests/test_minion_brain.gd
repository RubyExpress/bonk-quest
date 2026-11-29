extends TestCase

const ACTOR := preload("res://actors/actor.tscn")


func _pair(dist: float) -> Array:
	var root := Node3D.new()
	add(root)
	var me: Actor = ACTOR.instantiate()
	var target: Actor = ACTOR.instantiate()
	target.add_to_group(&"players")
	root.add_child(me)
	root.add_child(target)
	me.global_position = Vector3.ZERO
	target.global_position = Vector3(0, 0, -dist)
	return [me, target]


func test_minion_chases_and_attacks() -> void:
	var p := _pair(10.0)
	var b := MinionBrain.new(1)
	var it := b.poll(p[0], 1.0 / 60.0)
	assert_true(it.move.wish_dir.dot(Vector3(0, 0, -1)) > 0.9, "chases: %s" % it.move.wish_dir)
	assert_true(not it.light)
	p[1].global_position = Vector3(0, 0, -1.5)
	it = b.poll(p[0], 1.0 / 60.0)
	assert_true(it.light, "attacks in range")


func test_minion_cooldown() -> void:
	var p := _pair(1.5)
	var b := MinionBrain.new(2)
	assert_true(b.poll(p[0], 1.0 / 60.0).light)
	var again := false
	for k in 47: # ~0.78 s
		if b.poll(p[0], 1.0 / 60.0).light:
			again = true
	assert_true(not again, "no second attack within 0.8 s")


func test_minion_ignores_far_and_dead() -> void:
	var p := _pair(30.0)
	var b := MinionBrain.new(3)
	var it := b.poll(p[0], 1.0 / 60.0)
	assert_near(it.move.wish_dir.length(), 0.0, 0.001, "idle when nobody within 18 m")
	p[1].global_position = Vector3(0, 0, -5)
	p[1].stats.take_damage(999, false)
	it = b.poll(p[0], 1.0 / 60.0)
	assert_near(it.move.wish_dir.length(), 0.0, 0.001, "ignores dead players")
