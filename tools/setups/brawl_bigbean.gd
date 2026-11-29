extends RefCounted
## Screenshot setup: max-size bean with a bot standing right behind it in the camera's view.

static func setup(root: Node) -> void:
	for i in 30:
		await root.get_tree().process_frame
	var a: Actor = root.local_actor
	var big := Customization.new()
	big.head_scale = 2.0
	big.height = 1.6
	big.belly = 1.6
	big.hat = &"chef"
	a.set_look(big)
	a.global_position = Vector3(0, 0.3, 30)
	a.net_pos = a.global_position
	var bot: Actor = root.get_tree().get_nodes_in_group(&"bots")[0]
	bot.source = null
	bot.set_physics_process(false)
	bot.global_position = Vector3(0, 0.3, 26)
	bot.net_pos = bot.global_position
	root.camera.yaw = 0.0
	root.camera.pitch = -0.12
	root.camera.global_position = a.global_position + Vector3.UP * 1.5
	if OS.get_environment("NO_FADE") == "1":
		root.camera.set_process(false)
		root.camera.global_position = a.global_position + Vector3.UP * 1.5
		root.camera.rotation = Vector3(-0.12, 0, 0)
