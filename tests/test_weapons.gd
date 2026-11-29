extends TestCase
## Weapon stats: each weapon is a scaled variant of the shared moveset.

const ACTOR := preload("res://actors/actor.tscn")


class Scripted extends InputSource:
	var light_until := 0.0
	var t := 0.0

	func poll(_actor: Actor, dt: float) -> ActorIntent:
		var it := ActorIntent.new()
		it.light = t < light_until
		t += dt
		return it


func test_variant_scales_base() -> void:
	var d := Attacks.get_def(Attacks.variant(&"light1", &"spoon"))
	assert_true(d != null, "spoon light1 exists")
	assert_eq(d.damage, 13)
	assert_near(d.windup, 0.12 / 0.75, 0.0001)
	assert_near(d.knockback, 3.0 * 1.6, 0.0001)
	assert_eq(d.heavy, false)
	assert_true(Attacks.get_def(Attacks.variant(&"heavy", &"spoon")).heavy, "heavy stays heavy")


func test_variant_chains_stay_on_weapon() -> void:
	var d := Attacks.get_def(&"light1@fish")
	assert_eq(d.next_light, &"light2@fish")
	assert_eq(Attacks.get_def(&"light3@fish").next_light, &"")


func test_baguette_is_base() -> void:
	assert_eq(Attacks.variant(&"heavy", &"baguette"), &"heavy")
	assert_eq(Attacks.base_id(&"light2@noodle"), &"light2")
	assert_eq(Attacks.base_id(&"heavy"), &"heavy")


func test_unknown_weapon_falls_back_to_baguette() -> void:
	assert_eq(Weapons.get_stats(&"lightsaber").damage, 1.0)


func _pair() -> Array:
	Net.leave()
	Net.start_offline()
	var root := add(Node3D.new())
	var a: Actor = ACTOR.instantiate()
	var t: Actor = ACTOR.instantiate()
	a.name = "A"
	t.name = "T"
	t.team = 2
	root.add_child(a)
	root.add_child(t)
	return [a, t]


func test_noodle_hit_passes_host_reach() -> void:
	var p := _pair()
	var a: Actor = p[0]
	var t: Actor = p[1]
	a.global_position = Vector3.ZERO
	t.global_position = Vector3(4.85, 0, 0)
	await wait_physics(2)
	assert_true(not Net.resolve_hit(a, t, &"light1"), "baguette can't reach 4.85 m")
	a.set_weapon(&"pool_noodle")
	assert_true(Net.resolve_hit(a, t, Attacks.variant(&"light1", &"pool_noodle")), "noodle reaches 4.85 m")
	Net.leave()


func test_set_look_applies_weapon() -> void:
	var p := _pair()
	var a: Actor = p[0]
	var c := Customization.new()
	c.weapon = &"fish"
	a.set_look(c)
	assert_eq(a.weapon, &"fish")
	assert_eq(a.light_attack, &"light1@fish")
	assert_eq(a.heavy_attack, &"heavy@fish")
	assert_near(a.attack_scale, 0.9, 0.0001)
	Net.leave()


func test_swap_mid_swing_is_clean() -> void:
	var root := add(Node3D.new()) as Node3D
	LevelKit.box(root, Vector3(40, 1, 40), Vector3(0, -0.5, 0), Color.WHITE)
	var a: Actor = ACTOR.instantiate()
	var src := Scripted.new()
	src.light_until = 0.05
	a.source = src
	add(a)
	a.global_position = Vector3(0, 0.05, 0)
	await wait_physics(2)
	assert_eq(a.runner.phase, AttackRunner.Phase.WINDUP, "swinging")
	a.set_weapon(&"spoon")
	await wait_physics(60)
	assert_eq(a.runner.phase, AttackRunner.Phase.IDLE, "swing finished or cancelled")
	src.t = 0.0
	await wait_physics(2)
	assert_true(a.runner.current != null, "new swing started")
	assert_eq(a.runner.current.id, &"light1@spoon")


func test_mallet_builds_and_is_not_customizable() -> void:
	var holder := add(Node3D.new()) as Node3D
	BeanRig.build_weapon_mesh(holder, &"mega_mallet")
	assert_true(holder.get_child_count() >= 2, "mallet has a handle and a head")
	assert_true(not (&"mega_mallet" in PartCatalog.ids(&"weapon")), "not in the customizer")
	assert_true(Customization.from_dict({"weapon": "mega_mallet"}).weapon != &"mega_mallet", "can't be smuggled in via a profile")
	assert_eq(PartCatalog.weapon_name(&"mega_mallet"), "Mega Mallet")
	assert_eq(PartCatalog.weapon_name(&"fish"), "Rubber Fish")


func test_actor_holding_mallet_rebuilds_mesh() -> void:
	var p := _pair()
	var a: Actor = p[0]
	await wait_frames(1)
	a.set_weapon(&"mega_mallet")
	await wait_frames(1)
	assert_eq(a.weapon, &"mega_mallet")
	assert_true(a.rig.weapon.get_child_count() >= 2, "mallet mesh in hand")
	Net.leave()
