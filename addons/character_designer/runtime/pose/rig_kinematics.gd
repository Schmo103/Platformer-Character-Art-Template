class_name RigKinematics
extends RefCounted
## Works out where every bone is in rig space for a given pose.


## Returns each bone's transform in rig space. [param bones] must be sorted parents first,
## as [method RigDefinition.bones_parent_first] returns them.
## Pass null [param pose] for the rest pose.
static func global_transforms(
	bones: Array[BoneDefinition], pose: Pose
) -> Dictionary[StringName, Transform2D]:
	var result: Dictionary[StringName, Transform2D] = {}
	for bone: BoneDefinition in bones:
		var rotation: float = bone.rest_rotation
		var position: Vector2 = bone.rest_position
		if pose != null:
			# Read straight from the pose: this runs many times a frame for every bone.
			rotation += pose.rotations.get(bone.name, 0.0)
			position += pose.offsets.get(bone.name, Vector2.ZERO)
		var local: Transform2D = Transform2D(rotation, position)
		var parent: StringName = bone.parent_name
		result[bone.name] = result[parent] * local if parent != &"" else local
	return result


## Returns where [param bone] is in the space of the bone it hangs on.
static func local_transform(bone: BoneDefinition, pose: Pose) -> Transform2D:
	if pose == null:
		return Transform2D(bone.rest_rotation, bone.rest_position)
	return Transform2D(
		bone.rest_rotation + pose.rotations.get(bone.name, 0.0),
		bone.rest_position + pose.offsets.get(bone.name, Vector2.ZERO)
	)


## Returns the transform of one bone in rig space, quicker than [method global_transforms]
## does for all of them. An unknown bone is at the origin.
static func bone_transform(rig: RigDefinition, pose: Pose, bone_name: StringName) -> Transform2D:
	var result: Transform2D = Transform2D.IDENTITY
	if pose == null:
		for bone: BoneDefinition in rig.line_to(bone_name):
			result *= Transform2D(bone.rest_rotation, bone.rest_position)
		return result
	# Read straight from the pose: this runs dozens of times a frame.
	var rotations: Dictionary[StringName, float] = pose.rotations
	var offsets: Dictionary[StringName, Vector2] = pose.offsets
	for bone: BoneDefinition in rig.line_to(bone_name):
		var name: StringName = bone.name
		result *= Transform2D(
			bone.rest_rotation + rotations.get(name, 0.0),
			bone.rest_position + offsets.get(name, Vector2.ZERO)
		)
	return result


## Returns the transforms in rig space of [param limb]: bones that each hang on the one
## before, such as thigh, shin and foot. Returns nothing if one of them is missing.
static func limb_transforms(
	rig: RigDefinition, pose: Pose, limb: Array[StringName]
) -> Dictionary[StringName, Transform2D]:
	var result: Dictionary[StringName, Transform2D] = {}
	var place: Transform2D = Transform2D.IDENTITY
	for bone_name: StringName in limb:
		var bone: BoneDefinition = rig.find_bone(bone_name)
		if bone == null:
			return {}
		if result.is_empty():
			place = bone_transform(rig, pose, bone_name)
		else:
			place *= local_transform(bone, pose)
		result[bone_name] = place
	return result


## Rotates [param bone] in [param pose] so that [param local_point] (a point in the bone's
## own space, such as its tip) points along [param direction] in rig space. The turn is
## limited to [param max_angle] and then scaled by [param amount].
static func aim_bone(
	rig: RigDefinition,
	pose: Pose,
	bone: StringName,
	local_point: Vector2,
	direction: Vector2,
	max_angle: float,
	amount: float
) -> void:
	var transform: Transform2D = bone_transform(rig, pose, bone)
	var current: Vector2 = transform.basis_xform(local_point)
	if current.length() < 0.0001 or direction.length() < 0.0001:
		return
	var turn: float = clampf(current.angle_to(direction), -max_angle, max_angle)
	pose.add_rotation(bone, turn * amount)
