class_name Hurtbox
extends Area3D
## The part of an actor (or boss) that can be hit. owner_actor must expose receive_hit().

const LAYER := 4 # physics layer 3

var owner_actor: Node3D


static func make(owner: Node3D, radius: float, height: float, center_y: float) -> Hurtbox:
	var h := Hurtbox.new()
	h.name = "Hurtbox"
	h.owner_actor = owner
	h.collision_layer = LAYER
	h.collision_mask = 0
	h.monitoring = false
	h.monitorable = true
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = height
	cs.shape = cap
	cs.position.y = center_y
	h.add_child(cs)
	return h
