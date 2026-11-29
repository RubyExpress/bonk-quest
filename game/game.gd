extends Node
## Autoload "Game": local profile, settings, scene flow.

const PROFILE_PATH := "user://profile.cfg"
const MAIN_MENU := "res://ui/main_menu.tscn"

var profile: Customization
var settings := {"mouse_sensitivity": 0.0025, "invert_y": false, "last_ip": "", "volume": 0.8}
## Set by menus before switching to a mode scene: {mode, online, ...}
var pending_match := {}
## One-shot message the main menu shows (e.g. "Lost connection to host").
var notice := ""
var leveling := Leveling.new()


func _ready() -> void:
	InputSetup.ensure()
	load_profile()
	_hook_net.call_deferred()


func _hook_net() -> void:
	var net := get_node_or_null("/root/Net")
	if net == null:
		return
	net.server_closed.connect(func():
		notice = net.REASON_LOST
		goto_menu())
	# Dev/testing shortcuts: --autohost=<scene> [--players=N], --autojoin=<ip>, --practice=<scene>
	var args := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
	if args.has("name"):
		profile.display_name = String(args.name).left(Customization.NAME_MAX)
	if args.has("seed"):
		var rng := RandomNumberGenerator.new()
		rng.seed = int(args.seed)
		var keep := profile.display_name
		profile = Customization.random(rng)
		profile.display_name = keep
	if args.has("timescale"):
		Engine.time_scale = float(args.timescale)
		Engine.physics_ticks_per_second = int(60 * float(args.timescale))
		Engine.max_physics_steps_per_frame = 64
	if args.has("shot_after"):
		_shot_later(float(args.shot_after), String(args.get("shot_out", "/tmp/shot.png")), args.has("quit_after_shot"))
	if args.has("quit_after"):
		get_tree().create_timer(float(args.quit_after), true, false, true).timeout.connect(get_tree().quit)
	if args.has("autohost"):
		var want := int(args.get("players", "2"))
		net.host()
		net.profiles_changed.connect(func():
			if net.profiles.size() >= want and net.match_mode == "":
				net.start_match(args.autohost, args.autohost.contains("brawl")))
		if want <= 1:
			net.start_match(args.autohost, args.autohost.contains("brawl"))
	elif args.has("autojoin"):
		net.join(args.autojoin)
	elif args.has("practice"):
		net.start_offline()
		net.start_match(args.practice, args.practice.contains("brawl"))


func load_profile() -> void:
	var cf := ConfigFile.new()
	if cf.load(PROFILE_PATH) == OK:
		var d: Variant = cf.get_value("profile", "data", {})
		profile = Customization.from_dict(d if d is Dictionary else {})
		var lv: Variant = cf.get_value("progress", "leveling", {})
		if lv is Dictionary:
			leveling.load_dict(lv)
		var s: Variant = cf.get_value("settings", "data", {})
		if s is Dictionary:
			for k in settings.keys():
				if s.has(k) and typeof(s[k]) == typeof(settings[k]):
					settings[k] = s[k]
	else:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		profile = Customization.random(rng)
		save_profile()


func _shot_later(seconds: float, path: String, quit_after: bool) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
	if quit_after:
		get_tree().quit()


func save_profile() -> void:
	var cf := ConfigFile.new()
	cf.set_value("profile", "data", profile.to_dict())
	cf.set_value("settings", "data", settings)
	cf.set_value("progress", "leveling", leveling.to_dict())
	cf.save(PROFILE_PATH)


func goto(scene_path: String) -> void:
	if not ResourceLoader.exists(scene_path):
		scene_path = "res://modes/sandbox.tscn"
	get_tree().paused = false
	PlayerInput.menu_open = false
	get_tree().change_scene_to_file.call_deferred(scene_path)


func goto_menu() -> void:
	goto(MAIN_MENU)
