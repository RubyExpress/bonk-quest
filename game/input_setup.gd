class_name InputSetup
extends RefCounted
## Registers the input map in code (keyboard/mouse + gamepad). Safe to call repeatedly.

const DEADZONE := 0.25


static func ensure() -> void:
	if InputMap.has_action("move_forward"):
		return
	_action("move_forward", [_key(KEY_W), _key(KEY_UP), _axis(JOY_AXIS_LEFT_Y, -1.0)])
	_action("move_back", [_key(KEY_S), _key(KEY_DOWN), _axis(JOY_AXIS_LEFT_Y, 1.0)])
	_action("move_left", [_key(KEY_A), _key(KEY_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0)])
	_action("move_right", [_key(KEY_D), _key(KEY_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0)])
	_action("look_left", [_axis(JOY_AXIS_RIGHT_X, -1.0)])
	_action("look_right", [_axis(JOY_AXIS_RIGHT_X, 1.0)])
	_action("look_up", [_axis(JOY_AXIS_RIGHT_Y, -1.0)])
	_action("look_down", [_axis(JOY_AXIS_RIGHT_Y, 1.0)])
	_action("sprint", [_key(KEY_SHIFT), _btn(JOY_BUTTON_LEFT_STICK), _btn(JOY_BUTTON_LEFT_SHOULDER)])
	_action("jump", [_key(KEY_SPACE), _btn(JOY_BUTTON_A)])
	_action("dodge", [_mouse(MOUSE_BUTTON_RIGHT), _key(KEY_ALT), _btn(JOY_BUTTON_B)])
	_action("crouch", [_key(KEY_CTRL), _key(KEY_C), _btn(JOY_BUTTON_RIGHT_STICK)])
	_action("attack_light", [_mouse(MOUSE_BUTTON_LEFT), _btn(JOY_BUTTON_RIGHT_SHOULDER)])
	_action("attack_heavy", [_key(KEY_F), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)])
	_action("lock_on", [_mouse(MOUSE_BUTTON_MIDDLE), _key(KEY_Q), _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)])
	_action("pause", [_key(KEY_ESCAPE), _btn(JOY_BUTTON_START)])
	_action("stats_menu", [_key(KEY_TAB), _btn(JOY_BUTTON_BACK)])


static func _action(name: String, events: Array) -> void:
	InputMap.add_action(name, DEADZONE)
	for e in events:
		InputMap.action_add_event(name, e)


static func _key(k: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = k
	return e


static func _btn(b: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	return e


static func _axis(a: JoyAxis, v: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = a
	e.axis_value = v
	return e


static func _mouse(b: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = b
	return e
