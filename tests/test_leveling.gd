extends TestCase


func test_xp_curve() -> void:
	assert_eq(Leveling.xp_to_next(1), 50)
	assert_eq(Leveling.xp_to_next(4), 125)


func test_multi_level_gain() -> void:
	var l := Leveling.new()
	assert_eq(l.add_xp(200), 2) # 50 + 75 = 125 used, 75 left... level 3 needs 100
	assert_eq(l.level, 3)
	assert_eq(l.xp, 75)
	assert_eq(l.unspent, 2)


func test_spend_requires_points() -> void:
	var l := Leveling.new()
	assert_true(not l.spend(&"vigor"))
	l.add_xp(50)
	assert_true(l.spend(&"vigor"))
	assert_eq(l.unspent, 0)
	assert_true(not l.spend(&"bogus"), "unknown stat")


func test_apply_vigor() -> void:
	var l := Leveling.new()
	l.add_xp(50)
	l.spend(&"vigor")
	var s := CombatStats.new()
	l.apply_to(s)
	assert_eq(s.max_health, 110)
	l.add_xp(75)
	l.spend(&"strength")
	l.apply_to(s)
	assert_eq(s.max_health, 110, "apply is idempotent from base")
	assert_near(s.damage_mult, 1.08, 0.0001)
