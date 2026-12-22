@tool
class_name LegIKLayer
extends MotionLayer
## Bends each leg so its foot reaches the target set by an earlier layer, keeps feet on
## the real ground with raycasts, and lowers the hips on slopes so the lower foot can reach.
##
## Each foot bone's parent is used as the shin and the shin's parent as the thigh.


class State:
	extends RefCounted
	var hip_drop: float = 0.0
	## Per foot, the last ground found under it: x and y from the foot's own spot, z angle.
	var contacts: Dictionary[StringName, Vector3] = {}
	## Per foot, what is left of a sudden change of ground, such as a step, still fading out.
	var leftovers: Dictionary[StringName, Vector3] = {}
	## Per foot, how far ahead it was when its ground was found.
	var places: Dictionary[StringName, float] = {}


## A change of ground height this large in one frame is a step or an edge, not a slope.
const STEP_HEIGHT: float = 2.0
## Closest a foot gets to its hip joint, in leg lengths. A knee folds no further than this.
const FOLDED_LEG: float = 0.36
## Share of [constant FOLDED_LEG] over which a folding knee slows down before it stops.
const FOLD_SOFTNESS: float = 0.35
## Share of its length a leg stretches to before the hips come down to a lower foot.
const NEARLY_STRAIGHT: float = 0.97
## How much further up and down ground is looked for, for each pixel a foot is ahead of the
## body or behind it. A slope may start on the way there.
const LOOK_FURTHER: float = 0.4

## Foot bones to solve.
@export var feet: Array[StringName] = [&"foot_back", &"foot_front"]:
	set(value):
		feet = value
		emit_changed()

## Bone lowered when a foot needs to reach further down, for example on slopes.
@export var hips_bone: StringName = &"hips":
	set(value):
		hips_bone = value
		emit_changed()

## Most the hips may be lowered to keep feet on the ground.
@export_range(0.0, 40.0, 0.5, "suffix:px") var max_hip_drop: float = 12.0:
	set(value):
		max_hip_drop = value
		emit_changed()

## How quickly the hips follow changes in ground height. Higher is snappier; lower hides
## sudden steps, such as landing on a slope.
@export_range(1.0, 60.0, 0.5) var hip_smoothing: float = 18.0:
	set(value):
		hip_smoothing = value
		emit_changed()

## How far from fully straight a leg starts to resist, in character pixels. Keeps knees
## from snapping when a foot is almost out of reach.
@export_range(0.0, 10.0, 0.1, "suffix:px") var soft_reach: float = 1.0:
	set(value):
		soft_reach = value
		emit_changed()

## Which way knees bend, in rig space. (1, 0) is forward.
@export var knee_direction: Vector2 = Vector2.RIGHT:
	set(value):
		knee_direction = value
		emit_changed()

## Rotate feet to match the slope of the ground under them.
@export var align_feet_to_ground: bool = true:
	set(value):
		align_feet_to_ground = value
		emit_changed()

@export_group("Ground rays")
## Look for real ground under each foot. Needs collision shapes in the level.
@export var use_ground_rays: bool = true:
	set(value):
		use_ground_rays = value
		emit_changed()
## How far above the foot each ray starts, in character pixels.
@export_range(0.0, 100.0, 0.5, "suffix:px") var ray_above: float = 16.0:
	set(value):
		ray_above = value
		emit_changed()
## How far below the foot each ray reaches, in character pixels.
@export_range(0.0, 100.0, 0.5, "suffix:px") var ray_below: float = 16.0:
	set(value):
		ray_below = value
		emit_changed()
## Physics layers counted as ground.
@export_flags_2d_physics var ground_mask: int = 1:
	set(value):
		ground_mask = value
		emit_changed()


func create_state() -> RefCounted:
	return State.new()


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var memory: State = state as State
	var grounds: Dictionary[StringName, Vector3] = _find_grounds(pose, context, memory)
	var hip_drop: float = 0.0
	for foot: StringName in grounds:
		var lower: float = grounds[foot].y - pose.foot_targets[foot].ground_point.y
		if lower > 0.0:
			hip_drop = maxf(
				hip_drop, minf(lower, _missing_reach(pose, context, foot, grounds[foot]))
			)
	var blend: float = 1.0 - exp(-hip_smoothing * context.delta)
	memory.hip_drop = lerpf(memory.hip_drop, minf(hip_drop, max_hip_drop), blend)
	pose.add_offset(hips_bone, Vector2(0.0, memory.hip_drop * weight))

	for foot: StringName in grounds:
		var ground: Vector3 = grounds[foot]
		var pitch: float = pose.foot_targets[foot].pitch
		# Pointing the toes down raises the heel, so the toes stay above the ground.
		var toe_room: float = context.rig.find_bone(foot).tip.length() * maxf(sin(pitch), 0.0)
		var lift: float = pose.foot_targets[foot].lift + toe_room
		_solve_leg(pose, context, foot, Vector2(ground.x, ground.y - lift), ground.z + pitch)


## Returns how much lower the hips have to be for a nearly straight leg to reach [param ground].
func _missing_reach(pose: Pose, context: MotionContext, foot: StringName, ground: Vector3) -> float:
	var foot_bone: BoneDefinition = context.rig.find_bone(foot)
	var shin_bone: BoneDefinition = context.rig.find_bone(foot_bone.parent_name)
	if shin_bone == null or shin_bone.is_root():
		return 0.0
	var bones: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		context.bones_parent_first, pose
	)
	var hip: Vector2 = bones[shin_bone.parent_name].origin
	var leg_length: float = shin_bone.rest_position.length() + foot_bone.rest_position.length()
	var ahead: float = minf(absf(ground.x - hip.x) / (leg_length * NEARLY_STRAIGHT), 1.0)
	var reach: float = leg_length * NEARLY_STRAIGHT * sqrt(1.0 - ahead * ahead)
	return maxf(ground.y - pose.foot_targets[foot].lift - hip.y - reach, 0.0)


## Returns, for each foot with a target, its ground point (x, y) and ground angle (z) in rig space.
func _find_grounds(
	pose: Pose, context: MotionContext, memory: State
) -> Dictionary[StringName, Vector3]:
	var result: Dictionary[StringName, Vector3] = {}
	for foot: StringName in feet:
		if not pose.foot_targets.has(foot):
			continue
		var point: Vector2 = pose.foot_targets[foot].ground_point
		var ground: Vector3 = Vector3(point.x, point.y, 0.0)
		if use_ground_rays and context.ground_probe.is_valid():
			if context.input.on_floor:
				# Foot bones are a little above the sole, so the ground under them is compared
				# to the level the character stands on, at rig y 0, not to the bone.
				var level: Vector3 = Vector3(point.x, 0.0, 0.0)
				var found: Vector3 = _raycast_ground(point, pose, context, level) - level
				_remember_contact(memory, foot, point.x, found, context.delta)
			# Fade with the air blend so feet do not snap when leaving the ground or landing.
			var contact: Vector3 = memory.contacts.get(foot, Vector3.ZERO)
			var leftover: Vector3 = memory.leftovers.get(foot, Vector3.ZERO)
			ground += (contact + leftover) * (1.0 - context.air_amount)
		result[foot] = ground
	return result


## Stores the ground [param found] under [param foot]. A sudden change, as when crossing
## an edge, is faded out instead of moving the foot in one frame. A foot that goes along a slope
## to [param place] finds higher or lower ground there, which is no sudden change.
func _remember_contact(
	memory: State, foot: StringName, place: float, found: Vector3, delta: float
) -> void:
	var previous: Vector3 = memory.contacts.get(foot, found)
	previous.y += (place - memory.places.get(foot, place)) * tan(previous.z)
	memory.places[foot] = place
	var leftover: Vector3 = memory.leftovers.get(foot, Vector3.ZERO)
	leftover *= exp(-hip_smoothing * delta)
	if absf(found.y - previous.y) > STEP_HEIGHT or absf(found.z - previous.z) > 0.1:
		leftover += previous - found
	memory.contacts[foot] = found
	memory.leftovers[foot] = leftover


## Finds the ground under or over [param point], as seen from a body that leans along with the
## slope by [member Pose.ground_tilt].
func _raycast_ground(
	point: Vector2, pose: Pose, context: MotionContext, fallback: Vector3
) -> Vector3:
	var rig_to_world: Transform2D = context.rig_to_world * Transform2D(pose.ground_tilt, Vector2())
	var slope: float = context.ground.slope_underfoot() if context.ground != null else 0.0
	var middle: Vector2 = Vector2(point.x, point.y + point.x * tan(slope - pose.ground_tilt))
	var further: float = absf(point.x) * LOOK_FURTHER
	var hit: Dictionary = context.ground_probe.call(
		rig_to_world * (middle + Vector2.UP * (ray_above + further)),
		rig_to_world * (middle + Vector2.DOWN * (ray_below + further)),
		ground_mask
	)
	if hit.is_empty():
		return fallback
	var world_to_rig: Transform2D = rig_to_world.affine_inverse()
	var rig_point: Vector2 = world_to_rig * (hit["position"] as Vector2)
	var rig_normal: Vector2 = world_to_rig.basis_xform(hit["normal"] as Vector2).normalized()
	if rig_normal.y > 0.0:
		rig_normal = -rig_normal
	var angle: float = Vector2.UP.angle_to(rig_normal) if align_feet_to_ground else 0.0
	return Vector3(rig_point.x, rig_point.y, angle)


func _solve_leg(
	pose: Pose, context: MotionContext, foot: StringName, target: Vector2, ground_angle: float
) -> void:
	var foot_bone: BoneDefinition = context.rig.find_bone(foot)
	var shin_bone: BoneDefinition = context.rig.find_bone(foot_bone.parent_name)
	if shin_bone == null or shin_bone.is_root():
		return
	var thigh_bone: BoneDefinition = context.rig.find_bone(shin_bone.parent_name)

	var bones: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		context.bones_parent_first, pose
	)
	var thigh: Transform2D = bones[thigh_bone.name]
	var leg_length: float = shin_bone.rest_position.length() + foot_bone.rest_position.length()
	target = thigh.origin + _within_reach(target - thigh.origin, leg_length)
	var knee: Vector2 = TwoBoneIK.solve_joint(
		thigh.origin,
		target,
		shin_bone.rest_position.length(),
		foot_bone.rest_position.length(),
		_knee_side(target - thigh.origin)
	)
	var swing: float = Vector2.DOWN.angle_to(knee - thigh.origin)
	var limits: Vector2 = LegJoints.THIGH
	if knee_direction.x < 0.0:
		limits = Vector2(-limits.y, -limits.x)
	# The thigh is measured from the hips, which are level until the whole body is spun.
	var beyond: float = LegJoints.within(limits, swing) - swing
	knee = thigh.origin + (knee - thigh.origin).rotated(beyond)
	target = thigh.origin + (target - thigh.origin).rotated(beyond)
	var current_thigh: Vector2 = thigh.basis_xform(shin_bone.rest_position)
	pose.add_rotation(thigh_bone.name, current_thigh.angle_to(knee - thigh.origin) * weight)

	bones = RigKinematics.global_transforms(context.bones_parent_first, pose)
	var shin: Transform2D = bones[shin_bone.name]
	var current_shin: Vector2 = shin.basis_xform(foot_bone.rest_position)
	pose.add_rotation(shin_bone.name, current_shin.angle_to(target - shin.origin) * weight)

	bones = RigKinematics.global_transforms(context.bones_parent_first, pose)
	var foot_angle: float = bones[foot].get_rotation()
	var ankle: float = angle_difference(bones[shin_bone.name].get_rotation(), ground_angle)
	var wanted: float = (
		bones[shin_bone.name].get_rotation() + LegJoints.within(LegJoints.ANKLE, ankle)
	)
	pose.add_rotation(foot, angle_difference(foot_angle, wanted) * weight)


## Returns the side of the line [param to_foot] the knee bends to. It turns along with the
## leg, so a knee keeps bending the same way when the foot is kicked or tucked up past the hip.
func _knee_side(to_foot: Vector2) -> Vector2:
	var side: Vector2 = Vector2(to_foot.y, -to_foot.x)
	return side if knee_direction.x >= 0.0 else -side


## Keeps [param to_foot] at a distance a leg of [param leg_length] can make: it eases toward
## straight without ever locking, and folds only as far as a knee does.
func _within_reach(to_foot: Vector2, leg_length: float) -> Vector2:
	var distance: float = to_foot.length()
	var folded: float = leg_length * FOLDED_LEG
	var softness: float = folded * FOLD_SOFTNESS
	var free: float = leg_length - soft_reach
	if distance < folded + softness:
		var wanted: float = folded + softness * exp((distance - folded - softness) / softness)
		return to_foot * (wanted / maxf(distance, 0.001))
	if soft_reach <= 0.0 or distance <= free:
		return to_foot
	return to_foot * ((leg_length - soft_reach * exp((free - distance) / soft_reach)) / distance)
