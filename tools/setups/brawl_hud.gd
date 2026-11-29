extends RefCounted
## Screenshot setup: HUD with a weapon, an extra life and both power-ups; a bot with a life nearby.

static func setup(root: Node) -> void:
	for i in 20:
		await root.get_tree().process_frame
	var me: Actor = root.local_actor
	me.apply_pickup(&"weapon", &"pool_noodle")
	me.apply_pickup(&"life", &"")
	me.apply_pickup(&"speed", &"")
	me.apply_pickup(&"bonk", &"")
	var bot: Actor = root.get_tree().get_nodes_in_group(&"bots")[0]
	bot.source = null
	bot.set_physics_process(false)
	bot.global_position = me.global_position + me.visual.global_basis.z * -5.0 + Vector3(1.5, 0, 0)
	bot.apply_pickup(&"life", &"")
