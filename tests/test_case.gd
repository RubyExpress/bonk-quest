class_name TestCase
extends RefCounted
## Base class for tests. Methods named test_* are run by tests/run_tests.gd.

var tree: SceneTree
var failures: Array[String] = []
var _owned: Array[Node] = []


func assert_true(cond: bool, msg := "") -> void:
	if not cond:
		_fail("expected true. " + msg)


func assert_eq(a: Variant, b: Variant, msg := "") -> void:
	var comparable := typeof(a) == typeof(b) or (_is_num(a) and _is_num(b))
	if not comparable or a != b:
		_fail("expected %s == %s. %s" % [str(a), str(b), msg])


func assert_near(a: float, b: float, tol: float, msg := "") -> void:
	if absf(a - b) > tol:
		_fail("expected %f within %f of %f. %s" % [a, tol, b, msg])


## Adds a node under the tree root; it is freed after the test.
func add(node: Node) -> Node:
	tree.root.add_child(node)
	_owned.append(node)
	return node


func wait_frames(n: int) -> void:
	for i in n:
		await tree.process_frame


func wait_physics(n: int) -> void:
	for i in n:
		await tree.physics_frame


## Waits (process frames) until cond() is true or the timeout passes. Returns whether it became true.
func until(cond: Callable, timeout_s: float) -> bool:
	var start := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - start > timeout_s * 1000.0:
			return false
		await tree.process_frame
	return true


func cleanup() -> void:
	for n in _owned:
		if is_instance_valid(n):
			n.queue_free()
	_owned.clear()


func _fail(msg: String) -> void:
	failures.append(msg)


func _is_num(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT
