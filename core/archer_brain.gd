class_name ArcherBrain
extends InputSource
## Archer goblin: keep 10-14 m from the nearest player, plant your feet, draw for 0.8 s
## (everyone sees the wind-up), loose a slow arrow, wait, repeat. Never steps off a ledge.

const AGGRO := 22.0
const PREFERRED := Vector2(10.0, 14.0)
const SHOOT_RANGE := 18.0
const DRAW_TIME := 0.8
const COOLDOWN := 2.2

var rng := RandomNumberGenerator.new()
var cooldown := 0.0
var drawing := 0.0
var shoot_fn: Callable ## (from: Vector3, dir: Vector3)
var draw_fn: Callable ## (archer: Actor), shows the wind-up on every peer
var _aim: Node3D


func _init(seed_value: int) -> void:
	rng.seed = seed_value
	cooldown = rng.randf_range(0.3, 1.0)


func poll(actor: Actor, dt: float) -> ActorIntent:
	var it := ActorIntent.new()
	cooldown = maxf(0.0, cooldown - dt)
	if drawing > 0.0:
		drawing -= dt
		if drawing <= 0.0 and is_instance_valid(_aim) and not _aim.is_dead():
			var from := actor.global_position + Vector3.UP * 1.2
			var to := _aim.global_position + Vector3.UP * 1.0
			if shoot_fn.is_valid():
				shoot_fn.call(from, (to - from).normalized())
			cooldown = COOLDOWN
		return it # feet planted while drawing
	var target := _nearest(actor)
	if target == null:
		actor.lock_target = null
		return it
	var to := target.global_position - actor.global_position
	to.y = 0.0
	var d := to.length()
	actor.lock_target = target
	if cooldown <= 0.0 and d < SHOOT_RANGE:
		drawing = DRAW_TIME
		_aim = target
		if draw_fn.is_valid():
			draw_fn.call(actor)
		return it
	var wish := Vector3.ZERO
	if d < PREFERRED.x:
		wish = -to.normalized()
	elif d > PREFERRED.y:
		wish = to.normalized()
	if wish != Vector3.ZERO and not _floor_ahead(actor, wish):
		wish = Vector3.ZERO
	it.move.wish_dir = wish
	return it


func _nearest(actor: Actor) -> Node3D:
	var best: Node3D = null
	var bd := AGGRO
	for p in actor.get_tree().get_nodes_in_group(&"players"):
		if p.is_dead():
			continue
		var d: float = p.global_position.distance_to(actor.global_position)
		if d < bd:
			bd = d
			best = p
	return best


## Is there floor a step ahead (so backing away never walks off a walkway or into the water)?
func _floor_ahead(actor: Actor, wish: Vector3) -> bool:
	var from := actor.global_position + wish * 0.9 + Vector3.UP * 0.5
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 1.6)
	q.exclude = [actor.get_rid()]
	q.collision_mask = 1
	return not actor.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
