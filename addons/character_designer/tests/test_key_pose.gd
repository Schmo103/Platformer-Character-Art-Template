extends GutTest


func _make_key_pose() -> KeyPose:
	var key_pose: KeyPose = KeyPose.new()
	key_pose.bone_rotations = {&"arm": 90.0}
	key_pose.foot_offsets = {&"foot": Vector2(4, -10)}
	return key_pose


func test_rotations_are_degrees_scaled_by_amount() -> void:
	var pose: Pose = Pose.new()
	_make_key_pose().apply_to(pose, 0.5)
	assert_almost_eq(pose.get_rotation(&"arm"), deg_to_rad(45.0), 0.0001)


func test_foot_offsets_move_existing_targets() -> void:
	var pose: Pose = Pose.new()
	pose.set_foot_target(&"foot", Vector2(1, 0), 2.0)
	_make_key_pose().apply_to(pose, 1.0)
	assert_almost_eq(pose.foot_targets[&"foot"].ground_point.x, 5.0, 0.0001)
	assert_almost_eq(pose.foot_targets[&"foot"].lift, 12.0, 0.0001)


func test_zero_amount_changes_nothing() -> void:
	var pose: Pose = Pose.new()
	_make_key_pose().apply_to(pose, 0.0)
	assert_eq(pose.rotations.size(), 0)


func test_reset_clears_body_scale() -> void:
	var pose: Pose = Pose.new()
	pose.body_scale = Vector2(2, 2)
	pose.reset()
	assert_eq(pose.body_scale, Vector2.ONE)
