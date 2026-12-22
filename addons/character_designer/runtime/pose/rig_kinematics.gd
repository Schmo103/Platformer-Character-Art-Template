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


## Returns the transform of one bone in rig space, quicker than [method global_transforms]
## does for all of them. Takes the same [param bones] and [param pose].
static func bone_transform(
	bones: Array[BoneDefinition], pose: Pose, bone_name: StringName
) -> Transform2D:
	var chain: Array[BoneDefinition] = []
	var wanted: StringName = bone_name
	for index: int in range(bones.size() - 1, -1, -1):
		var bone: BoneDefinition = bones[index]
		if bone.name == wanted:
			chain.append(bone)
			wanted = bone.parent_name
			if wanted == &"":
				break
	var result: Transform2D = Transform2D.IDENTITY
	for index: int in range(chain.size() - 1, -1, -1):
		var bone: BoneDefinition = chain[index]
		var rotation: float = bone.rest_rotation
		var position: Vector2 = bone.rest_position
		if pose != null:
			rotation += pose.get_rotation(bone.name)
			position += pose.get_offset(bone.name)
		result *= Transform2D(rotation, position)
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
	var transform: Transform2D = bone_transform(bones, pose, bone)
	var current: Vector2 = transform.basis_xform(local_point)
	if current.length() < 0.0001 or direction.length() < 0.0001:
		return
	var turn: float = clampf(current.angle_to(direction), -max_angle, max_angle)
	pose.add_rotation(bone, turn * amount)
