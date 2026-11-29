extends Node3D
## Dev playground: flat checker ground with ramps and boxes to test movement and combat.

var P := Toon.PALETTE


func _ready() -> void:
	LevelKit.setup_environment(self)
	LevelKit.ground(self, 60.0, P.grass)
	LevelKit.box(self, Vector3(3, 2, 3), Vector3(6, 1, -6), P.orange)
	LevelKit.box(self, Vector3(2, 4, 2), Vector3(-7, 2, -8), P.purple)
	LevelKit.box(self, Vector3(6, 1, 6), Vector3(-10, 0.5, 6), P.teal)
	LevelKit.ramp(self, Vector3(4, 0.5, 8), Vector3(10, 1.4, 6), -20.0, 0.0, P.sand)
	LevelKit.cylinder(self, 1.5, 6.0, Vector3(0, 3, -16), P.pink)
	for i in 5:
		LevelKit.box(self, Vector3(2, 0.6 * (i + 1), 2), Vector3(-4 + i * 2.0, 0.3 * (i + 1), 14), P.yellow)
	player = spawn_local_player(Vector3(0, 0.1, 4))
	spawn_dummy(Vector3(0, 0.1, 0))


func spawn_dummy(at: Vector3) -> Actor:
	var d: Actor = preload("res://actors/actor.tscn").instantiate()
	var c := Customization.new()
	c.display_name = "Dummy"
	c.body_color = Color("c9a46b")
	c.face = &"derp"
	c.hat = &"traffic_cone"
	c.belly = 1.5
	d.look = c
	d.team = 3
	d.name = "Dummy"
	add_child(d)
	d.global_position = at
	d.stats.max_health = 300
	d.stats.heal_full()
	d.died.connect(_respawn_dummy.bind(at))
	return d


func _respawn_dummy(a: Actor, at: Vector3) -> void:
	await get_tree().create_timer(2.0).timeout
	if is_instance_valid(a):
		a.revive(at)


var player: Actor
var camera: PlayerCamera


func spawn_local_player(at: Vector3) -> Actor:
	var a: Actor = preload("res://actors/actor.tscn").instantiate()
	var input := PlayerInput.new()
	a.source = input
	a.look = Game.profile
	add_child(a)
	a.global_position = at
	camera = PlayerCamera.new()
	camera.target = a
	add_child(camera)
	input.camera_basis_source = camera
	return a
