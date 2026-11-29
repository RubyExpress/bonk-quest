extends TestCase

const DT := 1.0 / 60.0


func _tick(obj, seconds: float) -> void:
	for k in int(round(seconds / DT)):
		obj.tick(DT)


func test_spend_allows_into_zero() -> void:
	var s := CombatStats.new()
	s.stamina = 5.0
	assert_true(s.spend(20.0), "allowed while stamina > 0")
	assert_near(s.stamina, 0.0, 0.0001)
	assert_true(not s.spend(5.0), "refused at 0")


func test_regen_after_delay() -> void:
	var s := CombatStats.new()
	s.spend(50.0)
	_tick(s, 0.5)
	assert_near(s.stamina, 50.0, 0.001, "no regen during delay")
	_tick(s, 0.2) # 0.7 s total → ~0.1 s of regen
	assert_true(s.stamina > 50.0 and s.stamina < 50.0 + 35.0 * 0.2, "regen started: %f" % s.stamina)
	_tick(s, 2.0)
	assert_near(s.stamina, 100.0, 0.001, "caps at max")


func test_invulnerable_takes_no_damage() -> void:
	var s := CombatStats.new()
	assert_eq(s.take_damage(30, true), 0)
	assert_eq(s.health, 100)
	assert_eq(s.take_damage(30, false), 30)
	assert_eq(s.health, 70)


func test_death_signal_once() -> void:
	var s := CombatStats.new()
	var deaths := [0]
	s.died.connect(func(): deaths[0] += 1)
	s.take_damage(500, false)
	s.take_damage(500, false)
	assert_eq(deaths[0], 1)
	assert_true(s.is_dead())
	assert_eq(s.health, 0)


func test_light_combo_chains() -> void:
	var s := CombatStats.new()
	var r := AttackRunner.new()
	assert_true(r.try_start(&"light1", s))
	var seen: Array[StringName] = [r.current.id]
	for k in 240:
		var ph := r.tick(DT, s)
		if ph == AttackRunner.Phase.RECOVERY:
			r.buffer_light()
		if r.current != null and seen[-1] != r.current.id:
			seen.append(r.current.id)
	assert_eq(seen, [&"light1", &"light2", &"light3"] as Array[StringName])
	assert_eq(r.tick(DT, s), AttackRunner.Phase.IDLE, "light3 does not chain")


func test_attack_needs_stamina() -> void:
	var s := CombatStats.new()
	s.stamina = 0.0
	var r := AttackRunner.new()
	assert_true(not r.try_start(&"heavy", s))
	s.stamina = 1.0
	assert_true(r.try_start(&"heavy", s))
	assert_near(s.stamina, 0.0, 0.001)


func test_phases_follow_timings() -> void:
	var s := CombatStats.new()
	var r := AttackRunner.new()
	r.try_start(&"heavy", s)
	var phase := AttackRunner.Phase.IDLE
	for k in 27: # 0.45 s
		phase = r.tick(DT, s)
	assert_eq(phase, AttackRunner.Phase.ACTIVE)
	for k in 34: # just past 1.0 s
		phase = r.tick(DT, s)
	assert_eq(phase, AttackRunner.Phase.IDLE)


func test_cannot_start_while_busy() -> void:
	var s := CombatStats.new()
	var r := AttackRunner.new()
	r.try_start(&"light1", s)
	assert_true(not r.try_start(&"heavy", s), "busy in windup")
