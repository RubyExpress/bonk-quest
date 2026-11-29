extends TestCase


func test_ring_radius_schedule() -> void:
	var r := RingSchedule.new()
	assert_near(r.radius_at(0.0), 60.0, 0.001)
	assert_near(r.radius_at(20.0), 60.0, 0.001)
	assert_near(r.radius_at(27.5), 50.0, 0.001)
	assert_near(r.radius_at(35.0), 40.0, 0.001)
	assert_near(r.radius_at(10000.0), 0.0, 0.001)
	assert_true(r.total_time() > 100.0)


func test_outside_detection() -> void:
	var r := RingSchedule.new()
	assert_true(not r.is_outside(Vector3(30, 5, 0), Vector3.ZERO, 0.0))
	assert_true(r.is_outside(Vector3(45, 0, 0), Vector3.ZERO, 40.0), "40 m ring at t=40")
	assert_true(not r.is_outside(Vector3(45, 0, 0), Vector3(10, 0, 0), 40.0), "relative to center")
