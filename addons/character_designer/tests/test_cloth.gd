extends GutTest


func _hanging_cloth() -> ClothPart:
	var cloth: ClothPart = ClothPart.new()
	cloth.pin_start = Vector2(-2, 0)
	cloth.pin_end = Vector2(2, 0)
	cloth.hang_direction = Vector2.DOWN
	cloth.length = 30.0
	cloth.hem_width = 2.0
	cloth.columns = 3
	cloth.rows = 4
	return cloth


func _simulate(
	cloth: VerletCloth,
	target: PackedVector2Array,
	capsules: Array[VerletCloth.Capsule],
	frames: int,
	air: Vector2 = Vector2.ZERO
) -> void:
	for _frame: int in frames:
		cloth.step(1.0 / 60.0, target, Vector2(0, 900), capsules, NAN, air)


func test_rest_grid_hangs_and_flares() -> void:
	var grid: PackedVector2Array = _hanging_cloth().get_rest_grid()
	assert_eq(grid.size(), 12)
	assert_eq(grid[0], Vector2(-2, 0))
	assert_eq(grid[2], Vector2(2, 0))
	assert_eq(grid[9], Vector2(-4, 30))
	assert_eq(grid[11], Vector2(4, 30))


func test_pinned_row_follows_the_target() -> void:
	var grid: PackedVector2Array = _hanging_cloth().get_rest_grid()
	var cloth: VerletCloth = VerletCloth.new()
	cloth.reset(grid, 3)
	var moved: PackedVector2Array = Transform2D(0.0, Vector2(10, 0)) * grid
	_simulate(cloth, moved, [], 1)
	assert_eq(cloth.points[0], moved[0])
	assert_eq(cloth.points[2], moved[2])


func test_columns_keep_their_length_under_gravity() -> void:
	var grid: PackedVector2Array = _hanging_cloth().get_rest_grid()
	var cloth: VerletCloth = VerletCloth.new()
	cloth.reset(grid, 3)
	var rest: VerletCloth = VerletCloth.new()
	rest.reset(grid, 3)
	_simulate(cloth, grid, [], 120)
	for column: int in 3:
		assert_almost_eq(
			_length_of(cloth.get_column(column)), _length_of(rest.get_column(column)), 0.01
		)
	assert_between(cloth.points[10].y, 28.0, 31.0)


func _length_of(line: PackedVector2Array) -> float:
	var total: float = 0.0
	for index: int in range(1, line.size()):
		total += line[index].distance_to(line[index - 1])
	return total


func test_air_blows_the_cloth_back() -> void:
	var grid: PackedVector2Array = _hanging_cloth().get_rest_grid()
	var cloth: VerletCloth = VerletCloth.new()
	cloth.reset(grid, 3)
	_simulate(cloth, grid, [], 120, Vector2(-600, 0))
	assert_lt(cloth.points[10].x, -10.0)


func test_columns_stay_on_their_side_of_a_limb() -> void:
	var grid: PackedVector2Array = _hanging_cloth().get_rest_grid()
	var cloth: VerletCloth = VerletCloth.new()
	cloth.reset(grid, 3)
	var sides: PackedInt32Array = []
	for column: int in 3:
		sides.append(
			VerletCloth.side_of(
				cloth.get_column(column).slice(1), Vector2(8, 5), Vector2(8, 40), 2.0
			)
		)
	assert_eq(sides, PackedInt32Array([-1, -1, -1]), "every column hangs left of the limb")
	# The limb sweeps in from the right, through where the cloth hung.
	for frame: int in 30:
		var x: float = 8.0 - frame * 0.4
		var capsule: VerletCloth.Capsule = VerletCloth.Capsule.new(
			Vector2(x, 5), Vector2(x, 40), 2.0, sides
		)
		_simulate(cloth, grid, [capsule], 1)
		for row: int in range(1, 4):
			assert_lt(cloth.points[row * 3 + 2].x, x - 1.9, "the right edge stays left of the limb")


func test_columns_over_a_limb_are_left_free() -> void:
	var line: PackedVector2Array = [Vector2(0, 10), Vector2(1, 20)]
	assert_eq(VerletCloth.side_of(line, Vector2(0, 0), Vector2(0, 30), 2.0), 0)
	assert_eq(VerletCloth.side_of(line, Vector2(-6, 0), Vector2(-6, 30), 2.0), 1)


func test_joints_bend_no_further_than_the_limit() -> void:
	var grid: PackedVector2Array = _hanging_cloth().get_rest_grid()
	var cloth: VerletCloth = VerletCloth.new()
	cloth.max_bend = deg_to_rad(20.0)
	cloth.reset(grid, 3)
	# A hard sideways wind tries to fold the cloth flat.
	_simulate(cloth, grid, [], 60, Vector2(-3000, 0))
	var line: PackedVector2Array = cloth.get_column(1)
	var first: Vector2 = line[1] - line[0]
	assert_lt(absf(Vector2.DOWN.angle_to(first)), deg_to_rad(20.5))
	for row: int in range(2, line.size()):
		var bend: float = (line[row - 1] - line[row - 2]).angle_to(line[row] - line[row - 1])
		assert_lt(absf(bend), deg_to_rad(20.5))


func test_wrapping_cloth_splits_at_the_front_share() -> void:
	var cloth: ClothPart = _hanging_cloth()
	cloth.columns = 5
	assert_eq(cloth.get_wrap_column(), 0, "no wrap by default")
	cloth.front_share = 0.5
	assert_eq(cloth.get_wrap_column(), 2)
	cloth.front_share = 1.0
	assert_eq(cloth.get_wrap_column(), 4)


func test_mirror_flips_around_an_axis() -> void:
	var cloth: VerletCloth = VerletCloth.new()
	cloth.reset(_hanging_cloth().get_rest_grid(), 3)
	cloth.mirror(10.0)
	assert_eq(cloth.points[0], Vector2(22, 0))


func test_bend_weights_favor_the_nearest_bone() -> void:
	var near: PackedFloat32Array = BendPartRenderer.blend_weights([1.0, 20.0], 4.0)
	assert_gt(near[0], 0.98)
	var joint: PackedFloat32Array = BendPartRenderer.blend_weights([3.0, 3.0], 4.0)
	assert_almost_eq(joint[0], 0.5, 0.001)
	assert_almost_eq(joint[0] + joint[1], 1.0, 0.001)


func test_fitted_rows_follow_the_bone() -> void:
	var grid: PackedVector2Array = _hanging_cloth().get_rest_grid()
	var cloth: VerletCloth = VerletCloth.new()
	cloth.pinned_rows = 2
	cloth.reset(grid, 3)
	var moved: PackedVector2Array = Transform2D(0.5, Vector2(10, 0)) * grid
	_simulate(cloth, moved, [], 5, Vector2(-600, 0))
	for index: int in 6:
		assert_almost_eq(cloth.points[index], moved[index], Vector2.ONE * 0.001)
	assert_ne(cloth.points[9], moved[9], "the rows below still swing")


func test_a_raised_limb_pushes_cloth_ahead_without_flinging_it() -> void:
	var grid: PackedVector2Array = _hanging_cloth().get_rest_grid()
	var cloth: VerletCloth = VerletCloth.new()
	cloth.reset(grid, 3)
	var sides: PackedInt32Array = [1, 1, 1]
	# A thigh behind the cloth swings up from hanging down to pointing straight ahead.
	var highest: float = INF
	var furthest: float = -INF
	for frame: int in 30:
		var angle: float = lerpf(0.0, PI / 2.0, frame / 29.0)
		var knee: Vector2 = Vector2(-6, 2) + Vector2(sin(angle), cos(angle)) * 20.0
		var thigh: VerletCloth.Capsule = VerletCloth.Capsule.new(Vector2(-6, 2), knee, 3.0, sides)
		_simulate(cloth, grid, [thigh], 1)
		for index: int in range(3, cloth.points.size()):
			highest = minf(highest, cloth.points[index].y)
		furthest = maxf(furthest, cloth.points[cloth.points.size() - 1].x)
	assert_gt(highest, -1.0, "the cloth hangs over the limb, it isn't thrown above it")
	assert_gt(furthest, 17.0, "the knee pushed the hem ahead of it")


func test_bends_past_half_a_turn_do_not_flip_sides() -> void:
	var grid: PackedVector2Array = _hanging_cloth().get_rest_grid()
	var cloth: VerletCloth = VerletCloth.new()
	cloth.max_bend = deg_to_rad(60.0)
	cloth.reset(grid, 3)
	_simulate(cloth, grid, [], 30, Vector2(-3000, 0))
	var swept: float = cloth.points[10].x
	assert_lt(swept, -5.0, "the wind swept the hem back")
	# Yank the hem far forward past the joint above, as a limb hit could.
	cloth.points[10] += Vector2(30, -25)
	_simulate(cloth, grid, [], 1, Vector2(-3000, 0))
	assert_lt(cloth.points[10].x, cloth.points[7].x, "the joint stays bent the same way")


func test_a_long_hitch_is_split_into_steady_steps() -> void:
	var grid: PackedVector2Array = _hanging_cloth().get_rest_grid()
	var cloth: VerletCloth = VerletCloth.new()
	cloth.reset(grid, 3)
	cloth.step(0.5, grid, Vector2(0, 900), [], NAN)
	for index: int in cloth.points.size():
		assert_almost_eq(cloth.points[index], grid[index], Vector2.ONE * 2.0)
