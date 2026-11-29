class_name Hud
extends CanvasLayer
## In-match HUD: health/stamina, level/XP, lock-on marker, boss bar, banners, stat menu.

var actor: Actor
var camera: PlayerCamera

var _hp: HudBar
var _st: HudBar
var _lvl: Label
var _xp: HudBar
var _banner: Label
var _banner_time := 0.0
var _toast: Label
var _toast_time := 0.0
var _boss_box: VBoxContainer
var _boss_name: Label
var _boss_bar: HudBar
var _boss: Node
var _lock: Label
var _stats_panel: PanelContainer
var _stats_label: Label
var _points_label: Label
var _weapon_label: Label
var _life_label: Label
var _buff_box: VBoxContainer
var _buff_keys: Array = []


func _ready() -> void:
	layer = 5
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.get_theme()
	add_child(root)

	var bars := VBoxContainer.new()
	bars.position = Vector2(28, 24)
	bars.add_theme_constant_override("separation", 6)
	root.add_child(bars)
	_hp = _bar(bars, Color("ff4d6d"), Vector2(340, 26))
	_st = _bar(bars, Color("7ddc6a"), Vector2(300, 16))
	var lvl_row := HBoxContainer.new()
	bars.add_child(lvl_row)
	_lvl = Label.new()
	lvl_row.add_child(_lvl)
	_xp = _bar(lvl_row, Color("ffe14d"), Vector2(180, 14))
	_xp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_life_label = Label.new()
	_life_label.text = "  ♥ EXTRA LIFE"
	_life_label.add_theme_color_override("font_color", Color("ff5cc8"))
	_life_label.visible = false
	lvl_row.add_child(_life_label)
	_buff_box = VBoxContainer.new()
	_buff_box.add_theme_constant_override("separation", 4)
	bars.add_child(_buff_box)

	_weapon_label = Label.new()
	_weapon_label.add_theme_font_size_override("font_size", 26)
	_weapon_label.anchor_top = 1.0
	_weapon_label.anchor_bottom = 1.0
	_weapon_label.position = Vector2(24, -70)
	root.add_child(_weapon_label)

	_boss_box = VBoxContainer.new()
	_boss_box.anchor_left = 0.2
	_boss_box.anchor_right = 0.8
	_boss_box.anchor_top = 0.88
	_boss_box.anchor_bottom = 0.97
	_boss_box.visible = false
	root.add_child(_boss_box)
	_boss_name = Label.new()
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_box.add_child(_boss_name)
	_boss_bar = _bar(_boss_box, Color("ff8a1f"), Vector2(0, 24))
	_boss_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_banner = UiTheme.title("", 72)
	_banner.anchor_left = 0.0
	_banner.anchor_right = 1.0
	_banner.anchor_top = 0.3
	_banner.visible = false
	root.add_child(_banner)

	_toast = Label.new()
	_toast.anchor_left = 0.0
	_toast.anchor_right = 1.0
	_toast.anchor_top = 0.16
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 30)
	_toast.add_theme_color_override("font_color", UiTheme.ACCENT2)
	_toast.visible = false
	root.add_child(_toast)

	_lock = Label.new()
	_lock.text = "◎"
	_lock.add_theme_font_size_override("font_size", 40)
	_lock.add_theme_color_override("font_color", Color("ff5c8a"))
	_lock.visible = false
	root.add_child(_lock)

	var hint := Label.new()
	hint.text = "WASD move · Space jump · Shift sprint · RMB dodge · LMB/F attack · Q lock · Tab stats · Esc menu"
	hint.add_theme_font_size_override("font_size", 14)
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.position = Vector2(20, -26)
	hint.modulate.a = 0.7
	root.add_child(hint)

	_build_stats_panel(root)


func _bar(parent: Control, color: Color, size: Vector2) -> HudBar:
	var b := HudBar.new(color, size)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(b)
	return b


func _build_stats_panel(root: Control) -> void:
	_stats_panel = PanelContainer.new()
	_stats_panel.anchor_left = 0.32
	_stats_panel.anchor_right = 0.68
	_stats_panel.anchor_top = 0.22
	_stats_panel.anchor_bottom = 0.78
	_stats_panel.visible = false
	root.add_child(_stats_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_stats_panel.add_child(v)
	v.add_child(UiTheme.title("LEVEL UP", 40))
	_points_label = Label.new()
	_points_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_points_label)
	_stats_label = Label.new()
	v.add_child(_stats_label)
	for s in [[&"vigor", "Vigor  (+10 health)"], [&"endurance", "Endurance  (+8 stamina)"], [&"strength", "Strength  (+8% damage)"]]:
		var b := Button.new()
		b.text = s[1]
		b.pressed.connect(func(): spend_point(s[0]))
		v.add_child(b)
	var close := Button.new()
	close.text = "Close (Tab)"
	close.pressed.connect(toggle_stats)
	v.add_child(close)


func spend_point(stat: StringName) -> void:
	if Game.leveling.spend(stat) and actor != null:
		Game.leveling.apply_to(actor.stats)
		actor.push_stats()
		Game.save_profile()
		Sfx.play(&"squeak")


func stats_open() -> bool:
	return _stats_panel.visible


func toggle_stats() -> void:
	_stats_panel.visible = not _stats_panel.visible
	PlayerInput.menu_open = _stats_panel.visible
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _stats_panel.visible else Input.MOUSE_MODE_CAPTURED


func show_banner(text: String, seconds: float) -> void:
	_banner.text = text
	_banner.visible = true
	_banner_time = seconds
	_banner.pivot_offset = _banner.size * 0.5
	var tw := create_tween()
	tw.tween_property(_banner, "scale", Vector2.ONE, 0.25).from(Vector2.ONE * 1.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func toast(text: String, seconds := 2.5) -> void:
	_toast.text = text
	_toast.visible = true
	_toast_time = seconds


func set_boss(b: Node, display_name: String) -> void:
	_boss = b
	_boss_name.text = display_name
	_boss_box.visible = b != null


func on_level_up(levels: int) -> void:
	toast("LEVEL UP! +%d point%s — press Tab" % [levels, "" if levels == 1 else "s"], 3.5)
	Sfx.play(&"boing")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("stats_menu"):
		toggle_stats()
		get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	if actor != null and is_instance_valid(actor):
		var s := actor.stats
		_hp.set_values(s.health, s.max_health, dt)
		_hp.custom_minimum_size.x = 3.4 * s.max_health
		_st.set_values(s.stamina, s.max_stamina, dt)
		_st.ghost = s.stamina
		_st.custom_minimum_size.x = 3.0 * s.max_stamina
		var lv := Game.leveling
		_lvl.text = "LV %d%s  " % [lv.level, ("  (+%d)" % lv.unspent) if lv.unspent > 0 else ""]
		_xp.set_values(lv.xp, Leveling.xp_to_next(lv.level), dt)
		_points_label.text = "Points to spend: %d" % lv.unspent
		_stats_label.text = "Vigor %d   Endurance %d   Strength %d" % [lv.points[&"vigor"], lv.points[&"endurance"], lv.points[&"strength"]]
		_weapon_label.text = "⚔ " + PartCatalog.weapon_name(actor.weapon)
		_life_label.visible = actor.has_life
		_update_buffs(dt)
		var lt := actor.lock_target
		var cam := get_viewport().get_camera_3d()
		if lt != null and is_instance_valid(lt) and cam != null:
			var p: Vector3 = lt.global_position + Vector3.UP * (lt.lock_height if "lock_height" in lt else 1.0)
			if not cam.is_position_behind(p):
				_lock.visible = true
				_lock.position = cam.unproject_position(p) - Vector2(14, 28)
			else:
				_lock.visible = false
		else:
			_lock.visible = false
	if _boss != null and is_instance_valid(_boss) and "stats" in _boss:
		_boss_bar.set_values(_boss.stats.health, _boss.stats.max_health, dt)
	elif _boss_box.visible:
		_boss_box.visible = false
	if _banner_time > 0.0:
		_banner_time -= dt
		if _banner_time <= 0.0:
			_banner.visible = false
	if _toast_time > 0.0:
		_toast_time -= dt
		if _toast_time <= 0.0:
			_toast.visible = false



## One draining bar per active power-up, under the stamina bar.
func _update_buffs(dt: float) -> void:
	var keys := actor.buffs.keys()
	keys.sort()
	if keys != _buff_keys:
		_buff_keys = keys
		for ch in _buff_box.get_children():
			_buff_box.remove_child(ch)
			ch.queue_free()
		for k in keys:
			var row := HBoxContainer.new()
			var l := Label.new()
			l.text = "SPEED " if k == &"speed" else "BIG BONK "
			l.add_theme_font_size_override("font_size", 16)
			row.add_child(l)
			var bar := _bar(row, Pickup.COLORS.get(k, Color.WHITE), Vector2(160, 12))
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_buff_box.add_child(row)
	for i in keys.size():
		var bar := _buff_box.get_child(i).get_child(1) as HudBar
		bar.set_values(actor.buffs[keys[i]], PickupRules.BUFF_TIME, dt)
