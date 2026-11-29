class_name InputSource
extends RefCounted
## Something that drives an Actor: a human's devices, or an AI brain.


func poll(_actor: Actor, _dt: float) -> ActorIntent:
	return ActorIntent.new()
