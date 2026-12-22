class_name BodyGround
extends RefCounted
## Keeps the finished pose out of the ground and lets a body that has gone down rest on it.
##
## The torso and head are as thick as they are drawn, so they lie on the ground whatever the
## character wears. Arms, legs and the weapon give way: a limb that would go into the ground
## turns at its joint until it lies on it. See [LegGround] for the legs.

## Bends of a limb by less than this, in character pixels, are left alone.
const TOLERANCE: float = 0.4
## How deep a resting body sinks in, in character pixels. Drawn edges are a little soft.
const SINK: float = 1.2
## A body turned this far lies on the ground instead of standing on it.
const TIPPED_OVER: float = deg_to_rad(50.0)
## How far a limb leans to one side before it gives way to that side.
const LEAN: float = 0.2
## Steps of looking for the smallest turn that brings a limb out of the ground.
const SEARCH_STEPS: int = 9
## The slope a wall has to have, as the part of its normal that points sideways.
const WALL_NORMAL: float = 0.9
## Share of an upper arm or thigh that is too close to the trunk to give way.
const TRUNK_SHARE: float = 0.35
## A weapon that points down more steeply than this swings past in front of the ground and is
## seen shorter, instead of being turned out of it. Fully from the second value on. These are
## the downward part of its direction.
const STEEP: float = 0.5
const STEEPEST: float = 0.85
## Shortest a weapon is seen because of that.
const SHORTEST_ITEM: float = 0.3


## A row of bones that hang on one another, such as upper arm and forearm.
class Limb:
	extends RefCounted
	var bones: Array[StringName] = []
	## The end of each bone, in its own space.
	var ends: PackedVector2Array = []
	## Half the thickness at each end. Joints are round, so it counts whichever way they point.
	var radii: PackedFloat32Array = []
	## The side each bone gives way to, 1 for the front and -1 for the back.
	var sides: PackedFloat32Array = []


## The ground as it was seen for this frame.
var profile: GroundProfile = GroundProfile.new()

var _hips: StringName
## The outline of each bone of the trunk, in the bone's space.
var _outlines: Dictionary[StringName, PackedVector2Array] = {}
var _legs: Array[LegGround] = []
var _near_arm: Limb
var _far_arm: Limb
var _item: Limb
## How far the head of the weapon, such as an axe blade, reaches to either side: against its
## own x (or y, for one drawn lying down) and along it.
var _item_sides: Vector2 = Vector2.ZERO
var _mask: int = 1


## Measures the body of [param definition]. [param layer] tells which bones are which.
func setup(definition: CharacterDefinition, layer: ActionLayer, mask: int) -> void:
	_mask = mask
	_hips = layer.hips_bone
	var rig: RigDefinition = definition.rig
	var rest: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		rig.bones_parent_first(), null
	)
	var thighs: Array[StringName] = []
	for foot: StringName in [layer.near_foot, layer.far_foot]:
		var leg: Limb = _create_limb(definition, rest, foot, 3)
		if leg != null:
			# The foot bone is as high above the sole as it is when standing.
			var standing: Transform2D = rest[foot]
			var toes: Vector2 = leg.ends[2]
			var rooms: Vector3 = Vector3(
				maxf(leg.radii[0] - SINK, 0.0),
				maxf(-standing.origin.y, 0.0),
				maxf(-(standing * toes).y, 0.0)
			)
			_legs.append(LegGround.new(leg.bones, toes, rooms))
			thighs.append(leg.bones[0])
	_near_arm = _create_limb(definition, rest, layer.near_forearm, 2)
	_far_arm = _create_limb(definition, rest, layer.far_forearm, 2)
	_item = _create_limb(definition, rest, layer.item_bone, 1)
	if _item != null and _item.ends[0].length() < 1.0:
		_item = null
	if _item != null:
		_item.ends[0] = _drawn_end(definition, layer.item_bone, _item.ends[0])
		_measure_item_head(definition, layer.item_bone)
	for bone_name: StringName in [layer.hips_bone, layer.spine_bone, layer.head_bone]:
		_add_outline(definition, bone_name, INF)
	for thigh: StringName in thighs:
		_add_outline(definition, thigh, TRUNK_SHARE)
	for arm: Limb in [_near_arm, _far_arm]:
		if arm != null:
			_add_outline(definition, arm.bones[0], TRUNK_SHARE)


## Measures what is drawn on [param bone_name], from its joint up to [param share] of its
## length.
func _add_outline(definition: CharacterDefinition, bone_name: StringName, share: float) -> void:
	var bone: BoneDefinition = definition.rig.find_bone(bone_name)
	var outline: PackedVector2Array = []
	for part: BodyPart in definition.parts:
		if part.bone_name != bone_name:
			continue
		var to_bone: Transform2D = Transform2D(part.rotation, part.offset)
		if part is ClothPart:
			# Only the rows that are fixed to the body.
			var cloth: ClothPart = part as ClothPart
			var fixed: int = maxi(cloth.fitted_rows, 1) * cloth.columns
			outline.append_array(to_bone * cloth.get_rest_grid().slice(0, fixed))
		elif part is ShapePart and not (part is BendPart and share == INF):
			var shape: ShapePart = part as ShapePart
			outline.append_array(
				to_bone * ShapeSmoothing.smooth_closed(shape.points, shape.smoothing)
			)
	var near: PackedVector2Array = []
	for point: Vector2 in outline:
		if share == INF or point.dot(bone.tip) <= share * bone.tip.length_squared():
			near.append(point)
	if near.size() > 2:
		_outlines[bone_name] = Geometry2D.convex_hull(near)


## Returns how far the drawing on [param bone_name] goes in the direction of [param tip].
func _drawn_end(definition: CharacterDefinition, bone_name: StringName, tip: Vector2) -> Vector2:
	var way: Vector2 = tip.normalized()
	var length: float = tip.length()
	for part: BodyPart in definition.parts:
		if part is ShapePart and part.bone_name == bone_name:
			for point: Vector2 in (
				Transform2D(part.rotation, part.offset) * (part as ShapePart).points
			):
				length = maxf(length, point.dot(way))
	return way * length


func _create_limb(
	definition: CharacterDefinition,
	rest: Dictionary[StringName, Transform2D],
	last: StringName,
	count: int
) -> Limb:
	var limb: Limb = Limb.new()
	var bone: BoneDefinition = definition.rig.find_bone(last)
	var end: Vector2 = bone.tip if bone != null else Vector2.ZERO
	while bone != null and limb.bones.size() < count:
		limb.bones.insert(0, bone.name)
		limb.ends.insert(0, end)
		limb.radii.insert(0, _measure_radius(definition, rest, bone, end))
		limb.sides.append(1.0)
		end = bone.rest_position
		bone = definition.rig.find_bone(bone.parent_name)
	return limb if limb.bones.size() == count else null


## Returns half the usual thickness of what is drawn along [param bone].
func _measure_radius(
	definition: CharacterDefinition,
	_rest: Dictionary[StringName, Transform2D],
	bone: BoneDefinition,
	end: Vector2
) -> float:
	var sum: float = 0.0
	var count: int = 0
	for part: BodyPart in definition.parts:
		if not part is ShapePart or part.bone_name != bone.name:
			continue
		var to_bone: Transform2D = Transform2D(part.rotation, part.offset)
		for point: Vector2 in (part as ShapePart).points:
			var spot: Vector2 = to_bone * point
			# Only what is beside the bone; a sleeve goes on past the elbow.
			var along: float = spot.dot(end) / maxf(end.length_squared(), 0.01)
			if along >= 0.0 and along <= 1.0:
				sum += absf(spot.cross(end.normalized()))
				count += 1
	return sum / count if count > 0 else 2.0


## Moves [param pose] out of the ground, after every layer has run and the spin is on it.
func apply(pose: Pose, context: MotionContext) -> void:
	profile.look(context, _mask)
	var tipped: float = smoothstep(0.0, TIPPED_OVER, absf(wrapf(pose.spin, -PI, PI)))
	if tipped > 0.0:
		_keep_out_of_walls(pose, context, tipped)
	if not profile.has_ground():
		return
	_rest_trunk(pose, context, tipped)
	var clip: ActionClip = context.action.clip
	for leg: LegGround in _legs:
		leg.clear(pose, context, profile)
	var moved: bool = false
	if clip == null or not clip.handholds:
		_clear(_far_arm, pose, context)
		moved = _clear(_near_arm, pose, context)
	if _item == null:
		return
	_face_item_down(pose, context)
	_shorten_item(pose, context)
	moved = _clear(_item, pose, context) or moved
	if moved and tipped <= 0.0:
		_hold_again(pose, context)


func _measure_item_head(definition: CharacterDefinition, bone_name: StringName) -> void:
	var way: Vector2 = _item.ends[0].normalized()
	for part: BodyPart in definition.parts:
		if not part is ShapePart or part.bone_name != bone_name:
			continue
		for point: Vector2 in Transform2D(part.rotation, part.offset) * (part as ShapePart).points:
			if point.dot(way) > _item.ends[0].length() * 0.5:
				var across: float = point.dot(_across_item())
				_item_sides = _item_sides.max(Vector2(-across, across))


func _across_item() -> Vector2:
	var end: Vector2 = _item.ends[0]
	return Vector2.RIGHT if absf(end.y) >= absf(end.x) else Vector2.DOWN


## Turns a lying body along the ground and puts it down on it. A body that stands is only
## lifted, if it is in the ground.
func _rest_trunk(pose: Pose, context: MotionContext, tipped: float) -> void:
	var points: PackedVector2Array = _trunk_points(pose, context)
	if points.is_empty():
		return
	var down: float = tipped * (1.0 - context.air_amount)
	if down > 0.0:
		var back: float = INF
		var front: float = -INF
		for point: Vector2 in points:
			back = minf(back, point.x)
			front = maxf(front, point.x)
		var turn: float = (profile.slope_between(back, front) - pose.ground_tilt) * down
		var middle: Vector2 = pose.spin_center.rotated(pose.ground_tilt)
		pose.turn_around(context.bones_parent_first, middle, turn)
		points = _trunk_points(pose, context)
	var room: float = INF
	for point: Vector2 in points:
		room = minf(room, profile.height_at(point.x) - point.y)
	if room == INF:
		return
	room += SINK
	pose.move(context.bones_parent_first, Vector2(0.0, room if room < 0.0 else room * down))


func _trunk_points(pose: Pose, context: MotionContext) -> PackedVector2Array:
	var points: PackedVector2Array = []
	var bones: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		context.bones_parent_first, pose
	)
	for bone_name: StringName in _outlines:
		points.append_array(bones[bone_name] * _outlines[bone_name])
	return points


## Slides a lying body away from a wall it would reach into.
func _keep_out_of_walls(pose: Pose, context: MotionContext, tipped: float) -> void:
	if not context.ground_probe.is_valid():
		return
	var back: float = 0.0
	var front: float = 0.0
	for point: Vector2 in _trunk_points(pose, context):
		back = minf(back, point.x)
		front = maxf(front, point.x)
	var shift: float = 0.0
	for reach: float in [back, front]:
		var height: float = -0.25 * context.leg_length
		var hit: Dictionary = context.ground_probe.call(
			context.rig_to_world * Vector2(0.0, height),
			context.rig_to_world * Vector2(reach, height),
			_mask
		)
		if not hit.is_empty() and absf((hit["normal"] as Vector2).x) > WALL_NORMAL:
			shift += (
				(context.rig_to_world.affine_inverse() * (hit["position"] as Vector2)).x - reach
			)
	pose.move(context.bones_parent_first, Vector2(shift * tipped, 0.0))


## Works out how thick the weapon is on the side that is turned to the ground.
func _face_item_down(pose: Pose, context: MotionContext) -> void:
	var bone_name: StringName = _item.bones[0]
	var item: Transform2D = (
		RigKinematics.global_transforms(context.bones_parent_first, pose)[bone_name]
	)
	var across: Vector2 = item.basis_xform(_across_item() * pose.get_scale(bone_name))
	var below: float = _item_sides.y if across.y > 0.0 else _item_sides.x
	_item.radii[0] = below * across.length()


## A weapon that swings low past the body would go through the ground. Its tip comes toward
## the viewer instead, so that it is seen shorter.
func _shorten_item(pose: Pose, context: MotionContext) -> void:
	var bone_name: StringName = _item.bones[0]
	var item: Transform2D = (
		RigKinematics.global_transforms(context.bones_parent_first, pose)[bone_name]
	)
	var drawn_end: Vector2 = _item.ends[0] * pose.get_scale(bone_name)
	var arm: Vector2 = item.basis_xform(drawn_end)
	var steepness: float = smoothstep(STEEP, STEEPEST, arm.y / maxf(arm.length(), 0.01))
	if steepness <= 0.0 or _depth(item.origin, arm, _item.radii[0]) <= TOLERANCE:
		return
	var fits: float = SHORTEST_ITEM
	var too_long: float = 1.0
	for step: int in SEARCH_STEPS:
		var middle: float = (fits + too_long) / 2.0
		if _depth(item.origin, arm * middle, _item.radii[0]) <= TOLERANCE:
			fits = middle
		else:
			too_long = middle
	var seen: float = lerpf(1.0, fits, steepness)
	var is_upright: bool = absf(drawn_end.y) >= absf(drawn_end.x)
	pose.multiply_scale(bone_name, Vector2(1.0, seen) if is_upright else Vector2(seen, 1.0))


## Turns the bones of [param limb] out of the ground. The ends further down the limb go to
## where they were, as far as they can. Returns whether anything had to move.
func _clear(limb: Limb, pose: Pose, context: MotionContext) -> bool:
	if limb == null:
		return false
	var bones: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		context.bones_parent_first, pose
	)
	var joint: Vector2 = bones[limb.bones[0]].origin
	var parent_turn: float = 0.0
	var is_moved: bool = false
	for index: int in limb.bones.size():
		var bone: Transform2D = bones[limb.bones[index]]
		var drawn_end: Vector2 = limb.ends[index]
		if index + 1 < limb.bones.size():
			drawn_end += pose.get_offset(limb.bones[index + 1])
		drawn_end *= pose.get_scale(limb.bones[index])
		var end: Vector2 = bone * drawn_end
		var arm: Vector2 = bone.basis_xform(drawn_end)
		# Once a joint has moved, the rest of the limb reaches for where it was.
		var wanted: Vector2 = end - joint if is_moved else arm
		if wanted.length() < 0.01:
			wanted = arm
		wanted = wanted.normalized() * arm.length()
		_choose_side(limb, index, wanted)
		var is_joint: bool = index + 1 < limb.bones.size()
		var radius: float = limb.radii[index]
		var floor_room: float = 0.0
		if is_joint and radius > 0.0:
			floor_room = maxf(radius - SINK, 0.0)
			radius = 0.0
		var found: Vector2 = _turn_out(joint, wanted, radius, limb.sides[index], floor_room)
		var turn: float = arm.angle_to(found)
		if absf(turn) * arm.length() > 0.01:
			is_moved = true
		pose.add_rotation(limb.bones[index], turn - parent_turn)
		parent_turn = turn
		joint += found
	return is_moved


func _choose_side(limb: Limb, index: int, direction: Vector2) -> void:
	var lean: float = direction.x / maxf(direction.length(), 0.01)
	if absf(lean) > LEAN:
		limb.sides[index] = signf(lean)


## Returns [param arm] turned as little as needed for its end, which is [param radius] thick,
## to be [param room] above the ground.
func _turn_out(joint: Vector2, arm: Vector2, radius: float, side: float, room: float) -> Vector2:
	if _depth(joint, arm, radius) + room <= TOLERANCE:
		return arm
	# Up over the side it leans to, at most until it points straight up.
	var furthest: float = absf(wrapf(arm.angle_to(Vector2.UP), -PI, PI))
	if signf(arm.x) != side:
		furthest = TAU - furthest
	var least: float = 0.0
	var most: float = furthest
	for step: int in SEARCH_STEPS:
		var middle: float = (least + most) / 2.0
		if _depth(joint, arm.rotated(-side * middle), radius) + room > TOLERANCE:
			least = middle
		else:
			most = middle
	return arm.rotated(-side * most)


## Returns how deep [param arm] is in the ground, from its middle to its end.
func _depth(joint: Vector2, arm: Vector2, radius: float) -> float:
	# Thickness is across the limb, so one that points down reaches only as far as its end.
	var across: float = radius * absf(arm.x) / maxf(arm.length(), 0.01)
	var deepest: float = -INF
	for share: float in [0.5, 0.75, 1.0]:
		var spot: Vector2 = joint + arm * share
		deepest = maxf(deepest, spot.y + across - profile.height_at(spot.x))
	return deepest


## Puts the far hand back on a weapon that was moved.
func _hold_again(pose: Pose, context: MotionContext) -> void:
	var held: Pose.HeldPose = pose.held
	if held == null or held.far_hand < 0.5 or _far_arm == null:
		return
	var arm: ArmSolver.Arm = ArmSolver.read(context, pose, _far_arm.bones[1])
	var item: Transform2D = RigKinematics.global_transforms(context.bones_parent_first, pose)[
		_item.bones[0]
	]
	var along: Vector2 = item.basis_xform(_item.ends[0]).normalized()
	var grip: Vector2 = item.origin + along * (held.far_grip - held.slide) * cos(held.tilt)
	ArmSolver.reach(context, pose, arm, arm.hand.lerp(grip, held.far_hand))
