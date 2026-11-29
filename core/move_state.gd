class_name MoveState
extends RefCounted
## Mutable movement state for one actor. Stepped by MovementModel.

enum Mode { GROUND, AIR, DODGE, SLIDE, DASH }

var velocity := Vector3.ZERO
var on_floor := false
var mode: int = Mode.GROUND
var mode_time := 0.0
var jumps_used := 0
var dash_available := true
var time_since_floor := 0.0
var jump_buffer := 0.0
var facing := Vector3.FORWARD

var dodge_dir := Vector3.ZERO
var invuln_left := 0.0
var dodge_cooldown_left := 0.0


func is_invulnerable() -> bool:
	return invuln_left > 0.0
