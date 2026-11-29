extends Control
## Host or join a LAN game, see who's here, and (host) pick a mode and start.

const MODES := [
	{"name": "Boss Arena (co-op)", "scene": "res://modes/boss_arena.tscn", "ff": false},
	{"name": "Brawl (everyone vs everyone)", "scene": "res://modes/brawl.tscn", "ff": true},
]

var _status: Label
var _ip: LineEdit
var _list: VBoxContainer
var _mode: OptionButton
var _start: Button
var _host_btn: Button
var _join_btn: Button
var _my_ip: Label


func _ready() -> void:
	theme = UiTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	PlayerInput.menu_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var bg := ColorRect.new()
	bg.color = Color("2a1d45")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := VBoxContainer.new()
	root.anchor_left = 0.08
	root.anchor_right = 0.92
	root.anchor_top = 0.05
	root.anchor_bottom = 0.95
	root.add_theme_constant_override("separation", 14)
	add_child(root)
	root.add_child(UiTheme.title("PLAY TOGETHER", 54))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(row)

	var left := _panel(row)
	left.add_child(_label("Host a game on this computer:"))
	_host_btn = _button(left, "Host", _on_host)
	_my_ip = _label("")
	_my_ip.autowrap_mode = TextServer.AUTOWRAP_WORD
	left.add_child(_my_ip)
	left.add_child(HSeparator.new())
	left.add_child(_label("Or join a friend (type their IP):"))
	_ip = LineEdit.new()
	_ip.placeholder_text = "192.168.1.23"
	_ip.text = Game.settings.get("last_ip", "")
	_ip.text_submitted.connect(func(_t): _on_join())
	left.add_child(_ip)
	_join_btn = _button(left, "Join", _on_join)

	var right := _panel(row)
	right.add_child(_label("Players"))
	_list = VBoxContainer.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_list)
	right.add_child(_label("Mode"))
	_mode = OptionButton.new()
	for m in MODES:
		_mode.add_item(m.name)
	right.add_child(_mode)
	_start = _button(right, "Start!", _on_start)

	_status = _label("")
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_status)
	var back := Button.new()
	back.text = "Back"
	back.pressed.connect(_on_back)
	root.add_child(back)

	Net.profiles_changed.connect(_refresh)
	Net.connected_ok.connect(func(): _set_status("Connected! Waiting for the host to start..."))
	Net.connection_failed.connect(func(r): _set_status(r + ". Check the IP and that you're on the same Wi-Fi."); _refresh())
	_refresh()


func _panel(parent: Control) -> VBoxContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	return v


func _label(t: String) -> Label:
	var l := Label.new()
	l.text = t
	return l


func _button(parent: Control, t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _set_status(t: String) -> void:
	_status.text = t


func _on_host() -> void:
	if Net.host() != OK:
		_set_status(Net.last_error)
		return
	var ips := Net.local_ip_addresses()
	_my_ip.text = "Tell your friends to join: " + (", ".join(ips) if ips.size() > 0 else "(no network found)")
	_set_status("Hosting! First time on Mac/Windows? Click Allow on the firewall popup.")
	_refresh()


func _on_join() -> void:
	var ip := _ip.text.strip_edges()
	if ip == "":
		_set_status("Type the host's IP first.")
		return
	Game.settings.last_ip = ip
	Game.save_profile()
	_set_status("Joining %s..." % ip)
	Net.join(ip)
	_refresh()


func _on_start() -> void:
	var m: Dictionary = MODES[_mode.selected]
	Net.start_match(m.scene, m.ff)


func _on_back() -> void:
	Net.leave()
	Game.goto_menu()


func _refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	var ids := Net.profiles.keys()
	ids.sort()
	for id in ids:
		var c: Customization = Net.profiles[id]
		var row := HBoxContainer.new()
		var sw := ColorRect.new()
		sw.color = c.body_color
		sw.custom_minimum_size = Vector2(28, 28)
		row.add_child(sw)
		row.add_child(_label("  " + c.display_name + ("  (host)" if id == 1 else "") + ("  ← you" if id == Net.my_id() else "")))
		_list.add_child(row)
	var online := Net.is_online()
	var hosting := online and Net.is_host()
	_start.visible = hosting
	_mode.disabled = not hosting
	_host_btn.disabled = online
	_join_btn.disabled = online
	if ids.is_empty():
		_list.add_child(_label("Nobody yet. Host or join!"))
