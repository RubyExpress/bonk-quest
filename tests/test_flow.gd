extends TestCase


func _scenes(dir: String, out: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".tscn"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with("."):
			_scenes(dir.path_join(d), out)


func test_all_scenes_load() -> void:
	var scenes: Array[String] = []
	_scenes("res://", scenes)
	assert_true(scenes.size() >= 6, "found %d scenes" % scenes.size())
	for s in scenes:
		var ps: PackedScene = load(s)
		assert_true(ps != null, "load " + s)
		var n := ps.instantiate()
		assert_true(n != null, "instantiate " + s)
		add(n)
		await wait_frames(3)
		n.queue_free()
		Net.leave()
		await wait_frames(1)


func test_practice_boss_arena_starts() -> void:
	Net.leave()
	var a: Node = load("res://modes/boss_arena.tscn").instantiate()
	add(a)
	assert_true(await until(func(): return a.started, 2.0))
	assert_eq(a.players().size(), 1, "one player offline")
	assert_true(a.boss != null, "boss spawned")
	Net.leave()


func test_pause_menu_leave_returns_to_menu() -> void:
	Net.leave()
	var a: Node = load("res://modes/boss_arena.tscn").instantiate()
	add(a)
	assert_true(await until(func(): return a.started and a.hud != null, 2.0))
	var menu := PauseMenu.new()
	add(menu)
	var went := [""]
	menu.leave_requested.connect(func(): went[0] = "menu")
	menu.open()
	assert_true(PlayerInput.menu_open, "input goes to the menu")
	menu.leave()
	assert_eq(went[0], "menu")
	assert_true(not PlayerInput.menu_open)
	Net.leave()


func test_main_menu_has_buttons() -> void:
	var m: Control = load("res://ui/main_menu.tscn").instantiate()
	add(m)
	await wait_frames(2)
	for b in ["PlayTogether", "Practice", "Customize", "Quit"]:
		assert_true(m.find_child(b, true, false) is Button, "button " + b)
