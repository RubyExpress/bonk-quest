class_name PauseMenu
extends CanvasLayer
## Esc menu. Never pauses the game in multiplayer (nothing pauses; offline included, keeps it simple).

signal leave_requested

var _panel: PanelContainer
var _sens: HSlider
var _invert: CheckButton
var _vol: HSlider


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.get_theme()
	add_child(root)
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.33
	_panel.anchor_right = 0.67
	_panel.anchor_top = 0.15
	_panel.anchor_bottom = 0.85
	_panel.visible = false
	root.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_panel.add_child(v)
	v.add_child(UiTheme.title("PAUSED-ISH", 42))
	var note := Label.new()
	note.text = "(the game keeps going — your friends can still bonk you)"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD
	note.add_theme_font_size_override("font_size", 16)
	v.add_child(note)
	var resume := Button.new()
	resume.text = "Resume"
	resume.pressed.connect(close)
	v.add_child(resume)
	var stats := Button.new()
	stats.text = "Level-up points (Tab)"
	stats.pressed.connect(func():
		close()
		for h in get_tree().get_nodes_in_group(&"hud"):
			h.toggle_stats())
	v.add_child(stats)
	v.add_child(_label("Mouse sensitivity"))
	_sens = HSlider.new()
	_sens.min_value = 0.0005
	_sens.max_value = 0.006
	_sens.step = 0.0001
	_sens.value = Game.settings.mouse_sensitivity
	_sens.value_changed.connect(func(x):
		Game.settings.mouse_sensitivity = x
		for c in get_tree().get_nodes_in_group(&"player_camera"):
			c.mouse_sensitivity = x)
	v.add_child(_sens)
	_invert = CheckButton.new()
	_invert.text = "Invert Y"
	_invert.button_pressed = Game.settings.invert_y
	_invert.toggled.connect(func(on):
		Game.settings.invert_y = on
		for c in get_tree().get_nodes_in_group(&"player_camera"):
			c.invert_y = on)
	v.add_child(_invert)
	v.add_child(_label("Volume"))
	_vol = HSlider.new()
	_vol.min_value = 0.0
	_vol.max_value = 1.0
	_vol.step = 0.05
	_vol.value = Game.settings.volume
	_vol.value_changed.connect(func(x): Game.settings.volume = x)
	v.add_child(_vol)
	var leave_btn := Button.new()
	leave_btn.text = "Leave match"
	leave_btn.pressed.connect(leave)
	v.add_child(leave_btn)


func _label(t: String) -> Label:
	var l := Label.new()
	l.text = t
	return l


func is_open() -> bool:
	return _panel.visible


func open() -> void:
	_panel.visible = true
	PlayerInput.menu_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	_panel.visible = false
	Game.save_profile()
	for h in get_tree().get_nodes_in_group(&"hud"):
		if h.stats_open():
			return # the stats panel still wants the mouse
	PlayerInput.menu_open = false
	for c in get_tree().get_nodes_in_group(&"player_camera"):
		c.capture_mouse()


func leave() -> void:
	close()
	PlayerInput.menu_open = false
	leave_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if is_open():
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
