extends TestCase
## Storm visibility, self-fade when your bean blocks the view, and random Brawl spawns.


func test_edge_post_draws_before_other_transparents() -> void:
	# The outline pass repaints the whole screen from the opaque-only screen texture.
	# If it draws after transparent things (storm wall, faded bean) it erases them.
	var root := add(Node3D.new()) as Node3D
	LevelKit.setup_environment(root)
	var quad := root.get_node("EdgePost") as MeshInstance3D
	var mat := (quad.mesh as QuadMesh).material as ShaderMaterial
	assert_eq(mat.render_priority, Material.RENDER_PRIORITY_MIN)


func test_segment_through_bean_counts_as_blocking() -> void:
	var cam := Vector3(0, 2.0, 4.5)
	var feet := Vector3.ZERO
	assert_true(PlayerCamera.blocks_view(cam, Vector3(0, 1.0, -4.0), feet, 2.0, 0.5), "enemy straight ahead, behind the bean")
	assert_true(not PlayerCamera.blocks_view(cam, Vector3(4, 1.0, -4.0), feet, 2.0, 0.5), "enemy off to the side")
	assert_true(not PlayerCamera.blocks_view(cam, Vector3(0, 1.0, 2.0), feet, 2.0, 0.5), "enemy between camera and bean")
	assert_true(not PlayerCamera.blocks_view(cam, Vector3(0, 8.0, -4.0), feet, 2.0, 0.5), "enemy way up on a tower, line passes over")


func _bean(c: Customization, pos: Vector3) -> Actor:
	var a: Actor = load("res://actors/actor.tscn").instantiate()
	a.look = c
	a.position = pos
	add(a)
	return a


func test_big_bean_fades_when_hiding_an_enemy() -> void:
	var big := Customization.new()
	big.head_scale = 2.0
	big.height = 1.6
	big.belly = 1.6
	var me := _bean(big, Vector3.ZERO)
	var enemy := _bean(Customization.new(), Vector3(0, 0, -4))
	var cam := PlayerCamera.new()
	cam.target = me
	add(cam)
	await wait_frames(2)
	cam.yaw = 0.0 # camera behind (+Z), looking toward -Z through me at the enemy
	cam.pitch = -0.1
	await wait_frames(45)
	assert_true(me.rig.fade < 0.5, "should fade, got %f" % me.rig.fade)
	assert_true(enemy.rig.fade > 0.99, "only your own bean fades")
	enemy.global_position = Vector3(12, 0, -4) # step out from behind me
	await wait_frames(60)
	assert_true(me.rig.fade > 0.95, "solid again, got %f" % me.rig.fade)


func test_rig_fade_swaps_to_transparent_and_back() -> void:
	var rig := BeanRig.new()
	add(rig)
	rig.apply(Customization.new())
	rig.set_fade(0.3)
	var m: ShaderMaterial = rig.mats[0]
	assert_eq(m.shader, BeanRig.FADE_SHADER)
	assert_near(float(m.get_shader_parameter("alpha")), 0.3, 0.001)
	rig.set_fade(1.0)
	assert_eq(m.shader, Toon.TOON_SHADER)
	assert_true(m.next_pass != null, "outline restored when solid")


func test_brawl_spawns_are_distinct_and_shuffle() -> void:
	var pick := func(seed_value: int) -> Array:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		return BrawlRules.spawn_order(8, rng)
	var a: Array = pick.call(1)
	assert_eq(a.size(), 8)
	var seen := {}
	for i in a:
		seen[i] = true
	assert_eq(seen.size(), 8, "every slot used once")
	var differs := false
	for s in range(2, 12):
		if (pick.call(s) as Array)[0] != a[0]:
			differs = true
	assert_true(differs, "the first player does not always get the same slot")


func test_practice_brawl_runs_with_storm_and_clear_spawns() -> void:
	Net.leave()
	var b: Node = load("res://modes/brawl.tscn").instantiate()
	add(b)
	assert_true(await until(func(): return b.started and b.hud != null, 3.0))
	b.match_time = 48.0
	b.local_actor.global_position = Vector3(b.ring.radius_at(48.0) + 8.0, 0.3, 0) # just outside the ring
	await wait_frames(30)
	assert_true(b._tint > 0.3, "edge tint shows outside the storm, got %f" % b._tint)
	var spots: Array = b.fighters().map(func(f): return f.global_position)
	assert_eq(spots.size(), b.FIGHTERS)
	Net.leave()
