extends TestCase


func test_round_trip() -> void:
	var c := Customization.new()
	c.display_name = "Sir Bonk"
	c.body_color = Color(0.2, 0.4, 0.9)
	c.head_scale = 1.7
	c.height = 0.8
	c.belly = 1.4
	c.hat = &"viking"
	c.face = &"shades"
	c.weapon = &"fish"
	var d := Customization.from_dict(c.to_dict())
	assert_eq(d.display_name, "Sir Bonk")
	assert_true(d.body_color.is_equal_approx(c.body_color) or d.body_color.to_html(false) == c.body_color.to_html(false))
	assert_near(d.head_scale, 1.7, 0.001)
	assert_near(d.height, 0.8, 0.001)
	assert_near(d.belly, 1.4, 0.001)
	assert_eq(d.hat, &"viking")
	assert_eq(d.face, &"shades")
	assert_eq(d.weapon, &"fish")


func test_from_dict_sanitizes() -> void:
	var c := Customization.from_dict({"head_scale": 99, "hat": "bazooka", "display_name": ""})
	assert_near(c.head_scale, 2.0, 0.001)
	assert_eq(c.hat, &"none")
	assert_eq(c.display_name, "Bean")
	var empty := Customization.from_dict({})
	var def := Customization.new()
	assert_eq(empty.to_dict(), def.to_dict(), "empty dict gives defaults")
	var junk := Customization.from_dict({"head_scale": "big", "body_color": 5, "weapon": null, "height": -3.0})
	assert_near(junk.head_scale, 1.0, 0.001, "wrong type falls back")
	assert_eq(junk.weapon, def.weapon)
	assert_near(junk.height, 0.6, 0.001, "clamped low")
	var long := Customization.from_dict({"display_name": "  ThisNameIsWayTooLongForATag  "})
	assert_eq(long.display_name.length(), 16)


func test_random_is_valid() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 100:
		var c := Customization.random(rng)
		assert_true(PartCatalog.is_valid(&"hat", c.hat), "hat %s" % c.hat)
		assert_true(PartCatalog.is_valid(&"face", c.face), "face %s" % c.face)
		assert_true(PartCatalog.is_valid(&"weapon", c.weapon), "weapon %s" % c.weapon)
		assert_true(c.head_scale >= 0.6 and c.head_scale <= 2.0)


func test_rig_apply_builds_parts() -> void:
	var rig := BeanRig.new()
	add(rig)
	var c := Customization.new()
	c.hat = &"propeller"
	rig.apply(c)
	for part in ["Body", "Head", "Hat", "Weapon"]:
		assert_true(rig.find_child(part, true, false) != null, "missing %s" % part)
