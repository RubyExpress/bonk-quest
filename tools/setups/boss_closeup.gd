extends RefCounted
## Screenshot setup: move the player near the boss and force an attack (ATTACK env var).
static func setup(root: Node) -> void:
	await root.get_tree().create_timer(0.6).timeout
	var p: Actor = root.players()[0]
	p.global_position = Vector3(3, 0.3, 11)
	var b: Boss = root.boss
	b.wake()
	await root.get_tree().create_timer(0.3).timeout
	var atk := OS.get_environment("ATTACK")
	if atk != "":
		b.brain.next_time = 1e9
		var data := {"dir": Vector3(0, 0, 1)}
		if atk == "squeak_rain":
			data = {"spots": b._rain_targets()}
		b._begin_attack(StringName(atk), data)
