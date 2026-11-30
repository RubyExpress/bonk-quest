extends RefCounted
## Screenshot setup: player at a lit campfire 2, looking into the fort while the archers draw.

static func setup(root: Node) -> void:
	for i in 10:
		await root.get_tree().process_frame
	var p: Actor = root.local_actor
	p.global_position = root.course.campfires[2] + Vector3(1.5, 0.2, 1.0)
	p.net_pos = p.global_position
	for i in 4:
		await root.get_tree().physics_frame
	for e in root.step_enemies[2]:
		if e.get_meta("enemy") == &"archer":
			root._archer_draw(root.actors_root.get_path_to(e))
	root.camera.set_process(false)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.global_position = root.course.campfires[2] + Vector3(4, 3.2, 6)
	cam.look_at(Vector3(0, 1.5, 114))
