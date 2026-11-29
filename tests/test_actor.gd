extends TestCase

const ACTOR := preload("res://actors/actor.tscn")


class Scripted extends InputSource:
	var fn: Callable
	var t := 0.0

	func _init(f: Callable) -> void:
		fn = f

	func poll(_actor: Actor, dt: float) -> ActorIntent:
		var it: ActorIntent = fn.call(t)
		t += dt
		return it


func _floor() -> void:
	var root := Node3D.new()
	add(root)
	LevelKit.box(root, Vector3(60, 1, 60), Vector3(0, -0.5, 0), Color.WHITE)


func _intent(wish := Vector3.ZERO, jump := false) -> ActorIntent:
	var it := ActorIntent.new()
	it.move.wish_dir = wish
	it.move.jump_pressed = jump
	return it


func _spawn(fn: Callable) -> Actor:
	_floor()
	var a: Actor = ACTOR.instantiate()
	a.source = Scripted.new(fn)
	add(a)
	a.global_position = Vector3(0, 0.05, 0)
	return a


func test_actor_moves_forward() -> void:
	var a := _spawn(func(_t): return _intent(Vector3(0, 0, -1)))
	await wait_physics(60)
	assert_true(a.global_position.z < -5.0, "moved %s" % a.global_position)


func test_actor_jumps_and_lands() -> void:
	var a := _spawn(func(t): return _intent(Vector3.ZERO, t > 0.2 and t < 0.22))
	var got := []
	a.moved_event.connect(func(e): got.append(e))
	await wait_physics(90)
	assert_true(&"jumped" in got, "jumped: %s" % [got])
	assert_true(&"landed" in got, "landed: %s" % [got])


func test_actor_faces_lock_target() -> void:
	var a := _spawn(func(_t): return _intent())
	var target := Node3D.new()
	add(target)
	target.global_position = Vector3(5, 0, 0)
	a.lock_target = target
	await wait_physics(45)
	var look := -a.visual.global_basis.z
	assert_true(look.dot(Vector3.RIGHT) > 0.95, "facing %s" % look)


func test_camera_shake_keeps_spring_arm_distance() -> void:
	var a := _spawn(func(_t): return _intent())
	var cam := PlayerCamera.new()
	cam.target = a
	add(cam)
	await wait_frames(2)
	cam.shake(0.3, 0.5)
	await wait_frames(3)
	assert_near(cam.cam.position.x, 0.0, 0.001, "shake must not move the camera off the arm")
	assert_near(cam.cam.position.y, 0.0, 0.001, "shake must not move the camera off the arm")
	assert_true(absf(cam.cam.h_offset) + absf(cam.cam.v_offset) > 0.0, "shake shows via offsets")
