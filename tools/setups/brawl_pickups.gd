extends RefCounted
## Screenshot setup: one of each pickup in a row, close up.

static func setup(root: Node) -> void:
	for i in 20:
		await root.get_tree().process_frame
	var kinds := [[&"heal", &""], [&"speed", &""], [&"bonk", &""], [&"life", &""], [&"weapon", &"spoon"], [&"mallet", &"mega_mallet"]]
	var base := Vector3(-70, 0, 40)
	for k in kinds.size():
		root._set_pickup(3000 + k, kinds[k][0], kinds[k][1], true, base + Vector3(k * 2.4 - 6.0, 0, 0))
	root.camera.set_process(false)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.global_position = base + Vector3(0, 2.6, 7.5)
	cam.look_at(base + Vector3(0, 1.0, 0))
