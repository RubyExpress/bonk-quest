extends ModeBase
## Free-for-all: everyone (players + bots up to 8) in a shrinking ring. Last bean standing wins.

const FIGHTERS := 8
const ARENA_RADIUS := 60.0

var ring := RingSchedule.new()
var match_time := 0.0
var clock_running := false
var ring_wall: MeshInstance3D
var _ring_tick := 0.0
var _check := 0.0
var _over := false
var _spectating: Node3D


func build_level() -> void:
	var P := Toon.PALETTE
	LevelKit.setup_environment(self)
	var dirt := Color("d9a35f")
	var ground := LevelKit.cylinder(self, ARENA_RADIUS + 4.0, 4.0, Vector3(0, -2, 0), dirt)
	(ground.get_child(0) as MeshInstance3D).material_override = Toon.checker(dirt, 3.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var colors := [P.orange, P.teal, P.purple, P.pink, P.yellow, P.stone]
	# Cover: chunky crates and walls.
	for i in 34:
		var a := rng.randf() * TAU
		var r := rng.randf_range(10.0, ARENA_RADIUS - 4.0)
		var size := Vector3(rng.randf_range(1.5, 4.5), rng.randf_range(1.0, 3.2), rng.randf_range(1.5, 4.5))
		LevelKit.box(self, size, Vector3(cos(a) * r, size.y * 0.5, sin(a) * r), colors[i % colors.size()], Vector3(0, rng.randf() * 90.0, 0))
	# Ramps up onto a few crates.
	for i in 8:
		var a := TAU * i / 8.0
		var pos := Vector3(cos(a) * 28.0, 0.9, sin(a) * 28.0)
		LevelKit.ramp(self, Vector3(3.0, 0.4, 6.0), pos, -17.0, rad_to_deg(-a) + 90.0, P.wood)
	# Central tower: stacked platforms with stairs.
	LevelKit.box(self, Vector3(8, 3, 8), Vector3(0, 1.5, 0), P.stone)
	LevelKit.box(self, Vector3(5, 3, 5), Vector3(0, 4.5, 0), P.purple)
	LevelKit.box(self, Vector3(2.5, 0.5, 2.5), Vector3(0, 6.25, 0), P.yellow)
	for k in 6:
		LevelKit.box(self, Vector3(3, 0.5, 1.4), Vector3(0, 0.25 + k * 0.5, 7.0 - k * 0.9), P.wood)
	LevelKit.ramp(self, Vector3(2.4, 0.4, 5.0), Vector3(3.7, 4.2, 0), -20.0, 90.0, P.wood)
	# The ring wall: an open cylinder scaled to the current radius.
	ring_wall = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 40.0
	cm.cap_top = false
	cm.cap_bottom = false
	cm.radial_segments = 96
	ring_wall.mesh = cm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(1.0, 0.3, 0.6, 0.22)
	ring_wall.material_override = m
	ring_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_wall.position.y = 10.0
	add_child(ring_wall)
	_update_ring_visual()


func _ready() -> void:
	player_team = 0 # everyone for themselves
	super._ready()


func spawn_point(i: int) -> Vector3:
	var a := TAU * i / FIGHTERS
	return Vector3(cos(a) * 42.0, 0.3, sin(a) * 42.0)


func make_custom(data: Dictionary) -> Node:
	if data.get("kind") != "bot":
		return null
	var b: Actor = ACTOR.instantiate()
	b.name = data.name
	b.position = data.pos
	b.look = Customization.from_dict(data.look)
	b.team = 0
	b.set_multiplayer_authority(1)
	b.hit_router = Net.route_hit
	b.add_to_group(&"fighters")
	b.add_to_group(&"bots")
	if multiplayer.is_server():
		var brain := BotBrain.new(int(data.seed))
		brain.ring = ring
		brain.time_fn = func(): return match_time
		b.source = brain
	return b


func _make_player(data: Dictionary) -> Actor:
	var a := super._make_player(data)
	a.add_to_group(&"fighters")
	return a


func on_match_start() -> void:
	var humans := players().size()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var names := BrawlRules.bot_names(maxi(FIGHTERS - humans, 0), rng)
	for i in names.size():
		var look := Customization.random(rng)
		look.display_name = names[i]
		spawn({"kind": "bot", "name": "Bot%d" % i, "pos": spawn_point(humans + i), "look": look.to_dict(), "seed": rng.randi()})
	_start_clock.rpc()


@rpc("authority", "call_local", "reliable")
func _start_clock() -> void:
	match_time = 0.0
	clock_running = true
	if hud != null:
		hud.show_banner("BRAWL!", 2.0)
		hud.toast("Stay inside the pink ring. Last bean standing wins.", 4.0)


@rpc("authority", "call_local", "reliable")
func banner(text: String, seconds: float) -> void:
	if hud != null:
		hud.show_banner(text, seconds)


func fighters() -> Array:
	return get_tree().get_nodes_in_group(&"fighters").filter(func(f): return is_ancestor_of(f))


func living_fighters() -> Array:
	return fighters().filter(func(f): return not f.is_dead())


func _process(dt: float) -> void:
	if clock_running and not _over:
		match_time += dt
	_update_ring_visual()
	_update_spectator()


func _update_ring_visual() -> void:
	if ring_wall == null:
		return
	var r := maxf(ring.radius_at(match_time), 0.05)
	ring_wall.scale = Vector3(r, 1.0, r)


func _update_spectator() -> void:
	if camera == null or local_actor == null or not is_instance_valid(local_actor):
		return
	if not local_actor.is_dead():
		return
	if _spectating == null or not is_instance_valid(_spectating) or _spectating.is_dead():
		var alive := living_fighters()
		if alive.is_empty():
			return
		_spectating = alive[randi() % alive.size()]
		camera.target = _spectating
		if hud != null:
			hud.toast("KO'd! Spectating " + _spectating.look.display_name, 3.0)


func _physics_process(dt: float) -> void:
	if not started or not multiplayer.is_server() or _over:
		return
	_ring_tick -= dt
	if _ring_tick <= 0.0:
		_ring_tick = 1.0
		for f in living_fighters():
			if ring.is_outside(f.global_position, Vector3.ZERO, match_time) or f.global_position.y < -5.0:
				Net.force_hit(f, &"ring" if f.global_position.y > -5.0 else &"fall")
	_check -= dt
	if _check <= 0.0:
		_check = 0.25
		var r := BrawlRules.result(living_fighters().map(func(f): return f.look.display_name))
		if r.done:
			_finish(r)


func _finish(r: Dictionary) -> void:
	_over = true
	print("BRAWL OVER at %.1f s: %s" % [match_time, BrawlRules.banner(r)])
	banner.rpc(BrawlRules.banner(r), 6.0)
	_stop_clock.rpc()
	await get_tree().create_timer(7.0).timeout
	if is_inside_tree():
		Net.end_match()


@rpc("authority", "call_local", "reliable")
func _stop_clock() -> void:
	clock_running = false
	_over = true
