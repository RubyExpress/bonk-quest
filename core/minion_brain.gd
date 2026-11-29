class_name MinionBrain
extends InputSource
## Goblin bean AI: chase the nearest living player within 18 m, poke when close, then wait.

const AGGRO := 18.0
const REACH := 1.8
const COOLDOWN_MIN := 0.8
const COOLDOWN_MAX := 1.4

var rng := RandomNumberGenerator.new()
var cooldown := 0.0
var home := Vector3.INF


func _init(seed_value: int) -> void:
	rng.seed = seed_value


func poll(actor: Actor, dt: float) -> ActorIntent:
	var it := ActorIntent.new()
	cooldown = maxf(0.0, cooldown - dt)
	if home == Vector3.INF:
		home = actor.global_position
	var target := _nearest(actor)
	if target == null:
		return it
	var to := target.global_position - actor.global_position
	to.y = 0.0
	var d := to.length()
	actor.lock_target = target
	if d > REACH:
		it.move.wish_dir = to.normalized()
		it.move.sprint = d > 7.0 and actor.stats.stamina > 40.0
	elif cooldown <= 0.0 and actor.stats.stamina > 0.0:
		it.light = true
		cooldown = rng.randf_range(COOLDOWN_MIN, COOLDOWN_MAX)
	else:
		# Shuffle sideways between pokes so they don't stack in one spot.
		var side := Vector3(-to.z, 0, to.x).normalized()
		it.move.wish_dir = side * (0.4 if rng.randf() < 0.5 else -0.4)
	return it


func _nearest(actor: Actor) -> Node3D:
	var best: Node3D = null
	var best_d := AGGRO
	for n in actor.get_tree().get_nodes_in_group(&"players"):
		if not (n is Node3D) or n == actor:
			continue
		if n.has_method("is_dead") and n.is_dead():
			continue
		var d: float = (n.global_position - actor.global_position).length()
		if d < best_d:
			best_d = d
			best = n
	return best
