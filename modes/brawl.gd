extends ModeBase
## Free-for-all: everyone (players + bots up to 12) in a shrinking ring. Last bean standing wins.

const FIGHTERS := 12
const ARENA_RADIUS := 90.0
const STORM_SHADER := preload("res://fx/storm_wall.gdshader")
const VIGNETTE_SHADER := preload("res://fx/storm_vignette.gdshader")
const SPAWN_RADIUS := Vector2(60.0, 75.0)
const DROP_BLOCK_RADIUS := 2.5
const SPAWN_SPACING := 15.0 ## nobody starts within this of anyone else
const SPAWN_JITTER := 0.12 ## radians either way around the slot

var ring := RingSchedule.new(RingSchedule.BRAWL_STAGES, ARENA_RADIUS)
var spots: Array = [] ## pickup spots from BrawlMap.build
var pickups := {} ## index -> Pickup. Spots use their spot index; dropped weapons use 1000+.
var _restock_left := {} ## host: spot index -> seconds until it restocks
var _drop_left := {} ## host: drop index -> seconds until it disappears
var _drop_seq := 1000
var _mallet_out := false
var _rng := RandomNumberGenerator.new()
var _respawning := {} ## host: Actor -> seconds until it comes back (extra life)
var last_result := {}
var _local_dead_time := 0.0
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
	for i in spots.size():
		var p := Pickup.new()
		p.index = i
		p.position = spots[i].pos
		add_child(p)
		pickups[i] = p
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
	local_actor_spawned.connect(_on_local_spawned)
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
	b.died.connect(_on_fighter_died)
	if multiplayer.is_server():
		var brain := BotBrain.new(int(data.seed))
		brain.ring = ring
		brain.time_fn = func(): return match_time
		brain.pickups_fn = pickup_list
		b.source = brain
	return b


func _make_player(data: Dictionary) -> Actor:
	var a := super._make_player(data)
	a.add_to_group(&"fighters")
	a.died.connect(_on_fighter_died)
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
	_rng.randomize()
	for i in spots.size():
		if spots[i].cat != &"mallet":
			restock(i)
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
		_local_dead_time = 0.0
		if camera.target != local_actor:
			camera.target = local_actor # back from an extra-life respawn
			_spectating = null
		return
	_local_dead_time += get_process_delta_time()
	if _local_dead_time < BrawlRules.RESPAWN_DELAY + 1.0:
		return # stay on your own bean for a moment (you might be coming back)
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
	_grab_pickups()
	tick_pickups(dt)
	_tick_respawns(dt)
	_check -= dt
	if _check <= 0.0 and _respawning.is_empty(): # never end while someone is coming back
		_check = 0.25
		var r := BrawlRules.result(living_fighters().map(func(f): return f.look.display_name))
		if r.done:
			_finish(r)


func _finish(r: Dictionary) -> void:
	_over = true
	last_result = r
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



# --- pickups (host decides, everyone shows) -------------------------------------

## Host: fill a spot. With no contents given, rolls them from the spot's category.
func restock(i: int, kind := &"", weapon := &"") -> void:
	if kind == &"":
		var r := PickupRules.roll(spots[i].cat, _rng)
		kind = r.kind
		weapon = r.weapon
	_restock_left.erase(i)
	_set_pickup.rpc(i, kind, weapon, true, spots[i].pos)


## Host: fighter a takes pickup i (already checked with PickupRules.can_take).
func take(i: int, a: Actor) -> void:
	var p: Pickup = pickups[i]
	var old := a.weapon
	_set_pickup.rpc(i, p.kind, p.weapon, false, p.position)
	if i >= 1000:
		_drop_left.erase(i)
		_remove_pickup.rpc(i)
	elif p.kind != &"mallet":
		_restock_left[i] = PickupRules.respawn_time(p.kind)
	a.apply_pickup.rpc(p.kind, p.weapon)
	if p.kind == &"mallet" and a != local_actor:
		_announce.rpc(a.look.display_name + " grabbed the Mega Mallet!")
	if (p.kind == &"weapon" or p.kind == &"mallet") and old != a.weapon:
		_drop_seq += 1
		var at := a.global_position
		at.y = maxf(at.y - 0.1, 0.0) if a.is_on_floor() else at.y
		_drop_left[_drop_seq] = PickupRules.DROP_LIFETIME
		_set_pickup.rpc(_drop_seq, &"weapon" if old != &"mega_mallet" else &"mallet", old, true, at)
		# Everyone standing here now (not just the dropper) must step away before grabbing it,
		# or two fighters on one spot trade weapons every tick.
		for f in living_fighters():
			if Vector2(f.global_position.x - at.x, f.global_position.z - at.z).length() <= DROP_BLOCK_RADIUS:
				pickups[_drop_seq].blocked.append(f)


func _grab_pickups() -> void:
	var fs := living_fighters()
	fs.sort_custom(func(x, y): return String(x.name) < String(y.name))
	for p: Pickup in pickups.values():
		if not p.available:
			continue
		for f: Actor in fs:
			var d := f.global_position - p.global_position
			var flat := Vector2(d.x, d.z).length()
			if f in p.blocked:
				if flat > DROP_BLOCK_RADIUS:
					p.blocked.erase(f)
				continue
			if flat > PickupRules.TAKE_RADIUS or d.y < -0.6 or d.y > 1.8:
				continue
			if PickupRules.can_take(p.kind, f, p.weapon):
				take(p.index, f)
				break


## Host: count down restocks and drop lifetimes; bring the Mega Mallet out once.
func tick_pickups(dt: float) -> void:
	var r := ring.radius_at(match_time)
	for i in _restock_left.keys():
		_restock_left[i] -= dt
		if _restock_left[i] <= 0.0:
			var pos: Vector3 = spots[i].pos
			if Vector2(pos.x, pos.z).length() < r - 2.0:
				restock(i)
			else:
				_restock_left.erase(i) # the storm has it now
	for i in _drop_left.keys():
		_drop_left[i] -= dt
		if _drop_left[i] <= 0.0:
			_drop_left.erase(i)
			_remove_pickup.rpc(i)
	if not _mallet_out and match_time >= PickupRules.MALLET_DELAY:
		_mallet_out = true
		for i in spots.size():
			if spots[i].cat == &"mallet" and Vector2(spots[i].pos.x, spots[i].pos.z).length() < r - 2.0:
				restock(i)
				banner.rpc("THE MEGA MALLET HAS APPEARED", 2.5)


@rpc("authority", "call_local", "reliable")
func _set_pickup(i: int, kind: StringName, weapon: StringName, on: bool, at: Vector3) -> void:
	var p: Pickup = pickups.get(i)
	if p == null:
		p = Pickup.new()
		p.index = i
		p.position = at
		add_child(p)
		pickups[i] = p
	p.set_contents(kind, weapon)
	p.set_available(on)


@rpc("authority", "call_local", "reliable")
func _remove_pickup(i: int) -> void:
	var p: Pickup = pickups.get(i)
	if p != null:
		pickups.erase(i)
		p.queue_free()


## For bot brains: everything on the map they might walk to.
func pickup_list() -> Array:
	var out := []
	for p: Pickup in pickups.values():
		out.append({
			"index": p.index, "pos": p.global_position, "kind": p.kind, "weapon": p.weapon,
			"available": p.available, "path": spots[p.index].path if p.index < spots.size() else [],
		})
	return out



# --- extra lives (host) ----------------------------------------------------------

func _on_fighter_died(a: Actor) -> void:
	if not multiplayer.is_server() or _over or not started:
		return
	if a.has_life and BrawlRules.can_respawn(ring.radius_at(match_time)):
		_set_life.rpc(actors_root.get_path_to(a), false)
		_life_used.rpc(actors_root.get_path_to(a))
		_respawning[a] = BrawlRules.RESPAWN_DELAY


func _tick_respawns(dt: float) -> void:
	for a in _respawning.keys():
		if not is_instance_valid(a):
			_respawning.erase(a)
			continue
		_respawning[a] -= dt
		if _respawning[a] > 0.0:
			continue
		_respawning.erase(a)
		var r := ring.radius_at(match_time)
		if not BrawlRules.can_respawn(r):
			continue # the storm closed while they were waiting
		var at := respawn_spot(r)
		revive_everywhere(a, at)
		_protect.rpc(actors_root.get_path_to(a), BrawlRules.RESPAWN_PROTECT)


## Host: a random open spot inside the storm.
func respawn_spot(r: float) -> Vector3:
	var inner := maxf(r - 3.0, 1.0)
	for attempt in 30:
		var ang := randf() * TAU
		var d := sqrt(randf()) * inner
		var p := Vector3(cos(ang) * d, 0.3, sin(ang) * d)
		if _geometry_clear(p):
			return p
	return Vector3(0, 0.3, 0)


func _geometry_clear(p: Vector3) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.8
	shape.height = 2.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(), p + Vector3.UP * 1.3)
	q.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


@rpc("authority", "call_local", "reliable")
func _set_life(path: NodePath, on: bool) -> void:
	var a := actors_root.get_node_or_null(path) as Actor
	if a != null:
		a.has_life = on
		a._update_name_tag()


@rpc("authority", "call_local", "reliable")
func _protect(path: NodePath, seconds: float) -> void:
	var a := actors_root.get_node_or_null(path) as Actor
	if a != null:
		a.protect(seconds)



# --- messages ---------------------------------------------------------------------

func _on_local_spawned(a: Actor) -> void:
	a.picked_up.connect(_on_local_picked_up)


func _on_local_picked_up(kind: StringName, weapon_id: StringName) -> void:
	if hud == null:
		return
	if kind == &"life":
		hud.toast("♥ EXTRA LIFE! You'll come back once.", 3.0)
	elif kind == &"weapon" or kind == &"mallet":
		hud.toast("Picked up " + PartCatalog.weapon_name(weapon_id), 2.0)
	else:
		hud.toast(PickupRules.label(kind, weapon_id) + "!", 1.5)


@rpc("authority", "call_local", "reliable")
func _announce(text: String) -> void:
	if hud != null:
		hud.toast(text, 3.0)


@rpc("authority", "call_local", "reliable")
func _life_used(path: NodePath) -> void:
	var a := actors_root.get_node_or_null(path) as Actor
	if a == null or hud == null:
		return
	if a == local_actor:
		hud.toast("EXTRA LIFE USED! Back in 2...", 2.5)
	else:
		hud.toast(a.look.display_name + " is coming back!", 2.5)
