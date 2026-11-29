extends ModeBase
## Free-for-all: everyone (players + bots up to 12) in a shrinking ring. Last bean standing wins.

const FIGHTERS := 12
const ARENA_RADIUS := 90.0
const STORM_SHADER := preload("res://fx/storm_wall.gdshader")
const VIGNETTE_SHADER := preload("res://fx/storm_vignette.gdshader")
const SPAWN_RADIUS := Vector2(60.0, 75.0)
const SPAWN_SPACING := 15.0 ## nobody starts within this of anyone else
const SPAWN_JITTER := 0.12 ## radians either way around the slot

var ring := RingSchedule.new(RingSchedule.BRAWL_STAGES, ARENA_RADIUS)
var spots: Array = [] ## pickup spots from BrawlMap.build
var match_time := 0.0
var clock_running := false
var ring_wall: MeshInstance3D
var ring_base: MeshInstance3D
var storm_tint: ColorRect
var _tint := 0.0
var _slots: Array[int] = []
var _taken: Array[Vector3] = []
var _ring_tick := 0.0
var _check := 0.0
var _over := false
var _spectating: Node3D


func build_level() -> void:
	LevelKit.setup_environment(self)
	spots = BrawlMap.build(self)
	# The storm: a glowing open cylinder scaled to the current radius, plus a bright band on the floor.
	ring_wall = _ring_mesh(40.0)
	var m := ShaderMaterial.new()
	m.shader = STORM_SHADER
	ring_wall.material_override = m
	ring_wall.position.y = 10.0
	add_child(ring_wall)
	ring_base = _ring_mesh(0.35)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.albedo_color = Color(1.0, 0.35, 0.7)
	ring_base.material_override = bm
	ring_base.position.y = 0.17
	add_child(ring_base)
	_update_ring_visual()


func _ring_mesh(height: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = height
	cm.cap_top = false
	cm.cap_bottom = false
	cm.radial_segments = 96
	mi.mesh = cm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _ready() -> void:
	player_team = 0 # everyone for themselves
	super._ready()
	var layer := CanvasLayer.new()
	layer.layer = -1 # under the HUD
	add_child(layer)
	storm_tint = ColorRect.new()
	storm_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	storm_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vm := ShaderMaterial.new()
	vm.shader = VIGNETTE_SHADER
	storm_tint.material = vm
	layer.add_child(storm_tint)


## Host: slots around the arena edge are dealt out in a random order each match,
## nudged a little, and moved if they land inside a crate.
func spawn_point(i: int) -> Vector3:
	if _slots.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		_slots = BrawlRules.spawn_order(FIGHTERS, rng)
	var slot := _slots[i % FIGHTERS]
	var base := TAU * slot / FIGHTERS
	var mid := (SPAWN_RADIUS.x + SPAWN_RADIUS.y) * 0.5
	var fallback := Vector3(cos(base) * mid, 0.3, sin(base) * mid)
	for attempt in 16:
		var a := base + randf_range(-SPAWN_JITTER, SPAWN_JITTER)
		var r := randf_range(SPAWN_RADIUS.x, SPAWN_RADIUS.y)
		var p := Vector3(cos(a) * r, 0.3, sin(a) * r)
		if is_clear(p):
			_taken.append(p)
			return p
	_taken.append(fallback)
	return fallback


## Room for a bean here: no level geometry and nobody else spawning within a few meters.
func is_clear(p: Vector3) -> bool:
	for q in _taken:
		if Vector2(p.x - q.x, p.z - q.z).length() < SPAWN_SPACING:
			return false
	if not is_inside_tree():
		return true
	var shape := CapsuleShape3D.new()
	shape.radius = 0.8
	shape.height = 2.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(), p + Vector3.UP * 1.3)
	q.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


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
	ring_base.scale = Vector3(r, 1.0, r)
	_update_storm_tint()


func _update_storm_tint() -> void:
	if storm_tint == null:
		return
	var outside := false
	if local_actor != null and is_instance_valid(local_actor) and not local_actor.is_dead() and clock_running:
		outside = ring.is_outside(local_actor.global_position, Vector3.ZERO, match_time)
	_tint = move_toward(_tint, 1.0 if outside else 0.0, get_process_delta_time() * 3.0)
	(storm_tint.material as ShaderMaterial).set_shader_parameter("strength", _tint)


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
