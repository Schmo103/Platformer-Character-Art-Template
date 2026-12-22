extends GutTest


func test_curve_passes_through_corners() -> void:
	var corners: PackedVector2Array = [
		Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10)
	]
	var smooth: PackedVector2Array = ShapeSmoothing.smooth_closed(corners, 3)
	assert_eq(smooth.size(), 16)
	for index: int in corners.size():
		assert_almost_eq(smooth[index * 4], corners[index], Vector2(0.001, 0.001))


func test_zero_steps_returns_corners() -> void:
	var corners: PackedVector2Array = [Vector2(0, 0), Vector2(10, 0), Vector2(10, 10)]
	assert_eq(ShapeSmoothing.smooth_closed(corners, 0), corners)
