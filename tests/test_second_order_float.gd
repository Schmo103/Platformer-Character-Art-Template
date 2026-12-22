extends GutTest


func test_settles_on_target() -> void:
	var spring: SecondOrderFloat = SecondOrderFloat.new(2.0, 1.0, 0.0)
	for step: int in 300:
		spring.update(1.0 / 60.0, 10.0)
	assert_almost_eq(spring.value, 10.0, 0.01)


func test_low_damping_overshoots() -> void:
	var spring: SecondOrderFloat = SecondOrderFloat.new(2.0, 0.2, 0.0)
	var highest: float = 0.0
	for step: int in 120:
		highest = maxf(highest, spring.update(1.0 / 60.0, 1.0))
	assert_gt(highest, 1.0)


func test_large_time_step_stays_stable() -> void:
	var spring: SecondOrderFloat = SecondOrderFloat.new(8.0, 0.5, 2.0)
	for step: int in 50:
		spring.update(0.25, 1.0)
	assert_lt(absf(spring.value), 10.0)
