extends TestCase
## Two Net nodes in one process, each under its own SceneMultiplayer branch.

const NetScript := preload("res://net/net.gd")
const ACTOR := preload("res://actors/actor.tscn")

var _roots: Array[Node] = []


func _profile(n: String) -> Customization:
	var c := Customization.new()
	c.display_name = n
	return c


func _side(side_name: String, who: String) -> Node:
	var root := Node.new()
	root.name = side_name
	add(root)
	tree.set_multiplayer(SceneMultiplayer.new(), root.get_path())
	_roots.append(root)
	var n: Node = NetScript.new()
	n.name = "Net"
	n.local_profile = _profile(who)
	root.add_child(n)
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


func test_host_and_join_loopback() -> void:
	var h := _side("HostA", "Hosty")
	var c := _side("ClientA", "Clienty")
	assert_eq(h.host(17777), OK)
	var ok := [false]
	c.connected_ok.connect(func(): ok[0] = true)
	assert_eq(c.join("127.0.0.1", 17777), OK)
	assert_true(await until(func(): return ok[0] and h.profiles.size() == 2, 2.0), "connected both ways")
	await _teardown([c, h])


func test_profiles_exchanged() -> void:
	var h := _side("HostB", "Hosty")
	var c := _side("ClientB", "Clienty")
	h.host(17778)
	c.join("127.0.0.1", 17778)
	var both := func(): return c.profiles.size() == 2 and h.profiles.size() == 2
	assert_true(await until(both, 3.0), "profiles synced")
	var names_c: Array = c.profiles.values().map(func(d): return d.display_name)
	var names_h: Array = h.profiles.values().map(func(d): return d.display_name)
	assert_true("Hosty" in names_c, "client sees host: %s" % [names_c])
	assert_true("Clienty" in names_h, "host sees client: %s" % [names_h])
	await _teardown([c, h])


func test_bad_profile_sanitized() -> void:
	var h := _side("HostC", "Hosty")
	var c := _side("ClientC", "Clienty")
	h.host(17779)
	c.join("127.0.0.1", 17779)
	assert_true(await until(func(): return h.profiles.size() == 2, 3.0))
	var cid: int = c.multiplayer.get_unique_id()
	c.submit_profile.rpc_id(1, {"head_scale": 99, "display_name": "X", "hat": "bazooka"})
	assert_true(await until(func(): return h.profiles[cid].display_name == "X", 2.0), "resubmitted")
	assert_near(h.profiles[cid].head_scale, 2.0, 0.001)
	assert_eq(h.profiles[cid].hat, &"none")
	await _teardown([c, h])


func test_join_timeout() -> void:
	var c := _side("ClientD", "Lonely")
	var reason := [""]
	c.connection_failed.connect(func(r): reason[0] = r)
	c.join("127.0.0.1", 17999)
	assert_true(await until(func(): return reason[0] != "", 6.5), "failed in time")
	assert_eq(reason[0], "Couldn't reach host")
	await _teardown([c])


func test_client_handles_server_close() -> void:
	var h := _side("HostE", "Hosty")
	var c := _side("ClientE", "Clienty")
	h.host(17780)
	c.join("127.0.0.1", 17780)
	assert_true(await until(func(): return c.profiles.size() == 2, 3.0))
	var closed := [false]
	c.server_closed.connect(func(): closed[0] = true)
	h.leave()
	assert_true(await until(func(): return closed[0], 3.0), "client noticed")
	assert_true(not c.is_online(), "client back offline")
	await _teardown([c, h])


func test_host_rejects_far_hit() -> void:
	var n := _side("Solo", "Solo")
	var root: Node = _roots[-1]
	var a: Actor = ACTOR.instantiate()
	var t: Actor = ACTOR.instantiate()
	a.name = "A"
	t.name = "T"
	t.team = 2
	root.add_child(a)
	root.add_child(t)
	a.global_position = Vector3.ZERO
	t.global_position = Vector3(10, 0, 0)
	await wait_physics(2)
	assert_true(not n.resolve_hit(a, t, &"light1"), "10 m away is rejected")
	assert_eq(t.stats.health, 100)
	t.global_position = Vector3(1.5, 0, 0)
	assert_true(n.resolve_hit(a, t, &"light1"), "1.5 m away lands")
	await wait_frames(2)
	assert_eq(t.stats.health, 90)
	await _teardown([n])


func test_friendly_fire_rule() -> void:
	var n := _side("Solo2", "Solo")
	var root: Node = _roots[-1]
	var a: Actor = ACTOR.instantiate()
	var t: Actor = ACTOR.instantiate()
	a.team = 1
	t.team = 1
	root.add_child(a)
	root.add_child(t)
	t.global_position = Vector3(1.0, 0, 0)
	n.friendly_fire = false
	assert_true(not n.resolve_hit(a, t, &"light1"), "teammates can't hit each other")
	n.friendly_fire = true
	assert_true(n.resolve_hit(a, t, &"light1"), "friendly fire on")
	await _teardown([n])
