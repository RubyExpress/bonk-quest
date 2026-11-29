extends TestCase
## Brawl pickups: rules, host grabs, weapon drops, restocking, network delivery.

const NetScript := preload("res://net/net.gd")
const ACTOR := preload("res://actors/actor.tscn")

var _roots: Array[Node] = []


# --- rules ---------------------------------------------------------------------

func test_can_take_rules() -> void:
	Net.leave()
	Net.start_offline()
	var a: Actor = ACTOR.instantiate()
	add(a)
	assert_true(not PickupRules.can_take(&"heal", a), "full health refuses heal")
	a.stats.health = 50
	assert_true(PickupRules.can_take(&"heal", a))
	a.has_life = true
	assert_true(not PickupRules.can_take(&"life", a), "one life max")
	a.has_life = false
	assert_true(PickupRules.can_take(&"life", a))
	assert_true(not PickupRules.can_take(&"weapon", a, &"baguette"), "same weapon refused")
	assert_true(PickupRules.can_take(&"weapon", a, &"fish"))
	assert_true(PickupRules.can_take(&"speed", a))
	a.stats.take_damage(999, false)
	assert_true(not PickupRules.can_take(&"speed", a), "the KO'd can't grab")
	Net.leave()


func test_roll_by_category() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var kinds := {}
	var weapons := {}
	for i in 60:
		var p := PickupRules.roll(&"power", rng)
		kinds[p.kind] = true
		var w := PickupRules.roll(&"weapon", rng)
		assert_eq(w.kind, &"weapon")
		weapons[w.weapon] = true
	assert_eq(kinds.keys().size(), 2, "power rolls speed or bonk")
	assert_true(kinds.has(&"speed") and kinds.has(&"bonk"))
	assert_eq(weapons.keys().size(), 4, "all four regular weapons appear")
	assert_true(not weapons.has(&"mega_mallet"), "the mallet never rolls on a weapon spot")
	assert_eq(PickupRules.roll(&"mallet", rng).weapon, &"mega_mallet")
	assert_eq(PickupRules.roll(&"life", rng).kind, &"life")
	assert_eq(PickupRules.roll(&"heal", rng).kind, &"heal")


# --- in a practice Brawl -------------------------------------------------------

func _brawl() -> Node:
	Net.leave()
	var b: Node = load("res://modes/brawl.tscn").instantiate()
	add(b)
	assert_true(await until(func(): return b.started and b.local_actor != null, 3.0), "brawl started")
	await wait_physics(2)
	return b


func _spot_index(b: Node, cat: StringName) -> int:
	for i in b.spots.size():
		if b.spots[i].cat == cat and b.spots[i].pos.y < 0.5:
			return i
	return -1


func _freeze_bots(b: Node) -> void:
	for f in b.fighters():
		if f != b.local_actor:
			f.source = null
			f.set_physics_process(false)
			f.global_position += Vector3(0, 0, 300) # far away, can't interfere


func _place(a: Actor, at: Vector3) -> void:
	a.global_position = at + Vector3.UP * 0.1
	a.net_pos = a.global_position
	a.velocity = Vector3.ZERO


func test_heal_pickup_heals() -> void:
	var b := await _brawl()
	_freeze_bots(b)
	var i := _spot_index(b, &"heal")
	assert_true(b.pickups[i].available, "stocked at match start")
	var me: Actor = b.local_actor
	me.stats.health = 40
	_place(me, b.spots[i].pos)
	await wait_physics(5)
	assert_eq(me.stats.health, 90)
	assert_true(not b.pickups[i].available, "taken")
	Net.leave()


func test_one_grab_per_pickup() -> void:
	var b := await _brawl()
	_freeze_bots(b)
	var i := _spot_index(b, &"heal")
	var me: Actor = b.local_actor
	var other: Actor = b.get_tree().get_nodes_in_group(&"bots")[0]
	for a in [me, other]:
		a.stats.health = 40
		_place(a, b.spots[i].pos)
	await wait_physics(5)
	var healed: int = [me.stats.health, other.stats.health].filter(func(h): return h == 90).size()
	assert_eq(healed, 1, "exactly one fighter got the heal (me %d, bot %d)" % [me.stats.health, other.stats.health])
	Net.leave()


func test_weapon_swap_drops_old() -> void:
	var b := await _brawl()
	_freeze_bots(b)
	var i := _spot_index(b, &"weapon")
	var me: Actor = b.local_actor
	me.set_weapon(&"baguette")
	b.restock(i, &"weapon", &"fish")
	_place(me, b.spots[i].pos)
	await wait_physics(5)
	assert_eq(me.weapon, &"fish")
	var dropped: Array = b.pickups.values().filter(func(p): return p.index >= 1000 and p.weapon == &"baguette" and p.available)
	assert_eq(dropped.size(), 1, "old baguette left on the ground")
	await wait_physics(30)
	assert_eq(me.weapon, &"fish", "you don't instantly re-grab your own dropped weapon")
	Net.leave()


func test_no_restock_outside_storm() -> void:
	var b := await _brawl()
	_freeze_bots(b)
	var far := -1
	var near := -1
	for i in b.spots.size():
		var r := Vector2(b.spots[i].pos.x, b.spots[i].pos.z).length()
		if b.spots[i].cat == &"heal" and r > 45.0 and far < 0:
			far = i
		if b.spots[i].cat == &"heal" and r < 30.0 and near < 0:
			near = i
	assert_true(far >= 0 and near >= 0)
	var me: Actor = b.local_actor
	for i in [far, near]:
		b.take(i, me)
	b.match_time = 83.0 # ring at 38 m
	b.tick_pickups(PickupRules.RESPAWN_TIME + 1.0)
	assert_true(not b.pickups[far].available, "spot outside the storm stays empty")
	assert_true(b.pickups[near].available, "spot inside the storm restocks")
	Net.leave()


func test_mallet_appears_after_delay() -> void:
	var b := await _brawl()
	var m := -1
	for i in b.spots.size():
		if b.spots[i].cat == &"mallet":
			m = i
	assert_true(not b.pickups[m].available, "no mallet at the start")
	b.match_time = PickupRules.MALLET_DELAY + 0.5
	b.tick_pickups(0.1)
	assert_true(b.pickups[m].available, "mallet appears")
	assert_eq(b.pickups[m].weapon, &"mega_mallet")
	Net.leave()


func test_pickup_list_for_bots() -> void:
	var b := await _brawl()
	var list: Array = b.pickup_list()
	assert_eq(list.size(), b.spots.size())
	var e: Dictionary = list[0]
	for k in ["index", "pos", "kind", "available", "path"]:
		assert_true(e.has(k), "entry has " + k)
	Net.leave()


# --- over the network ------------------------------------------------------------

func _side(side_name: String) -> Node:
	var root := Node.new()
	root.name = side_name
	add(root)
	tree.set_multiplayer(SceneMultiplayer.new(), root.get_path())
	_roots.append(root)
	var n: Node = NetScript.new()
	n.name = "Net"
	n.local_profile = Customization.new()
	root.add_child(n)
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	LevelKit.box(world, Vector3(80, 1, 80), Vector3(0, -0.5, 0), Color.WHITE)
	return n


func _teardown(nets: Array) -> void:
	for n in nets:
		if is_instance_valid(n):
			n.leave()
	var paths: Array[NodePath] = []
	for r in _roots:
		if is_instance_valid(r):
			paths.append(r.get_path())
			r.queue_free()
	await tree.process_frame
	await tree.process_frame
	for p in paths:
		tree.set_multiplayer(null, p)
	_roots.clear()


func test_client_pickup_applies_on_owner() -> void:
	var h := _side("HostP")
	var c := _side("ClientP")
	h.host(17795)
	c.join("127.0.0.1", 17795)
	assert_true(await until(func(): return h.profiles.size() == 2, 3.0), "connected")
	var cid: int = c.multiplayer.get_unique_id()
	var copies := []
	for side in [h, c]:
		var a: Actor = ACTOR.instantiate()
		a.name = str(cid)
		a.set_multiplayer_authority(cid)
		side.get_parent().get_node("World").add_child(a)
		copies.append(a)
	var host_copy: Actor = copies[0]
	var client_copy: Actor = copies[1]
	await wait_frames(5)
	host_copy.apply_pickup.rpc(&"speed", &"")
	assert_true(await until(func(): return client_copy.buffs.has(&"speed"), 2.0), "client's own copy gets the buff")
	assert_near(client_copy.model.tuning.walk_speed, 8.4, 0.001, "and actually moves faster")
	# A client can't hand itself pickups.
	client_copy.apply_pickup.rpc(&"life", &"")
	await wait_frames(10)
	assert_true(not host_copy.has_life, "host ignores pickups claimed by a client")
	await _teardown([h, c])


func test_hud_shows_weapon_buffs_and_life() -> void:
	var b := await _brawl()
	var me: Actor = b.local_actor
	var hud: Hud = b.hud
	me.apply_pickup(&"weapon", &"fish")
	me.apply_pickup(&"life", &"")
	me.apply_pickup(&"speed", &"")
	await wait_frames(3)
	assert_true(hud._weapon_label.text.contains("Rubber Fish"), "weapon shown: " + hud._weapon_label.text)
	assert_true(hud._life_label.visible, "extra life shown")
	assert_eq(hud._buff_box.get_child_count(), 1, "one buff bar")
	assert_true((hud._buff_box.get_child(0).get_child(0) as Label).text.contains("SPEED"))
	assert_true(hud._toast.visible and hud._toast.text != "", "pickup toast")
	var bot: Actor = b.get_tree().get_nodes_in_group(&"bots")[0]
	bot.apply_pickup(&"life", &"")
	assert_true(bot.name_tag.text.begins_with("♥"), "others see who holds a life: " + bot.name_tag.text)
	Net.leave()


func test_two_fighters_on_a_weapon_pile_dont_swap_forever() -> void:
	var b := await _brawl()
	_freeze_bots(b)
	var me: Actor = b.local_actor
	var bot: Actor = b.get_tree().get_nodes_in_group(&"bots")[0]
	var i := _spot_index(b, &"weapon")
	me.set_weapon(&"baguette")
	bot.set_weapon(&"spoon")
	b.restock(i, &"weapon", &"fish")
	var swaps := [0]
	for a in [me, bot]:
		_place(a, b.spots[i].pos)
		a.picked_up.connect(func(_k, _w): swaps[0] += 1)
	await wait_physics(180)
	assert_true(swaps[0] <= 2, "weapons changed hands %d times in 3 s" % swaps[0])
	Net.leave()
