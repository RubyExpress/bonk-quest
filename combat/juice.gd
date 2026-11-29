extends Node
## Autoload "Juice": hit-stop and screen shake.

var _stopped := false


func hitstop(seconds: float) -> void:
	if _stopped or seconds <= 0.0:
		return
	_stopped = true
	Engine.time_scale = 0.05
	await get_tree().create_timer(seconds, true, false, true).timeout
	Engine.time_scale = 1.0
	_stopped = false


func shake(strength: float, duration: float) -> void:
	for c in get_tree().get_nodes_in_group(&"player_camera"):
		c.shake(strength, duration)


## Shake only if the event is near the local camera.
func shake_at(pos: Vector3, strength: float, duration: float, radius := 14.0) -> void:
	for c in get_tree().get_nodes_in_group(&"player_camera"):
		var d: float = c.global_position.distance_to(pos)
		if d < radius:
			c.shake(strength * (1.0 - d / radius), duration)
