extends GutTest


func test_chain_keeps_segment_lengths() -> void:
	var chain: VerletChain = VerletChain.new()
	var rest: PackedVector2Array = [Vector2(0, 0), Vector2(10, 0), Vector2(20, 0)]
	chain.reset(rest)
	for step: int in 60:
		chain.step(1.0 / 60.0, Vector2(step, 0), rest, Vector2(0, 900), 0.05, 0.0)
	assert_almost_eq(chain.points[0].distance_to(chain.points[1]), 10.0, 0.01)
	assert_almost_eq(chain.points[1].distance_to(chain.points[2]), 10.0, 0.01)


func test_chain_hangs_under_gravity() -> void:
	var chain: VerletChain = VerletChain.new()
	var rest: PackedVector2Array = [Vector2(0, 0), Vector2(10, 0), Vector2(20, 0)]
	chain.reset(rest)
	for step: int in 600:
		chain.step(1.0 / 60.0, Vector2.ZERO, rest, Vector2(0, 900), 0.1, 0.0)
	assert_almost_eq(chain.points[2].x, 0.0, 0.5)
	assert_almost_eq(chain.points[2].y, 20.0, 0.5)


func test_vector_spring_settles_on_target() -> void:
	var spring: SecondOrderVector2 = SecondOrderVector2.new(3.0, 1.0, 0.0)
	for step: int in 300:
		spring.update(1.0 / 60.0, Vector2(5, -5))
	assert_almost_eq(spring.value, Vector2(5, -5), Vector2(0.01, 0.01))


func test_aim_bone_points_tip_along_direction() -> void:
	var bone: BoneDefinition = BoneDefinition.new()
	bone.name = &"arm"
	var rig: RigDefinition = RigDefinition.new()
	rig.bones = [bone]
	var pose: Pose = Pose.new()
	RigKinematics.aim_bone(rig, pose, &"arm", Vector2(10, 0), Vector2(0, 1), PI, 1.0)
	assert_almost_eq(pose.get_rotation(&"arm"), PI / 2.0, 0.0001)


func test_aim_bone_respects_max_angle() -> void:
	var bone: BoneDefinition = BoneDefinition.new()
	bone.name = &"arm"
	var rig: RigDefinition = RigDefinition.new()
	rig.bones = [bone]
	var pose: Pose = Pose.new()
	RigKinematics.aim_bone(rig, pose, &"arm", Vector2(10, 0), Vector2(0, 1), 0.5, 1.0)
	assert_almost_eq(pose.get_rotation(&"arm"), 0.5, 0.0001)
