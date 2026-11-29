class_name MoveInput
extends RefCounted
## One frame of movement intent, already converted to world space.

var wish_dir := Vector3.ZERO ## horizontal, length 0..1
var sprint := false
var jump_pressed := false
var dodge_pressed := false
var crouch_pressed := false
var can_sprint := true
var can_dodge := true
