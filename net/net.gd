extends Node
## Autoload "Net": LAN hosting/joining over ENet, player profiles, match flow,
## and host-authoritative hit resolution. Works offline too (practice mode):
## with no peer, this machine is the host and RPCs run locally.

signal connected_ok
signal connection_failed(reason: String)
signal peer_joined(id: int)
signal peer_left(id: int)
signal server_closed
signal profiles_changed
signal all_ready

const PORT := 7777
const MAX_PLAYERS := 8
const JOIN_TIMEOUT := 5.0
const MAX_HIT_DISTANCE := 4.0
const REASON_UNREACHABLE := "Couldn't reach host"
const REASON_LOST := "Lost connection to host"

var profiles := {} ## peer id -> Customization
var local_profile: Customization ## null = use Game.profile
var friendly_fire := false
var match_mode := ""
var last_error := ""
var pending_profiles := {} ## joined mid-match; added back in the lobby
var ready_timeout := 10.0 ## host stops waiting for peers that never load

var _joining := false
var _join_timer: SceneTreeTimer
var _ready_peers := {}
var _waiting_ready := false
var _ready_gen := 0


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _me() -> Customization:
	return local_profile if local_profile != null else Game.profile


# --- connection -------------------------------------------------------------

func host(port := PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		last_error = "Couldn't host on port %d (is another game already hosting?)" % port
		return err
	multiplayer.multiplayer_peer = peer
	profiles = {1: Customization.from_dict(_me().to_dict())}
	profiles_changed.emit()
	return OK


func join(ip: String, port := PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip.strip_edges(), port)
	if err != OK:
		connection_failed.emit(REASON_UNREACHABLE)
		return err
	multiplayer.multiplayer_peer = peer
	_joining = true
	var timer := get_tree().create_timer(JOIN_TIMEOUT, true, false, true)
	_join_timer = timer
	timer.timeout.connect(_on_join_timeout.bind(timer))
	return OK


func leave() -> void:
	_joining = false
	_join_timer = null
	var p := multiplayer.multiplayer_peer
	if p != null and not (p is OfflineMultiplayerPeer):
		p.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	profiles = {}
	pending_profiles = {}
	_ready_peers = {}
	_waiting_ready = false
	match_mode = ""


func is_online() -> bool:
	var p := multiplayer.multiplayer_peer
	return p != null and not (p is OfflineMultiplayerPeer) \
		and p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func is_host() -> bool:
	return multiplayer.is_server()


func my_id() -> int:
	return multiplayer.get_unique_id()


func local_ip_addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	return out


func _on_join_timeout(timer: SceneTreeTimer) -> void:
	if _joining and _join_timer == timer:
		_fail_join()


func _fail_join() -> void:
	_joining = false
	leave()
	connection_failed.emit(REASON_UNREACHABLE)


func _on_connected() -> void:
	_joining = false
	_join_timer = null
	submit_profile.rpc_id(1, _me().to_dict())
	connected_ok.emit()


func _on_failed() -> void:
	if _joining:
		_fail_join()


func _on_server_disconnected() -> void:
	leave()
	last_error = REASON_LOST
	server_closed.emit()


func _on_peer_connected(id: int) -> void:
	if is_host():
		_push_profiles()
	peer_joined.emit(id)


func _on_peer_disconnected(id: int) -> void:
	if is_host():
		profiles.erase(id)
		pending_profiles.erase(id)
		_ready_peers.erase(id)
		_push_profiles()
		_check_all_ready()
	peer_left.emit(id)


# --- profiles ---------------------------------------------------------------

@rpc("any_peer", "reliable")
func submit_profile(d: Dictionary) -> void:
	if not is_host():
		return
	var sender := multiplayer.get_remote_sender_id()
	if match_mode != "" and not profiles.has(sender):
		pending_profiles[sender] = Customization.from_dict(d) # don't stall a running match
		return
	profiles[sender] = Customization.from_dict(d)
	_push_profiles()


## Host: add players who joined during the last match.
func merge_pending_profiles() -> void:
	if not is_host() or pending_profiles.is_empty():
		return
	for id in pending_profiles:
		profiles[id] = pending_profiles[id]
	pending_profiles = {}
	_push_profiles()


func _push_profiles() -> void:
	var out := {}
	for id in profiles:
		out[id] = profiles[id].to_dict()
	sync_profiles.rpc(out)


@rpc("authority", "call_local", "reliable")
func sync_profiles(d: Dictionary) -> void:
	var fresh := {}
	for id in d:
		if typeof(id) == TYPE_INT and d[id] is Dictionary:
			fresh[id] = Customization.from_dict(d[id])
	profiles = fresh
	profiles_changed.emit()


## Practice mode: just me, offline.
func start_offline() -> void:
	leave()
	profiles = {1: Customization.from_dict(_me().to_dict())}
	profiles_changed.emit()


# --- match flow ---------------------------------------------------------------

## Host only: everyone switches to the mode scene.
func start_match(mode_scene: String, ff := false) -> void:
	if not is_host():
		return
	begin_match.rpc(mode_scene, ff)


@rpc("authority", "call_local", "reliable")
func begin_match(mode_scene: String, ff: bool) -> void:
	match_mode = mode_scene
	friendly_fire = ff
	_ready_peers = {}
	_waiting_ready = true
	Game.goto(mode_scene)


## Host only: everyone goes back to the lobby (or menu when offline).
func end_match() -> void:
	if not is_host():
		return
	back_to_lobby.rpc()


@rpc("authority", "call_local", "reliable")
func back_to_lobby() -> void:
	match_mode = ""
	merge_pending_profiles()
	if is_online():
		Game.goto("res://ui/lobby.tscn")
	else:
		Game.goto_menu()


## Host: start waiting for peers to report their mode scene loaded.
func expect_ready() -> void:
	if not _waiting_ready:
		_ready_peers = {}
	_waiting_ready = true
	_ready_gen += 1
	get_tree().create_timer(ready_timeout, true, false, true).timeout.connect(_on_ready_timeout.bind(_ready_gen))


func _on_ready_timeout(gen: int) -> void:
	if _waiting_ready and gen == _ready_gen and is_host():
		_waiting_ready = false
		all_ready.emit()


## Called by a mode scene once it has loaded on this peer.
func report_ready() -> void:
	if is_host():
		_mark_ready(1)
	else:
		_client_ready.rpc_id(1)


@rpc("any_peer", "reliable")
func _client_ready() -> void:
	if is_host():
		_mark_ready(multiplayer.get_remote_sender_id())


func _mark_ready(id: int) -> void:
	_ready_peers[id] = true
	_check_all_ready()


func _check_all_ready() -> void:
	if not _waiting_ready or not is_host():
		return
	for id in profiles:
		if not _ready_peers.has(id):
			return
	_waiting_ready = false
	all_ready.emit()


# --- hits --------------------------------------------------------------------

## Hit router used by actors: report to the host, which validates and broadcasts.
func route_hit(attacker: Node3D, target: Node3D, attack_id: StringName) -> void:
	if is_host():
		resolve_hit(attacker, target, attack_id)
	else:
		_report_hit.rpc_id(1, _rel(attacker), _rel(target), attack_id)


@rpc("any_peer", "reliable")
func _report_hit(attacker_path: NodePath, target_path: NodePath, attack_id: StringName) -> void:
	if not is_host():
		return
	var a := _resolve(attacker_path)
	var t := _resolve(target_path)
	if a == null or t == null:
		return
	# A client may only report hits made by an actor it controls.
	if a.get_multiplayer_authority() != multiplayer.get_remote_sender_id():
		return
	resolve_hit(a, t, attack_id)


## Host: validate a hit and apply it everywhere. Returns whether it landed.
func resolve_hit(attacker: Node3D, target: Node3D, attack_id: StringName) -> bool:
	if attacker == null or target == null or not is_instance_valid(target):
		return false
	if Attacks.get_def(attack_id) == null:
		return false
	if target.has_method("is_dead") and target.is_dead():
		return false
	if attacker.has_method("is_dead") and attacker.is_dead():
		return false
	if "team" in attacker and "team" in target and not friendly_fire:
		if attacker.team == target.team and attacker.team != 0:
			return false
	var reach: float = MAX_HIT_DISTANCE + (target.hit_radius if "hit_radius" in target else 0.0) \
		+ (attacker.attack_reach if "attack_reach" in attacker else 0.0)
	if attacker.global_position.distance_to(target.global_position) > reach:
		return false
	if "move_state" in target and target.move_state.is_invulnerable():
		return false
	if "protect_left" in target and target.protect_left > 0.0:
		return false
	if "shield" in target and target.shield:
		var d := Attacks.get_def(attack_id)
		var heavy := d != null and d.heavy
		if blocks(target, attacker.global_position, heavy):
			_shield_event.rpc(_rel(target), false)
			return false
		if heavy and target.guard_break_left <= 0.0 and _in_front(target, attacker.global_position):
			_shield_event.rpc(_rel(target), true)
	if "net_mode" in target and target.net_mode == MoveState.Mode.DODGE and not target.is_multiplayer_authority():
		return false # remote player mid-dodge: trust the roll
	var mult: float = attacker.hit_mult() if attacker.has_method("hit_mult") else (attacker.stats.damage_mult if "stats" in attacker else 1.0)
	var kb: float = attacker.knock_mult() if attacker.has_method("knock_mult") else 1.0
	_apply_hit.rpc(_rel(target), attack_id, attacker.global_position, mult, _rel(attacker), kb)
	return true


## True when a shielded target stops this hit: guard up, not a heavy, attacker in front.
static func blocks(target: Node3D, attacker_pos: Vector3, heavy: bool) -> bool:
	if not ("shield" in target) or not target.shield or heavy or target.guard_break_left > 0.0:
		return false
	return _in_front(target, attacker_pos)


static func _in_front(target: Node3D, from: Vector3) -> bool:
	var to := from - target.global_position
	to.y = 0.0
	if to.length() < 0.01:
		return true
	var facing: Vector3 = target.move_state.facing
	facing.y = 0.0
	return facing.normalized().dot(to.normalized()) > 0.3


const GUARD_BREAK := 2.5


@rpc("authority", "call_local", "reliable")
func _shield_event(path: NodePath, broke: bool) -> void:
	var t := _resolve(path)
	if t == null:
		return
	if broke:
		t.on_guard_broken(GUARD_BREAK)
	else:
		t.on_blocked()
		Sfx.play(&"clunk", t.global_position)


## Host-only: a hazard or projectile hits a target, pushing it away from from_pos.
## Dodge iframes and post-respawn protection beat it, like they beat attacks.
func force_hit_from(target: Node3D, attack_id: StringName, from_pos: Vector3) -> void:
	if not is_host() or target == null:
		return
	if "move_state" in target and target.move_state.is_invulnerable():
		return
	if "protect_left" in target and target.protect_left > 0.0:
		return
	_apply_hit.rpc(_rel(target), attack_id, from_pos, 1.0, NodePath(), 1.0)


## Host: environment damage (falling, ring) with no attacker and no range check.
func force_hit(target: Node3D, attack_id: StringName) -> void:
	if is_host() and target != null and not (target.has_method("is_dead") and target.is_dead()):
		_apply_hit.rpc(_rel(target), attack_id, target.global_position, 1.0, NodePath(), 1.0)


@rpc("authority", "call_local", "reliable")
func _apply_hit(target_path: NodePath, attack_id: StringName, from_pos: Vector3, mult: float, attacker_path: NodePath, kb_mult := 1.0) -> void:
	var t := _resolve(target_path)
	if t != null and t.has_method("receive_hit"):
		var attacker := _resolve(attacker_path)
		var applied: int = t.receive_hit(attack_id, from_pos, mult, attacker, true, kb_mult)
		if applied > 0 and t.has_method("note_attacker"):
			t.note_attacker(attacker, applied)


func _mp_root() -> Node:
	var p: NodePath = multiplayer.root_path if multiplayer is SceneMultiplayer else NodePath()
	if p.is_empty():
		return get_tree().root
	return get_node(p)


func _rel(n: Node) -> NodePath:
	return _mp_root().get_path_to(n)


func _resolve(p: NodePath) -> Node3D:
	if p.is_empty():
		return null
	var n := _mp_root().get_node_or_null(p)
	return n as Node3D
