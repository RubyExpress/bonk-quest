class_name Hitbox
extends Area3D
## A swing's damage volume. Enabled only during ACTIVE; hits each hurtbox once per swing.

signal hit(target: Node3D)

var owner_actor: Node3D
var _hit_this_swing := {}
var _swing := -1
var _shape: SphereShape3D


static func make(owner: Node3D, radius: float, offset: Vector3) -> Hitbox:
	var h := Hitbox.new()
	h.name = "Hitbox"
	h.owner_actor = owner
	h.collision_layer = 0
	h.collision_mask = Hurtbox.LAYER
	h.monitorable = false
	h.monitoring = false
	h.position = offset
	var cs := CollisionShape3D.new()
	h._shape = SphereShape3D.new()
	h._shape.radius = radius
	cs.shape = h._shape
	h.add_child(cs)
	return h


func set_radius(r: float) -> void:
	_shape.radius = r


## Called every physics frame by the owner.
func update(active: bool, swing_id: int) -> void:
	if swing_id != _swing:
		_swing = swing_id
		_hit_this_swing.clear()
	monitoring = active
	if not active:
		return
	for a in get_overlapping_areas():
		if a is Hurtbox and a.owner_actor != owner_actor and is_instance_valid(a.owner_actor):
			var id: int = a.owner_actor.get_instance_id()
			if not _hit_this_swing.has(id):
				_hit_this_swing[id] = true
				hit.emit(a.owner_actor)
