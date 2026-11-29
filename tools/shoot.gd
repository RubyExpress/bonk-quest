extends SceneTree
## Screenshot harness:
##   godot --path . -s res://tools/shoot.gd -- --scene=res://x.tscn --frames=90 --out=/tmp/x.png
##   [--setup=res://tools/setups/foo.gd]  (script with static func setup(root: Node) -> void)
##   [--shots=30,60,90]  saves out_30.png, out_60.png ... instead of one shot


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
	var scene_path: String = args.get("scene", "res://modes/sandbox.tscn")
	var frames := int(args.get("frames", "90"))
	var out: String = args.get("out", "/tmp/shot.png")
	var shots: Array[int] = []
	if args.has("shots"):
		for s in String(args.shots).split(","):
			shots.append(int(s))
	else:
		shots.append(frames)
	var scene: Node = load(scene_path).instantiate()
	root.add_child(scene)
	if args.has("setup"):
		var setup_script: GDScript = load(args.setup)
		await setup_script.setup(scene)
	var frame := 0
	var last: int = shots.max()
	while frame < last:
		await process_frame
		frame += 1
		if frame in shots:
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			var path := out if shots.size() == 1 else out.get_basename() + "_%d.png" % frame
			img.save_png(path)
			print("saved ", path)
	quit()
