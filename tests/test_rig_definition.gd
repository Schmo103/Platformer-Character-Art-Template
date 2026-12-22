extends GutTest


func _bone(bone_name: StringName, parent: StringName, position: Vector2) -> BoneDefinition:
	var bone: BoneDefinition = BoneDefinition.new()
	bone.name = bone_name
	bone.parent_name = parent
	bone.rest_position = position
	return bone


func _rig(bones: Array[BoneDefinition]) -> RigDefinition:
	var rig: RigDefinition = RigDefinition.new()
	rig.bones = bones
	return rig


func test_valid_rig_has_no_problems() -> void:
	var rig: RigDefinition = _rig(
		[_bone(&"root", &"", Vector2.ZERO), _bone(&"arm", &"root", Vector2.ONE)]
	)
	assert_eq(rig.validate().size(), 0)


func test_duplicate_and_unknown_parent_are_reported() -> void:
	var rig: RigDefinition = _rig(
		[
			_bone(&"root", &"", Vector2.ZERO),
			_bone(&"root", &"", Vector2.ZERO),
			_bone(&"arm", &"x", Vector2.ZERO)
		]
	)
	assert_eq(rig.validate().size(), 2)


func test_loop_is_reported() -> void:
	var rig: RigDefinition = _rig(
		[
			_bone(&"root", &"", Vector2.ZERO),
			_bone(&"a", &"b", Vector2.ZERO),
			_bone(&"b", &"a", Vector2.ZERO)
		]
	)
	assert_eq(rig.validate().size(), 1)


func test_parents_come_first() -> void:
	var rig: RigDefinition = _rig(
		[
			_bone(&"hand", &"arm", Vector2.ZERO),
			_bone(&"arm", &"root", Vector2.ZERO),
			_bone(&"root", &"", Vector2.ZERO)
		]
	)
	var names: Array[StringName] = []
	for bone: BoneDefinition in rig.bones_parent_first():
		names.append(bone.name)
	assert_eq(names, [&"root", &"arm", &"hand"] as Array[StringName])


func test_kinematics_chains_parent_rotation() -> void:
	var rig: RigDefinition = _rig(
		[_bone(&"root", &"", Vector2.ZERO), _bone(&"tip", &"root", Vector2(10, 0))]
	)
	var pose: Pose = Pose.new()
	pose.add_rotation(&"root", PI / 2.0)
	var transforms: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		rig.bones_parent_first(), pose
	)
	assert_almost_eq(transforms[&"tip"].origin, Vector2(0, 10), Vector2(0.001, 0.001))
