extends GutTest
## Landing must not make parts jump in a single frame.

const STEP: float = 1.0 / 60.0


func _context(on_floor: bool, vertical_speed: float, air: float) -> MotionContext:
	var context: MotionContext = MotionContext.new()
	context.delta = STEP
	context.input.on_floor = on_floor
	context.input.velocity = Vector2(0.0, vertical_speed)
	context.rig_velocity = Vector2(0.0, vertical_speed)
	context.air_amount = air
	return context


func test_fall_pose_fades_out_after_landing() -> void:
	var fall: KeyPose = KeyPose.new()
	fall.bone_rotations = {&"spine": 20.0}
	var layer: AirPoseLayer = AirPoseLayer.new()
	layer.fall_pose = fall
	var state: RefCounted = layer.create_state()

	var airborne: Pose = Pose.new()
	layer.apply(airborne, _context(false, 600.0, 1.0), state)
	var landed: Pose = Pose.new()
	layer.apply(landed, _context(true, 0.0, 0.8), state)

	assert_almost_eq(airborne.get_rotation(&"spine"), deg_to_rad(20.0), 0.001)
	assert_almost_eq(landed.get_rotation(&"spine"), deg_to_rad(20.0) * 0.8, 0.001)


func test_landing_squash_builds_over_frames() -> void:
	var layer: SquashStretchLayer = SquashStretchLayer.new()
	var state: RefCounted = layer.create_state()
	var context: MotionContext = _context(true, 0.0, 0.0)
	context.input.just_landed = true
	context.input.impact_speed = layer.squash_speed * 2.0

	var heights: Array[float] = []
	for frame: int in 30:
		var pose: Pose = Pose.new()
		layer.apply(pose, context, state)
		context.input.just_landed = false
		heights.append(pose.body_scale.y)

	var lowest: float = heights.min()
	assert_gt(heights[0], lowest + 0.01, "the deepest squash comes after the first frame")
	assert_almost_eq(lowest, 1.0 - layer.max_squash, layer.max_squash * 0.15)
