class_name BossArena
extends ModeBase
## Co-op: walk the road (bridge, hop gardens, goblin fort, gauntlet) between Bean Bonfires,
## then wake Lord Quackington and bonk him.

const ENTRY_Z := 19.0
const KILL_Y := -5.0
const BOSS_TITLE := "LORD QUACKINGTON"

var boss: Boss
var _wiping := false
var _won := false
var _check := 0.0
var course := {} ## from BossCourse.build
var course_time := 0.0 ## shared clock for hazards; every peer counts from the host's start signal
var clock_running := false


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
	for n in get_tree().get_nodes_in_group(&"npcs"):
		if is_ancestor_of(n):
			n.queue_free()
	for step in course.steps:
		for e in step.enemies:
			spawn_minion(e.pos)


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
	if not started or not multiplayer.is_server() or boss == null:
		return
	for p in living_players():
		if p.global_position.y < KILL_Y:
			Net.force_hit(p, &"fall")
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
	banner.rpc("YOU DIED", 2.6)
	await get_tree().create_timer(2.8).timeout
	if not is_inside_tree():
		return
	var ps := players()
	for i in ps.size():
		revive_everywhere(ps[i], spawn_point(i))
	boss.reset()
	_boss_intro.rpc(false)
	_spawn_minions()
	_wiping = false


func _on_boss_defeated() -> void:
	_won = true
	award_xp.rpc(300)
	banner.rpc("DUCK DEFEATED", 5.0)
	await get_tree().create_timer(7.0).timeout
	if is_inside_tree():
		Net.end_match()
