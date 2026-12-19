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
	var grounds: Dictionary[StringName, Vector3] = _find_grounds(pose, context)
	var hip_drop: float = 0.0
	for foot: StringName in grounds:
		var drop: float = grounds[foot].y - pose.foot_targets[foot].ground_point.y
		hip_drop = maxf(hip_drop, drop)
	var blend: float = 1.0 - exp(-hip_smoothing * context.delta)
	memory.hip_drop = lerpf(memory.hip_drop, minf(hip_drop, max_hip_drop), blend)
	pose.add_offset(hips_bone, Vector2(0.0, memory.hip_drop * weight))

	for foot: StringName in grounds:
		var ground: Vector3 = grounds[foot]
		var target: Vector2 = Vector2(ground.x, ground.y - pose.foot_targets[foot].lift)
		_solve_leg(pose, context, foot, target, ground.z)


## Returns, for each foot with a target, its ground point (x, y) and ground angle (z) in rig space.
func _find_grounds(pose: Pose, context: MotionContext) -> Dictionary[StringName, Vector3]:
	var result: Dictionary[StringName, Vector3] = {}
	for foot: StringName in feet:
		if not pose.foot_targets.has(foot):
			continue
		var point: Vector2 = pose.foot_targets[foot].ground_point
		var ground: Vector3 = Vector3(point.x, point.y, 0.0)
		if use_ground_rays and context.ground_probe.is_valid() and context.input.on_floor:
			# Fade the ground in with the air blend so feet do not snap on landing.
			ground = ground.lerp(_raycast_ground(point, context, ground), 1.0 - context.air_amount)
		result[foot] = ground
	return result


func _raycast_ground(point: Vector2, context: MotionContext, fallback: Vector3) -> Vector3:
	var hit: Dictionary = context.ground_probe.call(
		context.rig_to_world * (point + Vector2.UP * ray_above),
		context.rig_to_world * (point + Vector2.DOWN * ray_below),
		ground_mask
	)
	if hit.is_empty():
		return fallback
	var world_to_rig: Transform2D = context.rig_to_world.affine_inverse()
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
	var knee: Vector2 = TwoBoneIK.solve_joint(
		thigh.origin,
		target,
		shin_bone.rest_position.length(),
		foot_bone.rest_position.length(),
		knee_direction
	)
	var current_thigh: Vector2 = thigh.basis_xform(shin_bone.rest_position)
	pose.add_rotation(thigh_bone.name, current_thigh.angle_to(knee - thigh.origin) * weight)

	bones = RigKinematics.global_transforms(context.bones_parent_first, pose)
	var shin: Transform2D = bones[shin_bone.name]
	var current_shin: Vector2 = shin.basis_xform(foot_bone.rest_position)
	pose.add_rotation(shin_bone.name, current_shin.angle_to(target - shin.origin) * weight)

	bones = RigKinematics.global_transforms(context.bones_parent_first, pose)
	var foot_angle: float = bones[foot].get_rotation()
	pose.add_rotation(foot, angle_difference(foot_angle, ground_angle) * weight)
