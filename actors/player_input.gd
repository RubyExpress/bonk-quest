class_name PlayerInput
extends InputSource
## Reads keyboard/mouse/gamepad and turns it into a camera-relative intent.

## True while a local menu (pause, level-up) wants input instead of the character.
static var menu_open := false

var camera_basis_source: Node3D ## usually the PlayerCamera; supplies the view yaw


func _init() -> void:
	InputSetup.ensure()


func poll(_actor: Actor, _dt: float) -> ActorIntent:
	var it := ActorIntent.new()
	if menu_open:
		return it
	var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var b := camera_basis_source.global_basis if camera_basis_source != null else Basis()
	var fwd := -b.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := b.x
	right.y = 0.0
	right = right.normalized()
	it.move.wish_dir = right * v.x - fwd * v.y
	it.move.sprint = Input.is_action_pressed("sprint")
	it.move.jump_pressed = Input.is_action_just_pressed("jump")
	it.move.crouch_pressed = Input.is_action_just_pressed("crouch")
	it.lock_toggle = Input.is_action_just_pressed("lock_on")
	it.look_delta = Input.get_vector("look_left", "look_right", "look_up", "look_down")
	# Mouse clicks while the cursor is free belong to the UI (and recapture the mouse).
	var mouse_free := Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	it.move.dodge_pressed = Input.is_action_just_pressed("dodge") \
		and not (mouse_free and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT))
	it.light = Input.is_action_just_pressed("attack_light") \
		and not (mouse_free and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	it.heavy = Input.is_action_just_pressed("attack_heavy")
	return it
