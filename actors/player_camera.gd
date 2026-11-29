class_name PlayerCamera
extends Node3D
## Third-person orbit camera with spring arm, soft follow and lock-on framing.

const HEIGHT := 1.5
const ARM_LENGTH := 4.5
const FOLLOW := 12.0
const STICK_SPEED := 3.2 ## rad/s at full stick

var target: Actor
var mouse_sensitivity := 0.0025
var invert_y := false
var yaw := 0.0
var pitch := -0.25
var shake_strength := 0.0
var shake_time := 0.0

var arm: SpringArm3D
var cam: Camera3D


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # moved in _process


func _ready() -> void:
	add_to_group(&"player_camera")
	top_level = true
	arm = SpringArm3D.new()
	arm.spring_length = ARM_LENGTH
	arm.margin = 0.2
	var probe := SphereShape3D.new()
	probe.radius = 0.25
	arm.shape = probe
	add_child(arm)
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.current = true
	arm.add_child(cam)
	if target != null:
		arm.add_excluded_object(target.get_rid())
		global_position = target.global_position + Vector3.UP * HEIGHT
		yaw = target.visual.rotation.y
	capture_mouse()


func capture_mouse() -> void:
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func release_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		release_mouse()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * mouse_sensitivity
		pitch -= event.relative.y * mouse_sensitivity * (-1.0 if invert_y else 1.0)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if should_recapture():
			capture_mouse()


## Clicking the world grabs the mouse again, unless a menu wants it.
func should_recapture() -> bool:
	if PlayerInput.menu_open or DisplayServer.get_name() == "headless":
		return false
	return not (is_inside_tree() and (get_tree().paused or _ui_has_focus()))


func _ui_has_focus() -> bool:
	return get_viewport().gui_get_hovered_control() != null


func shake(strength: float, duration: float) -> void:
	shake_strength = maxf(shake_strength, strength)
	shake_time = maxf(shake_time, duration)


func _process(dt: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	yaw -= look.x * STICK_SPEED * dt
	pitch -= look.y * STICK_SPEED * 0.7 * dt * (-1.0 if invert_y else 1.0)
	var lock := target.lock_target
	if lock != null and is_instance_valid(lock):
		var to := lock.global_position - target.global_position
		var want_yaw := atan2(-to.x, -to.z)
		yaw = lerp_angle(yaw, want_yaw, clampf(8.0 * dt, 0.0, 1.0))
		pitch = lerpf(pitch, -0.3, clampf(4.0 * dt, 0.0, 1.0))
	pitch = clampf(pitch, -1.2, 0.6)
	var goal := target.get_global_transform_interpolated().origin + Vector3.UP * HEIGHT
	global_position = global_position.lerp(goal, clampf(FOLLOW * dt, 0.0, 1.0))
	rotation = Vector3(pitch, yaw, 0.0)
	if shake_time > 0.0:
		shake_time -= dt
		var s := shake_strength * clampf(shake_time * 4.0, 0.0, 1.0)
		# Offsets, not position: the SpringArm owns the camera's position.
		cam.h_offset = randf_range(-s, s)
		cam.v_offset = randf_range(-s, s)
		if shake_time <= 0.0:
			shake_strength = 0.0
			cam.h_offset = 0.0
			cam.v_offset = 0.0
