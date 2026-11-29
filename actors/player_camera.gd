class_name PlayerCamera
extends Node3D
## Third-person orbit camera with spring arm, soft follow and lock-on framing.

const HEIGHT := 1.5
const ARM_LENGTH := 4.5
const FOLLOW := 12.0
const STICK_SPEED := 3.2 ## rad/s at full stick
const FADE_ALPHA := 0.25 ## how see-through your bean gets when it hides someone
const FADE_SPEED := 6.0
const FADE_RANGE := 18.0 ## only fighters this close count
const CLOSE_FADE := 1.6 ## camera squeezed this close to the bean (wall behind you) also fades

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
	_update_self_fade(dt)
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


## Fade your own bean while it stands between the camera and another fighter,
## or while the camera is pressed up against it.
func _update_self_fade(dt: float) -> void:
	if target.rig == null:
		return
	var want := FADE_ALPHA if _self_blocks_view() else 1.0
	var f := move_toward(target.rig.fade, want, FADE_SPEED * dt)
	if not is_equal_approx(f, target.rig.fade):
		target.rig.set_fade(f)


func _self_blocks_view() -> bool:
	if cam == null or not cam.is_inside_tree():
		return false
	var eye := cam.global_position
	var feet := target.global_position
	var top := target.rig.top_height()
	var radius := target.rig.view_radius()
	var center := feet + Vector3.UP * top * 0.5
	if eye.distance_to(center) < CLOSE_FADE + radius:
		return true
	var fwd := -cam.global_basis.z
	for n in get_tree().get_nodes_in_group(&"lockable"):
		if n == target or not (n is Node3D) or not n.is_inside_tree():
			continue
		if n.has_method("is_dead") and n.is_dead():
			continue
		var p: Vector3 = n.global_position + Vector3.UP * 1.0
		if p.distance_to(feet) > FADE_RANGE or (p - eye).normalized().dot(fwd) < 0.5:
			continue
		if blocks_view(eye, p, feet, top, radius):
			return true
	return false


## True when the line from the eye to a point passes through a standing bean
## (a vertical capsule from feet to feet + top, of the given radius) before reaching the point.
static func blocks_view(eye: Vector3, point: Vector3, feet: Vector3, top: float, radius: float) -> bool:
	var seg := point - eye
	var length := seg.length()
	if length < 0.001:
		return false
	var dir := seg / length
	# Closest approach between the sight line and the bean's vertical axis.
	var a := feet
	var b := feet + Vector3.UP * top
	var axis := b - a
	var w := eye - a
	var aa := dir.dot(dir)
	var bb := dir.dot(axis)
	var cc := axis.dot(axis)
	var dd := dir.dot(w)
	var ee := axis.dot(w)
	var denom := aa * cc - bb * bb
	var s := 0.0
	var t := 0.0
	if denom > 0.0001:
		s = clampf((bb * ee - cc * dd) / denom, 0.0, length)
		t = clampf((aa * ee - bb * dd) / denom, 0.0, 1.0)
	else:
		t = clampf(ee / cc, 0.0, 1.0)
	# Re-project after clamping so both points are consistent.
	var on_axis := a + axis * t
	s = clampf((on_axis - eye).dot(dir), 0.0, length)
	var on_line := eye + dir * s
	t = clampf((on_line - a).dot(axis) / cc, 0.0, 1.0)
	on_axis = a + axis * t
	# The bean must sit between the eye and the point, not behind the point.
	if s >= length - radius:
		return false
	return on_line.distance_to(on_axis) < radius
