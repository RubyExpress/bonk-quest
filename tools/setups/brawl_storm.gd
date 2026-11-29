extends RefCounted
## Screenshot setup: Brawl with the storm partly closed, player inside it facing the wall.
## STORM_OUTSIDE=1 puts the player just outside instead (shows the edge tint).

static func setup(root: Node) -> void:
	for i in 30:
		await root.get_tree().process_frame
	root.match_time = 70.0 # ring at 62 m, holding
	var a: Actor = root.local_actor
	if a == null:
		return
	var r: float = root.ring.radius_at(root.match_time)
	var x := r + 4.0 if OS.get_environment("STORM_OUTSIDE") == "1" else r - 12.0
	a.global_position = Vector3(x, 0.3, -8.0)
	a.net_pos = a.global_position
	a.stats.heal_full()
	root.camera.yaw = -PI / 2.0 if OS.get_environment("STORM_OUTSIDE") != "1" else PI / 2.0
	root.camera.pitch = -0.3
	root.camera.global_position = a.global_position + Vector3.UP * 1.5
