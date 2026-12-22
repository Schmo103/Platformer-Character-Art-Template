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
		cloth.step(1.0 / 60.0, target, Vector2(0, 900), capsules, [], air)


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


func test_joints_bend_little_past_the_limit() -> void:
	var grid: PackedVector2Array = _hanging_cloth().get_rest_grid()
	var cloth: VerletCloth = VerletCloth.new()
	cloth.max_bend = deg_to_rad(20.0)
	cloth.reset(grid, 3)
	# A sideways wind tries to fold the cloth flat. The limit is soft, so allow some give.
	_simulate(cloth, grid, [], 60, Vector2(-800, 0))
	var line: PackedVector2Array = cloth.get_column(1)
	var first: Vector2 = line[1] - line[0]
	assert_lt(absf(Vector2.DOWN.angle_to(first)), deg_to_rad(30.0))
	for row: int in range(2, line.size()):
		var bend: float = (line[row - 1] - line[row - 2]).angle_to(line[row] - line[row - 1])
		assert_lt(absf(bend), deg_to_rad(30.0))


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
	assert_gt(furthest, 11.0, "the knee pushed the hem ahead of it")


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
	cloth.step(0.5, grid, Vector2(0, 900), [], [])
	for index: int in cloth.points.size():
		assert_almost_eq(cloth.points[index], grid[index], Vector2.ONE * 2.0)


func test_a_limb_moves_cloth_without_throwing_it() -> void:
	var grid: PackedVector2Array = _hanging_cloth().get_rest_grid()
	var cloth: VerletCloth = VerletCloth.new()
	cloth.reset(grid, 3)
	var furthest: float = 0.0
	# A limb sweeps in from the left, stops and stays.
	for frame: int in 40:
		var x: float = minf(-12.0 + frame * 2.0, 6.0)
		var limb: VerletCloth.Capsule = VerletCloth.Capsule.new(
			Vector2(x, 5), Vector2(x, 40), 2.0, [1, 1, 1]
		)
		_simulate(cloth, grid, [limb], 1)
		furthest = maxf(furthest, cloth.points[9].x)
	assert_lt(furthest, 10.0, "the hem stays by the limb instead of flying off it")


func test_mirror_keeps_speed_relative_to_the_character() -> void:
	var grid: PackedVector2Array = _hanging_cloth().get_rest_grid()
	var cloth: VerletCloth = VerletCloth.new()
	cloth.drag = 0.2
	cloth.reset(grid, 3)
	# Let the cloth settle into moving along with a character at 120 px/s.
	for frame: int in 240:
		grid = Transform2D(0.0, Vector2(2, 0)) * grid
		cloth.step(1.0 / 60.0, grid, Vector2(0, 900), [], [], Vector2(120, 0))
	cloth.mirror(grid[1].x, 120.0)
	var flipped: PackedVector2Array = (
		Transform2D(Vector2.LEFT, Vector2.DOWN, Vector2(2.0 * grid[1].x, 0.0)) * grid
	)
	for frame: int in 5:
		flipped = Transform2D(0.0, Vector2(2, 0)) * flipped
		cloth.step(1.0 / 60.0, flipped, Vector2(0, 900), [], [], Vector2(120, 0))
	assert_almost_eq(cloth.points[10].x, flipped[10].x, 1.0, "turning around doesn't swing it")


func test_crossing_outline_is_filled_in_pieces() -> void:
	var bow_tie: PackedVector2Array = [
		Vector2(0, 0), Vector2(10, 10), Vector2(10, 0), Vector2(0, 10)
	]
	assert_eq(PartPainter.fillable_pieces(bow_tie).size(), 2)


func test_thighs_never_cut_through_the_edges_of_a_running_coat() -> void:
	var character: ProceduralCharacter2D = ProceduralCharacter2D.new()
	character.auto_animate = false
	character.definition = load("res://characters/wanderer.tres")
	character.ground_probe_override = func(from: Vector2, _to: Vector2, _mask: int) -> Dictionary:
		return {&"position": Vector2(from.x, 0), &"normal": Vector2.UP}
	add_child_autofree(character)
	var coats: Array[Node] = character.get_rig_root().find_children("*", "Node2D", true, false).filter(
		func(node: Node) -> bool: return node is ClothPartRenderer
	)
	var coat: ClothPartRenderer = coats[0]
	character.motion.velocity = Vector2(280, 0)
	var cuts: int = 0
	for frame: int in 120:
		character.position.x += 280.0 / 60.0
		character.animate(1.0 / 60.0)
		for column: int in [0, coat.get_columns() - 1]:
			var edge: PackedVector2Array = []
			for index: int in range(column, coat.get_points().size(), coat.get_columns()):
				edge.append(coat.global_transform * coat.get_points()[index])
			cuts += _count_cuts(edge, character)
	assert_eq(cuts, 0)


func _count_cuts(edge: PackedVector2Array, character: ProceduralCharacter2D) -> int:
	var cuts: int = 0
	for bone_name: StringName in [&"thigh_back", &"thigh_front"]:
		var bone: Node2D = character.get_bone(bone_name)
		var tip: Vector2 = bone.global_transform * character.definition.rig.find_bone(bone_name).tip
		for row: int in range(1, edge.size()):
			var cut: Variant = Geometry2D.segment_intersects_segment(
				edge[row - 1], edge[row], bone.global_position, tip
			)
			cuts += 0 if cut == null else 1
	return cuts
