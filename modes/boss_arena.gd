class_name BossArena
extends ModeBase
## Co-op: walk the road (bridge, hop gardens, goblin fort, gauntlet) between Bean Bonfires,
## then wake Lord Quackington and bonk him.

const ENTRY_Z := 19.0
const KILL_Y := -5.0
const BOSS_TITLE := "LORD QUACKINGTON"
const LIGHT_RADIUS := 3.0
const ENEMY_XP := {&"goblin": 20, &"archer": 30, &"shield": 35}

var boss: Boss
var _wiping := false
var _won := false
var _check := 0.0
var course := {} ## from BossCourse.build
var course_time := 0.0 ## shared clock for hazards; every peer counts from the host's start signal
var clock_running := false
var campfire_nodes: Array[Campfire] = []
var lit := 0 ## newest lit campfire (the team's respawn point)
var respawn_delay := 4.0
var step_enemies := {} ## host: step index -> Array of enemy Actors
var last_reset_step := -1
var _respawn_left := {} ## host: player -> seconds until their solo respawn
var _hammer_hit := {} ## host: [player, hammer index] -> course time of last hit
var arrows := {} ## id -> Arrow (every peer)
var _arrow_seq := 0
const ARROW_HIT_RADIUS := 0.7
var _gate_open := false
var _tile_state := {} ## tile index -> {"phase": &"shake"|&"down", "left": seconds}
const TILE_SHAKE := 0.7
const TILE_DOWN := 4.0
const HAMMER_HIT_RADIUS := 1.3
const HAMMER_REHIT := 0.8


func build_level() -> void:
	var P := Toon.PALETTE
	LevelKit.setup_environment(self)
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 600)
	water.mesh = pm
	var wm := Toon.material(Color("3fb7e8"))
	wm.set_shader_parameter("checker_scale", 6.0)
	wm.set_shader_parameter("checker_dark", 0.93)
	water.material_override = wm
	water.position = Vector3(0, -3.0, 110.0)
	add_child(water)
	# Main island and its sandy rim.
	var sand := MeshInstance3D.new()
	sand.mesh = BeanRig._cyl(22.5, 3.0)
	sand.material_override = Toon.material(P.sand)
	sand.position.y = -2.3
	add_child(sand)
	var island := LevelKit.cylinder(self, 21.0, 4.0, Vector3(0, -2, 0), P.grass)
	(island.get_child(0) as MeshInstance3D).material_override = Toon.checker(P.grass, 2.5)
	for k in 6:
		var a := TAU * k / 6.0 + 0.3
		LevelKit.cylinder(self, 1.1, 7.0, Vector3(cos(a) * 14.5, 3.5, sin(a) * 14.5), P.stone)
	for k in 4:
		var a := TAU * k / 4.0 + PI * 0.25
		var pos := Vector3(cos(a) * 9.0, 0.5, sin(a) * 9.0)
		LevelKit.ramp(self, Vector3(3.0, 0.4, 5.0), pos, -14.0, rad_to_deg(-a) + 90.0, P.wood)
	# Short bridge from the last campfire's pad onto the island.
	LevelKit.box(self, Vector3(4.5, 1.0, 13.0), Vector3(0, -0.5, 25.5), P.wood)
	for sx in [-1.0, 1.0]:
		LevelKit.box(self, Vector3(0.3, 0.8, 13.0), Vector3(2.4 * sx, 0.4, 25.5), P.wood.darkened(0.2))
	course = BossCourse.build(self)
	for i in course.campfires.size():
		var f := Campfire.new()
		f.index = i
		f.lit = i == 0
		f.position = course.campfires[i]
		add_child(f)
		campfire_nodes.append(f)
	# Fog wall at the island entrance (no collision; it's a doorway).
	var fog := MeshInstance3D.new()
	var fb := BoxMesh.new()
	fb.size = Vector3(6.5, 5.0, 0.4)
	fog.mesh = fb
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.albedo_color = Color(0.85, 0.75, 1.0, 0.35)
	fog.material_override = fm
	fog.position = Vector3(0, 2.5, ENTRY_Z + 0.3)
	fog.name = "FogWall"
	add_child(fog)


func spawn_point(i: int) -> Vector3:
	return campfire_spot(0, i)


## A spot near campfire c for player i (spread out so beans don't stack).
func campfire_spot(c: int, i: int) -> Vector3:
	var f: Vector3 = course.campfires[c] if not course.is_empty() else Vector3(0, 0, 37.5)
	return f + Vector3((i % 4) * 1.6 - 2.4, 0.2, -2.0 - int(i / 4) * 1.6)


func _make_player(data: Dictionary) -> Actor:
	var a := super._make_player(data)
	track_player(a)
	return a


## Host listens for this player's deaths (solo respawns). Tests use it for a stand-in partner.
func track_player(a: Actor) -> void:
	a.died.connect(_on_player_died)


func make_custom(data: Dictionary) -> Node:
	if data.get("kind") == "boss":
		var b := Boss.new()
		b.name = "Boss"
		b.position = data.pos
		b.set_player_count.call_deferred(int(data.get("n", 1)))
		boss = b
		return b
	return null


func on_match_start() -> void:
	_start_clock.rpc()
	spawn({"kind": "boss", "pos": Vector3(0, 0.1, 0), "n": players().size()})
	boss.defeated.connect(_on_boss_defeated)
	boss.enraged.connect(func(): banner.rpc("HE'S MAD NOW", 2.5))
	_spawn_minions()


func _spawn_minions() -> void:
	for k in course.steps.size():
		_spawn_step(k)


## Host: every enemy of step k, fresh.
func _spawn_step(k: int) -> void:
	var list: Array = []
	for e in course.steps[k].enemies:
		_npc_seq += 1
		var m := spawn({"kind": "minion", "name": "Minion%d" % _npc_seq, "pos": e.pos, "seed": _npc_seq * 7919, "enemy": String(e.kind)})
		list.append(m)
	step_enemies[k] = list


## Host: put step k back the way it started (enemies, and later its hazards and gate).
func reset_step(k: int) -> void:
	last_reset_step = k
	if k < 0 or k >= course.steps.size():
		return
	for e in step_enemies.get(k, []):
		if is_instance_valid(e):
			e.queue_free()
	_spawn_step(k)
	if k == 2:
		_set_gate.rpc(false)
	if k == 3:
		_restore_tiles.rpc()


@rpc("authority", "call_local", "reliable")
func _start_clock() -> void:
	course_time = 0.0
	clock_running = true


func _process(dt: float) -> void:
	if clock_running:
		course_time += dt


@rpc("authority", "call_local", "reliable")
func banner(text: String, seconds: float) -> void:
	if hud != null:
		hud.show_banner(text, seconds)


@rpc("authority", "call_local", "reliable")
func _boss_intro(show: bool) -> void:
	if hud != null:
		hud.set_boss(boss if show else null, BOSS_TITLE)
		if show:
			hud.show_banner(BOSS_TITLE, 2.5)


func _physics_process(dt: float) -> void:
	_pose_hazards()
	_tick_tiles(dt)
	if not started or not multiplayer.is_server() or boss == null:
		return
	_check_hammers()
	_check_tiles()
	_check_arrows()
	if not _gate_open and step_cleared(2):
		_set_gate.rpc(true)
	for p in living_players():
		if p.global_position.y < KILL_Y:
			Net.force_hit(p, &"fall")
	_check_campfires()
	_tick_respawns(dt)
	if not boss.awake and not boss.is_dead():
		for p in living_players():
			if p.global_position.z < ENTRY_Z:
				boss.wake()
				_boss_intro.rpc(true)
				break
	_check -= dt
	if _check <= 0.0:
		_check = 0.25
		var ps := players()
		if not _wiping and not _won and ps.size() > 0 and living_players().is_empty():
			_wipe()


func _wipe() -> void:
	_wiping = true
	_respawn_left.clear() # everyone comes back together
	banner.rpc("YOU DIED", 2.6)
	await get_tree().create_timer(2.8).timeout
	if not is_inside_tree():
		return
	var ps := players()
	for i in ps.size():
		revive_everywhere(ps[i], campfire_spot(lit, i))
	boss.reset()
	_boss_intro.rpc(false)
	if lit < course.steps.size():
		reset_step(lit)
	_wiping = false


func _on_boss_defeated() -> void:
	_won = true
	award_xp.rpc(300)
	banner.rpc("DUCK DEFEATED", 5.0)
	await get_tree().create_timer(7.0).timeout
	if is_inside_tree():
		Net.end_match()



func _make_minion(data: Dictionary) -> Actor:
	var m := super._make_minion(data)
	var kind := StringName(data.get("enemy", "goblin"))
	m.set_meta("enemy", kind)
	m.set_meta("xp", ENEMY_XP.get(kind, 20))
	if kind == &"archer":
		m.stats.max_health = 25
		m.stats.health = 25
		m.look.body_color = Color("a6c94a")
		m.look.display_name = "Archer Goblin"
		if multiplayer.is_server():
			var brain := ArcherBrain.new(int(data.get("seed", 1)))
			brain.shoot_fn = _shoot_arrow
			brain.draw_fn = func(x): _archer_draw.rpc(actors_root.get_path_to(x))
			m.source = brain
	if kind == &"shield":
		m.shield = true
		m.stats.max_health = 60
		m.stats.health = 60
		m.model.tuning.walk_speed = 3.4
		m.model.tuning.sprint_speed = 4.8
		m.look.body_color = Color("4f9a3a")
		m.look.display_name = "Shield Goblin"
		m.ready.connect(func(): m.rig.add_shield())
	if m.source != null:
		m.set_meta("brain", m.source)
	return m


# --- campfires and respawns (host) ---------------------------------------------------

func _check_campfires() -> void:
	for p in living_players():
		for i in range(course.campfires.size() - 1, lit, -1):
			var f: Vector3 = course.campfires[i]
			var d := p.global_position - f
			var touched := Vector2(d.x, d.z).length() < LIGHT_RADIUS and absf(d.y) < 2.5
			var passed := d.z < -1.0 and p.global_position.z > _next_fire_z(i) and absf(d.y) < 4.0
			if touched or passed:
				_light.rpc(i)
				return


## The z of the campfire after i (or the island), so "walked past i" means between i and the next one.
func _next_fire_z(i: int) -> float:
	return course.campfires[i + 1].z if i + 1 < course.campfires.size() else ENTRY_Z


@rpc("authority", "call_local", "reliable")
func _light(i: int) -> void:
	if i <= lit:
		return
	lit = i
	for f in campfire_nodes:
		f.set_lit(f.index <= i)
	for p in players():
		if not p.is_dead():
			p.stats.heal_full()
	if hud != null:
		hud.show_banner("BONFIRE LIT", 2.0)
		var next: String = course.steps[i].name if i < course.steps.size() else BOSS_TITLE
		hud.toast("Saved. Next: " + next, 3.0)


func _on_player_died(a: Actor) -> void:
	if not multiplayer.is_server() or _wiping or _won:
		return
	if not living_players().is_empty():
		_respawn_left[a] = respawn_delay


func _tick_respawns(dt: float) -> void:
	var ps := players()
	for a in _respawn_left.keys():
		if not is_instance_valid(a):
			_respawn_left.erase(a)
			continue
		_respawn_left[a] -= dt
		if _respawn_left[a] <= 0.0:
			_respawn_left.erase(a)
			revive_everywhere(a, campfire_spot(lit, maxi(ps.find(a), 0)))



# --- hazards ---------------------------------------------------------------------------

## Every peer: platforms and hammers follow the shared course clock.
func _pose_hazards() -> void:
	if course.is_empty():
		return
	for pl in course.platforms:
		pl.node.global_position = Hazards.platform_pos(pl.a, pl.b, pl.period, course_time)
	for h in course.hammers:
		h.node.global_basis = Hazards.hammer_basis(h, course_time)


func _check_hammers() -> void:
	for i in course.hammers.size():
		var h: Dictionary = course.hammers[i]
		var head := Hazards.hammer_head(h, course_time)
		var ahead := Hazards.hammer_head(h, course_time + 0.02)
		var swing := ahead - head
		swing.y = 0.0
		for p in living_players():
			var key := [p, i]
			if course_time - float(_hammer_hit.get(key, -99.0)) < HAMMER_REHIT:
				continue
			if (p.global_position + Vector3.UP).distance_to(head) > HAMMER_HIT_RADIUS:
				continue
			_hammer_hit[key] = course_time
			# Push along the swing: the hit "comes from" behind the head's direction of travel.
			var from := p.global_position - (swing.normalized() if swing.length() > 0.001 else Vector3.RIGHT)
			Net.force_hit_from(p, &"hammer", from)


## Host: someone standing on an intact tile starts it crumbling.
func _check_tiles() -> void:
	for i in course.tiles.size():
		if _tile_state.has(i):
			continue
		var t: StaticBody3D = course.tiles[i]
		var top := t.global_position.y + 0.25
		for p in living_players():
			var d := p.global_position - t.global_position
			if absf(d.x) < 1.35 and absf(d.z) < 1.1 and p.global_position.y > top - 0.3 and p.global_position.y < top + 0.7:
				_crumble.rpc(i)
				break


@rpc("authority", "call_local", "reliable")
func _crumble(i: int) -> void:
	if not _tile_state.has(i):
		_tile_state[i] = {"phase": &"shake", "left": TILE_SHAKE}


@rpc("authority", "call_local", "reliable")
func _restore_tiles() -> void:
	for i in _tile_state.keys():
		_set_tile(i, true)
	_tile_state.clear()


func _tick_tiles(dt: float) -> void:
	for i in _tile_state.keys():
		var st: Dictionary = _tile_state[i]
		st.left -= dt
		var t: StaticBody3D = course.tiles[i]
		var mesh := _tile_mesh(t)
		if st.phase == &"shake":
			if mesh != null:
				mesh.position = Vector3(randf_range(-0.05, 0.05), 0, randf_range(-0.05, 0.05))
			if st.left <= 0.0:
				st.phase = &"down"
				st.left = TILE_DOWN
				_set_tile(i, false)
		elif st.left <= 0.0:
			_set_tile(i, true)
			_tile_state.erase(i)


func _set_tile(i: int, solid: bool) -> void:
	var t: StaticBody3D = course.tiles[i]
	for ch in t.get_children():
		if ch is CollisionShape3D:
			ch.set_deferred("disabled", not solid)
	var mesh := _tile_mesh(t)
	if mesh != null:
		mesh.visible = solid
		mesh.position = Vector3.ZERO


func _tile_mesh(t: StaticBody3D) -> MeshInstance3D:
	for ch in t.get_children():
		if ch is MeshInstance3D:
			return ch
	return null


## For tests and debugging: is tile i walkable right now?
func tile_solid(i: int) -> bool:
	for ch in course.tiles[i].get_children():
		if ch is CollisionShape3D:
			return not ch.disabled
	return false



# --- the fort gate ---------------------------------------------------------------------

## Host: every enemy of step k is down (or gone).
func step_cleared(k: int) -> bool:
	for e in step_enemies.get(k, []):
		if is_instance_valid(e) and not e.is_dead():
			return false
	return step_enemies.has(k)


@rpc("authority", "call_local", "reliable")
func _set_gate(open: bool) -> void:
	_gate_open = open
	var g: StaticBody3D = course.gate
	for ch in g.get_children():
		if ch is CollisionShape3D:
			ch.set_deferred("disabled", open)
		elif ch is MeshInstance3D:
			var tw := create_tween()
			tw.tween_property(ch, "position:y", -4.2 if open else 0.0, 0.8).set_trans(Tween.TRANS_QUAD)
	if open and hud != null:
		hud.show_banner("THE GATE OPENS", 2.0)


func gate_solid() -> bool:
	for ch in course.gate.get_children():
		if ch is CollisionShape3D:
			return not ch.disabled
	return false



# --- archers and arrows ----------------------------------------------------------------

## Host: an archer lets go.
func _shoot_arrow(from: Vector3, dir: Vector3) -> void:
	_arrow_seq += 1
	_shoot.rpc(_arrow_seq, from, dir)


@rpc("authority", "call_local", "reliable")
func _shoot(id: int, from: Vector3, dir: Vector3) -> void:
	var a := Arrow.new()
	a.id = id
	a.dir = dir
	a.position = from
	add_child(a)
	arrows[id] = a
	Sfx.play(&"whoosh", from)


@rpc("authority", "call_local", "reliable")
func _arrow_gone(id: int) -> void:
	var a: Arrow = arrows.get(id)
	arrows.erase(id)
	if is_instance_valid(a):
		a.queue_free()


## Host: arrows hit players (unless they're rolling) or the level, or run out of range.
func _check_arrows() -> void:
	var space := get_world_3d().direct_space_state
	for id in arrows.keys():
		var a: Arrow = arrows[id]
		if not is_instance_valid(a):
			arrows.erase(id)
			continue
		if a.traveled > Arrow.MAX_RANGE:
			_arrow_gone.rpc(id)
			continue
		var hit_player := false
		for p in living_players():
			if (p.global_position + Vector3.UP).distance_to(a.global_position) < ARROW_HIT_RADIUS:
				if p.move_state.is_invulnerable():
					continue # rolled through it; it keeps flying
				Net.force_hit_from(p, &"arrow", a.global_position - a.dir)
				hit_player = true
				break
		if hit_player:
			_arrow_gone.rpc(id)
			continue
		var q := PhysicsRayQueryParameters3D.create(a.last_pos, a.global_position)
		q.collision_mask = 1
		if a.traveled > 0.5 and not space.intersect_ray(q).is_empty():
			_arrow_gone.rpc(id)


## Every peer: the archer's wind-up, a glowing orange ball growing at its hands.
@rpc("authority", "call_local", "reliable")
func _archer_draw(path: NodePath) -> void:
	var x := actors_root.get_node_or_null(path) as Actor
	if x == null:
		return
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.25
	sm.height = 0.5
	ball.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("ff9a1f")
	ball.material_override = m
	ball.position = Vector3(0, 1.25, -0.55)
	ball.scale = Vector3.ONE * 0.2
	x.visual.add_child(ball)
	var tw := ball.create_tween()
	tw.tween_property(ball, "scale", Vector3.ONE * 1.2, ArcherBrain.DRAW_TIME)
	tw.tween_callback(ball.queue_free)
