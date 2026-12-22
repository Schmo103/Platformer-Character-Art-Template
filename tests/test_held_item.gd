extends GutTest


func test_angles_point_down_and_forward() -> void:
	assert_almost_eq(HeldItemLayer.direction_at(0.0), Vector2.DOWN, Vector2.ONE * 0.001)
	assert_almost_eq(HeldItemLayer.direction_at(PI / 2.0), Vector2.RIGHT, Vector2.ONE * 0.001)


func test_the_tip_is_kept_off_the_ground() -> void:
	var grip: Vector2 = Vector2(0, -30)
	var lifted: Vector2 = HeldItemLayer.keep_off_ground(
		Vector2(0.2, 1.0).normalized(), grip, 40.0, 5.0
	)
	assert_almost_eq((grip + lifted * 40.0).y, -5.0, 0.001)
	assert_gt(lifted.x, 0.0, "it lifts toward the side it leaned to")
	var high: Vector2 = HeldItemLayer.keep_off_ground(Vector2.RIGHT, grip, 40.0, 5.0)
	assert_eq(high, Vector2.RIGHT, "an item already clear is left alone")


func _rig() -> RigDefinition:
	var rig: RigDefinition = RigDefinition.new()
	var root: BoneDefinition = BoneDefinition.new()
	root.name = &"root"
	var arm: BoneDefinition = BoneDefinition.new()
	arm.name = &"arm"
	arm.parent_name = &"root"
	arm.rest_position = Vector2(0, -60)
	arm.tip = Vector2(0, 20)
	var item: BoneDefinition = BoneDefinition.new()
	item.name = &"held_item"
	item.parent_name = &"arm"
	item.rest_position = Vector2(0, 20)
	item.tip = Vector2(0, 30)
	rig.bones = [root, arm, item]
	return rig


func _item_angle(context: MotionContext, pose: Pose) -> float:
	var item: Transform2D = (
		RigKinematics.global_transforms(context.bones_parent_first, pose)[&"held_item"]
	)
	var direction: Vector2 = item.basis_xform(Vector2(0, 30))
	return atan2(direction.x, direction.y)


func test_the_item_keeps_its_own_angle_as_the_arm_swings() -> void:
	var layer: HeldItemLayer = HeldItemLayer.new()
	layer.follow_arm = 0.0
	layer.damping = 1.0
	var context: MotionContext = MotionContext.new()
	context.rig = _rig()
	context.bones_parent_first = context.rig.bones_parent_first()
	context.delta = 1.0 / 60.0
	var state: RefCounted = layer.create_state()
	var pose: Pose = Pose.new()
	var lowest: float = INF
	var highest: float = -INF
	var total: float = 0.0
	for frame: int in 300:
		pose.reset()
		# The arm swings back and forth by 70 degrees each way, like a walk.
		pose.add_rotation(&"arm", sin(frame * TAU / 60.0) * 1.2)
		layer.apply(pose, context, state)
		if frame >= 240:
			var angle: float = _item_angle(context, pose)
			lowest = minf(lowest, angle)
			highest = maxf(highest, angle)
			total += angle
	assert_almost_eq(total / 60.0, layer.idle_angle, deg_to_rad(10.0), "it hangs at its angle")
	assert_lt(highest - lowest, 1.2, "it sways far less than the arm")


func test_the_item_points_forward_whatever_the_body_does() -> void:
	var layer: HeldItemLayer = HeldItemLayer.new()
	var context: MotionContext = MotionContext.new()
	context.rig = _rig()
	context.bones_parent_first = context.rig.bones_parent_first()
	context.delta = 1.0 / 60.0
	var state: RefCounted = layer.create_state()
	var pose: Pose = Pose.new()
	var motion_set: MotionSet = MotionSet.new()
	var backward: int = 0
	for frame: int in 300:
		# Runs one way, turns, jumps and stops.
		var speed: float = 0.0 if frame > 240 else (220.0 if frame < 120 else -220.0)
		var in_air: bool = frame > 170 and frame < 210
		context.input.set_state(
			Vector2(speed, (frame - 190) * 25.0 if in_air else 0.0), not in_air, Vector2.UP
		)
		context.update(motion_set, context.delta, 1.0, Transform2D.IDENTITY)
		pose.reset()
		layer.apply(pose, context, state)
		if _item_angle(context, pose) <= 0.0:
			backward += 1
	assert_eq(backward, 0, "the tip never points behind")


func test_a_held_weapon_is_drawn_in_front_of_the_clothes() -> void:
	for path: String in ["res://characters/wanderer.tres", "res://characters/sellsword.tres"]:
		var definition: CharacterDefinition = load(path)
		var weapon: int = 100
		var clothes: int = -100
		var hand: int = 100
		for part: BodyPart in definition.parts:
			match part.bone_name:
				&"held_item":
					weapon = mini(weapon, part.z_index)
				&"forearm_front":
					hand = mini(hand, part.z_index)
				&"spine", &"head":
					clothes = maxi(clothes, part.z_index)
		assert_gt(weapon, clothes, "the weapon is in front of the clothes: " + path)
		assert_gt(hand, weapon, "the hand closes over the grip: " + path)
