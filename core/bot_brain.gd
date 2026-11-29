class_name BotBrain
extends InputSource
## Brawl bot: stay in the ring, grab pickups worth having, chase the nearest fighter, swing, sometimes dodge.

const REACH := 2.2
const DODGE_RANGE := 3.5
const DODGE_CHANCE := 0.35
const EDGE_MARGIN := 4.0
const HEAL_BELOW := 0.5 ## health fraction that makes heals worth a detour
const FAR_WANT := 30.0 ## heals, lives and the mallet are worth walking this far for
const NEAR_WANT := 12.0 ## power-ups and weapons only this far
const SAFE_GAP := 6.0 ## and only with no enemy this close
const WAYPOINT_REACHED := 1.5
const BAN_TIME := 10.0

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
var pickups_fn: Callable ## -> Array of {index, pos, kind, weapon, available, path}
var _goal := -1
var _goal_path: Array = []
var _goal_pos := Vector3.ZERO
var _waypoint := 0
var _goal_time := 0.0
var _goal_limit := 6.0
var _replan := 0.0
var _banned := {} ## pickup index -> seconds left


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

	var enemy_d := INF
	if target != null:
		enemy_d = Vector2(target.global_position.x - pos.x, target.global_position.z - pos.z).length()

	# 2) Pickups, unless someone is close enough to hit.
	if enemy_d > REACH + 0.5 and _shop(actor, it, dt, enemy_d):
		actor.lock_target = null
		_unstick(actor, it, dt)
		return it

	if target == null:
		return it
	var to := target.global_position - pos
	to.y = 0.0
	var d := to.length()
	actor.lock_target = target if d < 10.0 else null

	# 3) React to an incoming swing.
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

	# 4) Fight or chase.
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



## Pick a pickup worth going for, or -1. Pure, so it can be tested on its own.
static func choose_pickup(health_frac: float, has_life: bool, weapon: StringName, pos: Vector3,
		pickups: Array, ring_radius: float, banned: Dictionary, enemy_dist := INF) -> int:
	var best := -1
	var best_tier := 99
	var best_d := INF
	for p in pickups:
		if not p.available or banned.has(p.index):
			continue
		var pp: Vector3 = p.pos
		if Vector2(pp.x, pp.z).length() > ring_radius - EDGE_MARGIN:
			continue
		var d := pos.distance_to(pp)
		var tier := 99
		match p.kind:
			&"heal":
				if health_frac < HEAL_BELOW and d < FAR_WANT:
					tier = 0
			&"life":
				if not has_life and d < FAR_WANT:
					tier = 1
			&"mallet":
				if weapon != &"mega_mallet" and d < FAR_WANT:
					tier = 1
			&"speed", &"bonk":
				if d < NEAR_WANT and enemy_dist > SAFE_GAP:
					tier = 2
			&"weapon":
				if p.weapon != weapon and weapon != &"mega_mallet" and d < NEAR_WANT and enemy_dist > SAFE_GAP:
					tier = 2
		if tier < best_tier or (tier == best_tier and d < best_d):
			if tier < 99:
				best = p.index
				best_tier = tier
				best_d = d
	return best


## Steer toward the current pickup goal (choosing one if needed). Returns false when not shopping.
func _shop(actor: Actor, it: ActorIntent, dt: float, enemy_d: float) -> bool:
	if not pickups_fn.is_valid():
		return false
	for k in _banned.keys():
		_banned[k] -= dt
		if _banned[k] <= 0.0:
			_banned.erase(k)
	var list: Array = pickups_fn.call()
	_replan -= dt
	if _goal >= 0:
		var still := list.filter(func(p): return p.index == _goal and p.available)
		if still.is_empty():
			_goal = -1
	if _goal < 0 and _replan <= 0.0:
		_replan = 0.5
		var t: float = time_fn.call() if time_fn.is_valid() else 0.0
		var r := ring.radius_at(t) if ring != null else INF
		var frac := float(actor.stats.health) / float(maxi(actor.stats.max_health, 1))
		var pick := choose_pickup(frac, actor.has_life, actor.weapon, actor.global_position, list, r, _banned, enemy_d)
		if pick >= 0:
			var p: Dictionary = list.filter(func(e): return e.index == pick)[0]
			_goal = pick
			_goal_pos = p.pos
			_goal_path = p.path
			_waypoint = _closest_waypoint(actor.global_position)
			_goal_time = 0.0
			_goal_limit = 6.0 + 2.0 * _goal_path.size()
	if _goal < 0:
		return false
	_goal_time += dt
	if _goal_time > _goal_limit:
		_banned[_goal] = BAN_TIME # couldn't get there; try something else
		_goal = -1
		return false
	var aim := _goal_pos
	if _waypoint < _goal_path.size():
		aim = _goal_path[_waypoint]
		var off: Vector3 = aim - actor.global_position
		if Vector2(off.x, off.z).length() < WAYPOINT_REACHED and absf(off.y) < 1.6:
			_waypoint += 1
	var to := aim - actor.global_position
	to.y = 0.0
	if to.length() > 0.05:
		it.move.wish_dir = to.normalized()
	it.move.sprint = to.length() > 6.0 and actor.stats.stamina > 30.0
	return true


## Start a climb from the nearest waypoint at roughly the bot's own height (it may already be
## partway up). A waypoint straight overhead, like a bridge above you, doesn't count.
func _closest_waypoint(from: Vector3) -> int:
	var best := 0
	var bd := INF
	for i in _goal_path.size():
		var w: Vector3 = _goal_path[i]
		if absf(w.y - from.y) > 1.6:
			continue
		var d := Vector2(w.x - from.x, w.z - from.z).length()
		if d < bd:
			bd = d
			best = i
	return best
