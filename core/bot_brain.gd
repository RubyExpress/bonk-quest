class_name BotBrain
extends InputSource
## Brawl bot: stay in the ring, chase the nearest fighter, swing, sometimes dodge.

const REACH := 2.2
const DODGE_RANGE := 3.5
const DODGE_CHANCE := 0.35
const EDGE_MARGIN := 4.0

var rng := RandomNumberGenerator.new()
var ring: RingSchedule
var ring_center := Vector3.ZERO
var time_fn: Callable ## -> float, match time
var target: Node3D
var _retarget := 0.0
var _cooldown := 0.0
var _stuck := 0.0
var _last_pos := Vector3.INF
var _reacted := false
var _strafe := 1.0


func _init(seed_value: int) -> void:
	rng.seed = seed_value
	_strafe = 1.0 if rng.randf() < 0.5 else -1.0


func poll(actor: Actor, dt: float) -> ActorIntent:
	var it := ActorIntent.new()
	_cooldown = maxf(0.0, _cooldown - dt)
	_retarget -= dt
	if _retarget <= 0.0 or target == null or not is_instance_valid(target) or target.is_dead():
		target = _nearest(actor)
		_retarget = 1.0
	var pos := actor.global_position

	# 1) Ring first.
	if ring != null:
		var t: float = time_fn.call() if time_fn.is_valid() else 0.0
		var to_c := ring_center - pos
		to_c.y = 0.0
		if ring.radius_at(t) - to_c.length() < EDGE_MARGIN and to_c.length() > 1.0:
			it.move.wish_dir = to_c.normalized()
			it.move.sprint = actor.stats.stamina > 20.0
			_unstick(actor, it, dt)
			return it

	if target == null:
		return it
	var to := target.global_position - pos
	to.y = 0.0
	var d := to.length()
	actor.lock_target = target if d < 10.0 else null

	# 2) React to an incoming swing.
	var winding: bool = "net_phase" in target and target.net_phase == AttackRunner.Phase.WINDUP
	if winding and d < DODGE_RANGE:
		if not _reacted:
			_reacted = true
			if rng.randf() < DODGE_CHANCE and actor.stats.stamina > 0.0:
				var side := Vector3(-to.z, 0, to.x).normalized() * _strafe
				it.move.wish_dir = (side - to.normalized() * 0.5).normalized()
				it.move.dodge_pressed = true
				return it
	elif not winding:
		_reacted = false

	# 3) Fight or chase.
	if d <= REACH:
		if _cooldown <= 0.0 and actor.stats.stamina > 25.0:
			if rng.randf() < 0.2:
				it.heavy = true
			else:
				it.light = true
			_cooldown = rng.randf_range(0.3, 0.7)
		elif actor.stats.stamina <= 25.0:
			it.move.wish_dir = -to.normalized() * 0.8 # back off to recover
		else:
			it.move.wish_dir = Vector3(-to.z, 0, to.x).normalized() * 0.5 * _strafe
	else:
		it.move.wish_dir = to.normalized()
		it.move.sprint = d > 8.0 and actor.stats.stamina > 30.0
	_unstick(actor, it, dt)
	return it


func _unstick(actor: Actor, it: ActorIntent, dt: float) -> void:
	var pos := actor.global_position
	if _last_pos != Vector3.INF and it.move.wish_dir.length() > 0.5:
		var speed := Vector2(pos.x - _last_pos.x, pos.z - _last_pos.z).length() / maxf(dt, 0.0001)
		_stuck = _stuck + dt if speed < 1.0 else 0.0
		if _stuck > 0.4:
			it.move.jump_pressed = true
			_stuck = 0.0
			_strafe = -_strafe
	_last_pos = pos


func _nearest(actor: Actor) -> Node3D:
	var best: Node3D = null
	var bd := INF
	for n in actor.get_tree().get_nodes_in_group(&"fighters"):
		if n == actor or not (n is Node3D) or (n.has_method("is_dead") and n.is_dead()):
			continue
		var d: float = n.global_position.distance_to(actor.global_position)
		if d < bd:
			bd = d
			best = n
	return best
