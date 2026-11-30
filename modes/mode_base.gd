class_name ModeBase
extends Node3D
## Base for match scenes. Builds the level, spawns everyone through a MultiplayerSpawner
## once all peers have loaded, attaches the camera to this machine's actor.

signal local_actor_spawned(a: Actor)
signal actor_revived(a: Actor)

const ACTOR := preload("res://actors/actor.tscn")

var actors_root: Node3D
var spawner: MultiplayerSpawner
var local_actor: Actor
var camera: PlayerCamera
var player_team := 1
var started := false
var hud: Hud
var _npc_seq := 0


func _ready() -> void:
	build_level()
	actors_root = Node3D.new()
	actors_root.name = "Actors"
	add_child(actors_root)
	spawner = MultiplayerSpawner.new()
	spawner.name = "Spawner"
	add_child(spawner)
	spawner.spawn_path = spawner.get_path_to(actors_root)
	spawner.spawn_function = _spawn_from_data
	# Built up front so Esc → Leave works even if spawning never happens.
	var pm := PauseMenu.new()
	pm.leave_requested.connect(leave_match)
	add_child(pm)
	Net.peer_left.connect(_on_peer_left)
	if Net.profiles.is_empty():
		Net.start_offline() # launched directly (dev / tests)
	if Net.is_host():
		Net.all_ready.connect(_on_all_ready, CONNECT_ONE_SHOT)
		Net.expect_ready()
	Net.report_ready.call_deferred()


## Override: build lights, ground, props.
func build_level() -> void:
	LevelKit.setup_environment(self)
	LevelKit.ground(self, 40.0, Toon.PALETTE.grass)


## Override: where player i spawns.
func spawn_point(i: int) -> Vector3:
	return Vector3(i * 2.0 - 3.0, 0.2, 6.0)


## Override (host): spawn NPCs, start timers.
func on_match_start() -> void:
	pass


## Override: build non-player spawns (kind != "player"). Must return an unparented node.
func make_custom(_data: Dictionary) -> Node:
	return null


func _on_all_ready() -> void:
	var ids := Net.profiles.keys()
	ids.sort()
	for i in ids.size():
		var id: int = ids[i]
		spawn({"kind": "player", "peer": id, "pos": spawn_point(i), "look": Net.profiles[id].to_dict()})
	started = true
	on_match_start()


## Host only.
func spawn(data: Dictionary) -> Node:
	return spawner.spawn(data)


func _spawn_from_data(data: Dictionary) -> Node:
	match data.get("kind"):
		"player":
			return _make_player(data)
		"minion":
			return _make_minion(data)
	return make_custom(data)


func _make_player(data: Dictionary) -> Actor:
	var peer: int = data.peer
	var a: Actor = ACTOR.instantiate()
	a.name = str(peer)
	a.position = data.pos
	a.look = Customization.from_dict(data.look)
	a.team = player_team
	a.set_multiplayer_authority(peer)
	a.hit_router = Net.route_hit
	a.add_to_group(&"players")
	if peer == multiplayer.get_unique_id():
		var input := PlayerInput.new()
		a.source = input
		_attach_camera.call_deferred(a, input)
	return a


func _attach_camera(a: Actor, input: PlayerInput) -> void:
	local_actor = a
	camera = PlayerCamera.new()
	camera.target = a
	camera.mouse_sensitivity = Game.settings.mouse_sensitivity
	camera.invert_y = Game.settings.invert_y
	add_child(camera)
	input.camera_basis_source = camera
	hud = Hud.new()
	hud.actor = a
	hud.add_to_group(&"hud")
	add_child(hud)
	Game.leveling.apply_to(a.stats)
	a.stats.heal_full()
	get_tree().create_timer(0.5).timeout.connect(a.push_stats)
	local_actor_spawned.emit(a)


## Host → everyone: grant XP to each peer's own living player.
@rpc("authority", "call_local", "reliable")
func award_xp(amount: int) -> void:
	if local_actor == null or not is_instance_valid(local_actor) or local_actor.is_dead():
		return
	var gained := Game.leveling.add_xp(amount)
	Game.save_profile()
	if gained > 0 and hud != null:
		hud.on_level_up(gained)


## Host: spawn a goblin minion.
func spawn_minion(at: Vector3) -> Node:
	_npc_seq += 1
	return spawn({"kind": "minion", "name": "Minion%d" % _npc_seq, "pos": at, "seed": _npc_seq * 7919})


func _make_minion(data: Dictionary) -> Actor:
	var m: Actor = ACTOR.instantiate()
	m.name = data.name
	m.position = data.pos
	var c := Customization.new()
	c.display_name = "Goblin"
	c.body_color = Color("6bbf4e")
	c.face = &"angry"
	c.hat = &"none"
	c.head_scale = 1.3
	c.height = 0.7
	c.weapon = &"spoon"
	m.look = c
	m.team = 2
	m.attack_scale = 0.85
	m.light_attack = &"minion_poke"
	m.set_multiplayer_authority(1)
	m.hit_router = Net.route_hit
	m.add_to_group(&"npcs")
	m.stats.max_health = 40
	m.stats.health = 40
	m.model.tuning = MovementTuning.new()
	m.model.tuning.walk_speed = 4.2
	m.model.tuning.sprint_speed = 6.5
	if multiplayer.is_server():
		m.source = MinionBrain.new(int(data.get("seed", 1)))
		m.died.connect(_on_npc_died)
	m.ready.connect(_shrink_minion.bind(m))
	return m


func _shrink_minion(m: Actor) -> void:
	m.visual.scale = Vector3.ONE * 0.8
	m.name_tag.visible = false


func _on_npc_died(a: Actor) -> void:
	award_xp.rpc(int(a.get_meta("xp", 20)))
	await get_tree().create_timer(2.5).timeout
	if is_instance_valid(a):
		a.queue_free()


## Local player chose "Leave match".
func leave_match() -> void:
	if Net.is_host():
		Net.end_match() # host leaving ends the round for everyone (back to lobby)
	else:
		Net.leave()
		Game.goto_menu()


func players() -> Array[Actor]:
	var out: Array[Actor] = []
	for n in get_tree().get_nodes_in_group(&"players"):
		if n is Actor and is_ancestor_of(n):
			out.append(n)
	return out


func living_players() -> Array[Actor]:
	return players().filter(func(a): return not a.is_dead())


func _on_peer_left(id: int) -> void:
	if Net.is_host():
		var n := actors_root.get_node_or_null(str(id))
		if n != null:
			n.queue_free()


## Host: bring an actor back on every peer.
func revive_everywhere(a: Actor, at: Vector3) -> void:
	_revive.rpc(actors_root.get_path_to(a), at)


@rpc("authority", "call_local", "reliable")
func _revive(path: NodePath, at: Vector3) -> void:
	var a := actors_root.get_node_or_null(path) as Actor
	if a != null:
		a.revive(at)
		actor_revived.emit(a)
