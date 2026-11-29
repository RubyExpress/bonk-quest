class_name ActorIntent
extends RefCounted
## Everything an actor wants to do this physics frame.

var move := MoveInput.new()
var light := false
var heavy := false
var lock_toggle := false
var look_delta := Vector2.ZERO
