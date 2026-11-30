extends RefCounted
## Screenshot setup: high view down the road from the start camp toward the island (VIEW=fort / gauntlet / gardens for close-ups).

static func setup(root: Node) -> void:
	for i in 20:
		await root.get_tree().process_frame
	root.camera.set_process(false)
	var cam := Camera3D.new()
	cam.far = 800.0
	root.add_child(cam)
	cam.current = true
	match OS.get_environment("VIEW"):
		"fort":
			cam.global_position = Vector3(22, 22, 132)
			cam.look_at(Vector3(0, 0, 110))
		"gauntlet":
			cam.global_position = Vector3(14, 10, 92)
			cam.look_at(Vector3(0, 1, 62))
		"gardens":
			cam.global_position = Vector3(16, 12, 196)
			cam.look_at(Vector3(0, 0, 158))
		_:
			cam.global_position = Vector3(70, 90, 250)
			cam.look_at(Vector3(0, 0, 110))
