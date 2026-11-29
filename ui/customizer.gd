extends Control
## Bean customizer: live 3D preview on the left, controls on the right.

var back_scene := Game.MAIN_MENU
var work: Customization
var rig: BeanRig
var turntable: Node3D

var _name: LineEdit
var _sliders := {}
var _options := {}
var _building := false


func _ready() -> void:
	theme = UiTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	work = Customization.from_dict(Game.profile.to_dict())
	PlayerInput.menu_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_preview()
	_build_panel()
	_refresh_controls()
	_rebuild()


func _build_preview() -> void:
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.anchor_right = 0.56
	holder.anchor_bottom = 1.0
	add_child(holder)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	holder.add_child(vp)
	var world := Node3D.new()
	vp.add_child(world)
	LevelKit.setup_environment(world, false)
	var ped := LevelKit.cylinder(world, 1.3, 0.4, Vector3(0, -0.2, 0), Toon.PALETTE.purple)
	ped.name = "Pedestal"
	turntable = Node3D.new()
	world.add_child(turntable)
	rig = BeanRig.new()
	turntable.add_child(rig)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(0, 1.5, 4.4)
	cam.look_at(Vector3(0, 1.05, 0))
	cam.fov = 45.0


func _build_panel() -> void:
	var panel := PanelContainer.new()
	panel.anchor_left = 0.58
	panel.anchor_right = 0.98
	panel.anchor_top = 0.04
	panel.anchor_bottom = 0.96
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)
	box.add_child(UiTheme.title("MAKE YOUR BEAN", 40))

	_name = LineEdit.new()
	_name.max_length = Customization.NAME_MAX
	_name.placeholder_text = "Name"
	_name.text_changed.connect(func(t): work.display_name = t if t.strip_edges() != "" else "Bean"; _rebuild())
	box.add_child(_label("Name"))
	box.add_child(_name)

	box.add_child(_label("Color"))
	var grid := GridContainer.new()
	grid.columns = 5
	for c in Customization.COLORS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(52, 40)
		var sb := UiTheme._box(c, 10, UiTheme.INK)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", UiTheme._box(c.lightened(0.2), 10, UiTheme.ACCENT2))
		b.add_theme_stylebox_override("pressed", sb)
		b.pressed.connect(func(): work.body_color = c; _rebuild())
		grid.add_child(b)
	box.add_child(grid)

	_slider(box, "head_scale", "Head size", Customization.HEAD_RANGE)
	_slider(box, "height", "Height", Customization.HEIGHT_RANGE)
	_slider(box, "belly", "Belly", Customization.BELLY_RANGE)
	_option(box, &"hat", "Hat")
	_option(box, &"face", "Face")
	_option(box, &"weapon", "Weapon")

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var rnd := Button.new()
	rnd.text = "Randomize"
	rnd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rnd.pressed.connect(_randomize)
	row.add_child(rnd)
	var save := Button.new()
	save.text = "Save & Back"
	save.name = "Save"
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(_save_and_back)
	row.add_child(save)
	box.add_child(row)


func _label(t: String) -> Label:
	var l := Label.new()
	l.text = t
	return l


func _slider(box: VBoxContainer, field: String, text: String, r: Vector2) -> void:
	box.add_child(_label(text))
	var s := HSlider.new()
	s.min_value = r.x
	s.max_value = r.y
	s.step = 0.01
	s.custom_minimum_size.y = 28
	s.value_changed.connect(func(v):
		if not _building:
			work.set(field, v)
			_rebuild())
	box.add_child(s)
	_sliders[field] = s


func _option(box: VBoxContainer, kind: StringName, text: String) -> void:
	box.add_child(_label(text))
	var o := OptionButton.new()
	for id in PartCatalog.ids(kind):
		o.add_item(PartCatalog.display_name(kind, id))
		o.set_item_metadata(o.item_count - 1, id)
	o.item_selected.connect(func(idx):
		if not _building:
			work.set(String(kind), o.get_item_metadata(idx))
			_rebuild())
	box.add_child(o)
	_options[kind] = o


func _refresh_controls() -> void:
	_building = true
	_name.text = work.display_name
	for f in _sliders:
		_sliders[f].value = work.get(f)
	for kind in _options:
		var o: OptionButton = _options[kind]
		for i in o.item_count:
			if o.get_item_metadata(i) == work.get(String(kind)):
				o.select(i)
	_building = false


func _rebuild() -> void:
	rig.apply(work)


func _randomize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var keep := work.display_name
	work = Customization.random(rng)
	work.display_name = keep
	_refresh_controls()
	_rebuild()


## Used by the screenshot tool to show specific looks.
func show_look(c: Customization) -> void:
	work = c
	_refresh_controls()
	_rebuild()


func _save_and_back() -> void:
	Game.profile = Customization.from_dict(work.to_dict())
	Game.save_profile()
	Game.goto(back_scene)


func _process(dt: float) -> void:
	if turntable != null:
		turntable.rotation.y += dt * 0.6
	if rig != null:
		rig.animate(0.0, MoveState.Mode.GROUND, true, dt)
