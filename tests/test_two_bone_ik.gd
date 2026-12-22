extends GutTest


func test_joint_keeps_both_segment_lengths() -> void:
	var root: Vector2 = Vector2.ZERO
	var target: Vector2 = Vector2(5.0, 30.0)
	var joint: Vector2 = TwoBoneIK.solve_joint(root, target, 20.0, 20.0, Vector2.RIGHT)
	assert_almost_eq(joint.distance_to(root), 20.0, 0.01)
	assert_almost_eq(joint.distance_to(target), 20.0, 0.01)


func test_joint_bends_toward_requested_side() -> void:
	var forward: Vector2 = TwoBoneIK.solve_joint(
		Vector2.ZERO, Vector2(0, 30), 20, 20, Vector2.RIGHT
	)
	var backward: Vector2 = TwoBoneIK.solve_joint(
		Vector2.ZERO, Vector2(0, 30), 20, 20, Vector2.LEFT
	)
	assert_gt(forward.x, 0.0)
	assert_lt(backward.x, 0.0)


func test_unreachable_target_straightens_chain() -> void:
	var joint: Vector2 = TwoBoneIK.solve_joint(Vector2.ZERO, Vector2(0, 100), 20, 20, Vector2.RIGHT)
	assert_almost_eq(joint.x, 0.0, 0.5)
	assert_almost_eq(joint.y, 20.0, 0.5)


func test_joints_never_pass_their_limits_or_jump_between_them() -> void:
	var before: float = LegJoints.within(LegJoints.ANKLE, -PI)
	for step: int in range(1, 361):
		var angle: float = LegJoints.within(LegJoints.ANKLE, -PI + deg_to_rad(step))
		assert_between(angle, LegJoints.ANKLE.x - 0.001, LegJoints.ANKLE.y + 0.001)
		assert_lt(absf(angle - before), deg_to_rad(4.0))
		before = angle
