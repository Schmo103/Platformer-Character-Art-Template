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
			rotation += pose.get_rotation(bone.name)
			position += pose.get_offset(bone.name)
		var local: Transform2D = Transform2D(rotation, position)
		var parent: Transform2D = result.get(bone.parent_name, Transform2D.IDENTITY)
		result[bone.name] = local if bone.is_root() else parent * local
	return result


## Rotates [param bone] in [param pose] so that [param local_point] (a point in the bone's
## own space, such as its tip) points along [param direction] in rig space. The turn is
## limited to [param max_angle] and then scaled by [param amount].
static func aim_bone(
	bones: Array[BoneDefinition],
	pose: Pose,
	bone: StringName,
	local_point: Vector2,
	direction: Vector2,
	max_angle: float,
	amount: float
) -> void:
	var transform: Transform2D = global_transforms(bones, pose)[bone]
	var current: Vector2 = transform.basis_xform(local_point)
	if current.length() < 0.0001 or direction.length() < 0.0001:
		return
	var turn: float = clampf(current.angle_to(direction), -max_angle, max_angle)
	pose.add_rotation(bone, turn * amount)
