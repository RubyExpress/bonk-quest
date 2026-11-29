extends TestCase


func _run(brain: BossBrain, n: int, hp: float, rng: RandomNumberGenerator) -> Array[StringName]:
	var out: Array[StringName] = []
	var t := 0.0
	while out.size() < n:
		var pick := brain.choose(rng.randf_range(1.0, 20.0), hp, t)
		if pick != &"":
			out.append(pick)
		t += 0.1
	return out


func test_spin_when_close() -> void:
	var b := BossBrain.new(1)
	assert_eq(b.choose(3.0, 1.0, 0.0), &"spin")


func test_on_cooldown_returns_empty() -> void:
	var b := BossBrain.new(1)
	assert_true(b.choose(10.0, 1.0, 0.0) != &"")
	assert_eq(b.choose(10.0, 1.0, 0.5), &"")


func test_no_triple_repeat() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var picks := _run(BossBrain.new(5), 200, 0.4, rng)
	for i in range(2, picks.size()):
		assert_true(not (picks[i] == picks[i - 1] and picks[i] == picks[i - 2]), "triple at %d: %s" % [i, picks[i]])


func test_rain_only_phase2() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var calm := _run(BossBrain.new(8), 200, 1.0, rng)
	assert_true(not (&"squeak_rain" in calm), "no rain above 50%")
	var mad := _run(BossBrain.new(8), 200, 0.3, rng)
	assert_true(&"squeak_rain" in mad, "rain appears in phase 2")


func test_phase2_cooldown_shorter() -> void:
	var calm := BossBrain.new(2)
	var mad := BossBrain.new(2)
	calm.choose(10.0, 1.0, 0.0)
	mad.choose(10.0, 0.3, 0.0)
	assert_true(mad.next_time < calm.next_time, "mad %f < calm %f" % [mad.next_time, calm.next_time])
	assert_true(mad.phase2 and not calm.phase2)
