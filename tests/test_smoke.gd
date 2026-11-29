extends TestCase


func test_math_works() -> void:
	assert_eq(1 + 1, 2)


func test_failure_is_reported_when_expected() -> void:
	var probe := TestCase.new()
	probe.assert_eq(1, 2)
	probe.assert_eq(1, "1")
	probe.assert_near(1.0, 1.5, 0.1)
	assert_eq(probe.failures.size(), 3, "probe should record three failures")
