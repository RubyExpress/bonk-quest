extends RefCounted
## Screenshot setup: high oblique view over the whole Brawl arena (VIEW=keep for a close look at the keep).

static func setup(root: Node) -> void:
	for i in 20:
		await root.get_tree().process_frame
	root.camera.set_process(false)
	var cam := Camera3D.new()
	cam.far = 600.0
	root.add_child(cam)
	cam.current = true
	if OS.get_environment("VIEW") == "keep":
		cam.global_position = Vector3(26, 16, 26)
		cam.look_at(Vector3(0, 4, 0))
	else:
		cam.global_position = Vector3(0, 120, 110)
		cam.look_at(Vector3(0, 0, 5))
