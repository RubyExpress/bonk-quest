extends Control
## Title screen: your bean bobbing in the background, big friendly buttons.

var rig: BeanRig
var _t := 0.0
var _practice_box: VBoxContainer
var _notice: Label


func _ready() -> void:
	theme = UiTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	PlayerInput.menu_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if Net.is_online():
		Net.leave()

	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	holder.add_child(vp)
	var world := Node3D.new()
	vp.add_child(world)
	LevelKit.setup_environment(world, false)
	LevelKit.cylinder(world, 1.4, 0.4, Vector3(2.2, -0.2, 0), Toon.PALETTE.purple)
	rig = BeanRig.new()
	rig.position = Vector3(2.2, 0, 0)
	rig.rotation.y = -0.5
	world.add_child(rig)
	rig.apply(Game.profile)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(0.6, 1.6, 5.0)
	cam.look_at(Vector3(0.6, 1.1, 0))

	var col := VBoxContainer.new()
	col.anchor_left = 0.06
	col.anchor_right = 0.46
	col.anchor_top = 0.08
	col.anchor_bottom = 0.95
	col.add_theme_constant_override("separation", 16)
	add_child(col)
	var t := UiTheme.title("BONK\nQUEST", 96)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	col.add_child(t)
	var sub := Label.new()
	sub.text = "Hello, %s." % Game.profile.display_name
	col.add_child(sub)
	_button(col, "PlayTogether", "Play Together", func(): Game.goto("res://ui/lobby.tscn"))
	_button(col, "Practice", "Practice", func(): _practice_box.visible = not _practice_box.visible)
	_practice_box = VBoxContainer.new()
	_practice_box.visible = false
	col.add_child(_practice_box)
	_button(_practice_box, "PracticeBoss", "   vs Lord Quackington", func(): _practice("res://modes/boss_arena.tscn", false))
	_button(_practice_box, "PracticeBrawl", "   Brawl vs bots", func(): _practice("res://modes/brawl.tscn", true))
	_button(col, "Customize", "Customize", func(): Game.goto("res://ui/customizer.tscn"))
	_button(col, "Quit", "Quit", func(): get_tree().quit())
	_notice = Label.new()
	_notice.add_theme_color_override("font_color", UiTheme.ACCENT2)
	_notice.text = Game.notice
	col.add_child(_notice)
	Game.notice = ""


func _button(parent: Control, node_name: String, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _practice(scene: String, ff: bool) -> void:
	Net.start_offline()
	Net.start_match(scene, ff)


func _process(dt: float) -> void:
	_t += dt
	if rig != null:
		rig.rotation.y = -0.5 + sin(_t * 0.7) * 0.4
		rig.position.y = abs(sin(_t * 2.0)) * 0.25
		rig.animate(0.0, MoveState.Mode.GROUND, true, dt)
