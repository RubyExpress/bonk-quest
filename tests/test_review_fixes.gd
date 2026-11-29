extends TestCase
## Regression tests for the final review's findings.

const NetScript := preload("res://net/net.gd")
const ACTOR := preload("res://actors/actor.tscn")

var _roots: Array[Node] = []


class Forward extends InputSource:
	func poll(_a: Actor, _dt: float) -> ActorIntent:
		var it := ActorIntent.new()
		it.move.wish_dir = Vector3(0, 0, -1)
		return it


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
	var floor_root := Node3D.new()
	floor_root.name = "World"
	root.add_child(floor_root)
	LevelKit.box(floor_root, Vector3(80, 1, 80), Vector3(0, -0.5, 0), Color.WHITE)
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


## Critical 1: a client's own movement must reach the host.
func test_client_movement_reaches_host() -> void:
	var h := _side("HostR")
	var c := _side("ClientR")
	h.host(17790)
	c.join("127.0.0.1", 17790)
	assert_true(await until(func(): return h.profiles.size() == 2, 3.0), "connected")
	var cid: int = c.multiplayer.get_unique_id()
	var copies := []
	for side in [h, c]:
		var a: Actor = ACTOR.instantiate()
		a.name = str(cid)
		a.set_multiplayer_authority(cid)
		if side == c:
			a.source = Forward.new()
		side.get_parent().get_node("World").add_child(a)
		a.global_position = Vector3(0, 0.1, 0)
		copies.append(a)
	var host_copy: Actor = copies[0]
	var moved := func(): return host_copy.global_position.z < -3.0
	assert_true(await until(moved, 3.0), "host sees client walk: %s" % host_copy.global_position)
	await _teardown([c, h])


## Important 2: boss slam must be able to hit players this machine doesn't control.
func test_slam_hits_remote_player() -> void:
	Net.leave()
	var world := Node3D.new()
	add(world)
	LevelKit.box(world, Vector3(60, 1, 60), Vector3(0, -0.5, 0), Color.WHITE)
	var boss := Boss.new()
	world.add_child(boss)
	var p: Actor = ACTOR.instantiate()
	p.set_multiplayer_authority(99) # someone else's player
	p.add_to_group(&"players")
	p.team = 1
	world.add_child(p)
	p.net_pos = Vector3(4, 0, 0)
	p.global_position = Vector3(4, 0, 0)
	p.net_floor = true
	boss.awake = true
	boss._begin_attack(&"slam", {})
	await wait_physics(80)
	assert_true(p.stats.health < 100, "slam landed on remote player: hp %d" % p.stats.health)


## Important 3: once the host has validated a hit, every machine applies it identically.
func test_validated_hit_ignores_local_iframes() -> void:
	Net.leave()
	var a: Actor = ACTOR.instantiate()
	add(a)
	a.move_state.invuln_left = 0.2 # the owner thinks it is mid-roll
	Net._apply_hit(Net._rel(a), &"light1", Vector3(1, 0, 0), 1.0, NodePath())
	assert_eq(a.stats.health, 90, "host's verdict wins")


## Important 4: a profile arriving mid-match waits instead of blocking the match.
func test_profile_mid_match_is_held() -> void:
	var h := _side("HostM")
	var c := _side("ClientM")
	h.host(17791)
	h.match_mode = "res://modes/boss_arena.tscn"
	c.join("127.0.0.1", 17791)
	var cid: int = c.multiplayer.get_unique_id() if c.multiplayer.has_multiplayer_peer() else 0
	assert_true(await until(func(): return h.pending_profiles.size() == 1, 3.0), "held as pending")
	assert_eq(h.profiles.size(), 1, "match roster unchanged")
	h.match_mode = ""
	h.merge_pending_profiles()
	assert_eq(h.profiles.size(), 2, "joins the roster back in the lobby")
	await _teardown([c, h])


## Important 4b: the host doesn't wait forever for a peer that never loads.
func test_ready_wait_times_out() -> void:
	var h := _side("HostT")
	h.host(17792)
	h.profiles[4242] = Customization.new() # a peer that never reports ready
	var fired := [false]
	h.all_ready.connect(func(): fired[0] = true)
	h.expect_ready()
	h.report_ready()
	assert_true(not fired[0], "still waiting on the missing peer")
	h.ready_timeout = 0.5
	h.expect_ready()
	h.report_ready()
	assert_true(await until(func(): return fired[0], 2.0), "gave up waiting")
	await _teardown([h])


## Important 5: hits between other actors don't freeze my game.
func test_hitstop_only_when_local_player_involved() -> void:
	Net.leave()
	var a: Actor = ACTOR.instantiate()
	var b: Actor = ACTOR.instantiate()
	add(a)
	add(b)
	b.receive_hit(&"heavy", Vector3(1, 0, 0), 1.0, a)
	assert_eq(Engine.time_scale, 1.0, "bystanders don't hitstop")
	var me: Actor = ACTOR.instantiate()
	me.source = PlayerInput.new()
	add(me)
	b.receive_hit(&"heavy", Vector3(1, 0, 0), 1.0, me)
	assert_true(Engine.time_scale < 1.0, "my own hit does")
	await tree.create_timer(0.3, true, false, true).timeout
	assert_eq(Engine.time_scale, 1.0)


## Important 6: physics interpolation smooths 60 Hz bodies on fast screens.
func test_physics_interpolation_enabled() -> void:
	assert_true(ProjectSettings.get_setting("physics/common/physics_interpolation", false))
	var cam := PlayerCamera.new()
	add(cam)
	assert_eq(cam.physics_interpolation_mode, Node.PHYSICS_INTERPOLATION_MODE_OFF, "camera moves in _process")


## Re-graded: a freed attacker in the boss's damage log must not break targeting.
func test_boss_survives_freed_attacker() -> void:
	Net.leave()
	var world := Node3D.new()
	add(world)
	var boss := Boss.new()
	world.add_child(boss)
	var gone: Actor = ACTOR.instantiate()
	world.add_child(gone)
	boss.note_attacker(gone, 50)
	gone.free()
	var stay: Actor = ACTOR.instantiate()
	stay.add_to_group(&"players")
	world.add_child(stay)
	assert_eq(boss._pick_target(), stay)


## Re-graded: clicking the world while the pause menu is open must not trap the mouse.
func test_click_with_menu_open_keeps_mouse_free() -> void:
	var cam := PlayerCamera.new()
	add(cam)
	PlayerInput.menu_open = true
	assert_true(not cam.should_recapture(), "menu open: leave the mouse alone")
	PlayerInput.menu_open = false
	assert_true(cam.should_recapture() or DisplayServer.get_name() == "headless")
