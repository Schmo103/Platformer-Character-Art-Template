@tool
extends RefCounted
## Changes a character's proportions: head size, torso, arm and leg length and how
## thick the body is.
##
## Works from a snapshot taken before the change, so sliders can be moved back and forth
## without the shapes drifting. Bones are found by name: a bone belongs to a group when
## its name contains one of the group's words, so [code]upper_arm_front[/code] is an arm.
## After a change the character is moved up or down so its feet stay on the ground.

## Grows or shrinks the head and everything attached to it.
const HEAD: StringName = &"head"
## Lengthens the torso along its bones.
const TORSO: StringName = &"torso"
## Lengthens the arms along their bones.
const ARMS: StringName = &"arms"
## Lengthens the legs along their bones.
const LEGS: StringName = &"legs"
## Makes every part except the head thicker or thinner, across its bone.
const BUILD: StringName = &"build"

## Words that put a bone in a group.
const GROUP_WORDS: Dictionary[StringName, PackedStringArray] = {
	HEAD: ["head"],
	TORSO: ["spine", "torso", "chest", "neck", "body"],
	ARMS: ["arm", "hand"],
	LEGS: ["thigh", "shin", "calf", "leg"],
}


## Returns true if [param rig] has bones that [param group] would change.
static func has_group(rig: RigDefinition, group: StringName) -> bool:
	if group == BUILD:
		return rig != null and not rig.bones.is_empty()
	for bone: BoneDefinition in rig.bones if rig != null else []:
		if bone != null and _in_group(bone.name, group):
			return true
	return false


## Records the values a proportion change touches, keyed by resource.
static func capture(definition: CharacterDefinition) -> Dictionary[Resource, Dictionary]:
	var snapshot: Dictionary[Resource, Dictionary] = {}
	for bone: BoneDefinition in definition.rig.bones:
		if bone != null:
			snapshot[bone] = {&"rest_position": bone.rest_position, &"tip": bone.tip}
	for part: BodyPart in definition.parts:
		if part is ShapePart:
			snapshot[part] = {&"offset": part.offset, &"points": (part as ShapePart).points}
			for detail: PartDetail in (part as ShapePart).details:
				if detail != null:
					snapshot[detail] = {&"points": detail.points}
		elif part != null:
			snapshot[part] = {&"offset": part.offset}
	return snapshot


## Sets [param definition] to [param snapshot] with every group scaled by its entry in
## [param factors] (1 leaves a group as it was).
static func apply(
	definition: CharacterDefinition,
	snapshot: Dictionary[Resource, Dictionary],
	factors: Dictionary[StringName, float]
) -> void:
	var rig: RigDefinition = definition.rig
	for bone: BoneDefinition in rig.bones:
		if bone != null and not snapshot.has(bone):
			push_warning("The rig changed after the proportions snapshot was taken.")
			return
	var in_head: Dictionary[StringName, bool] = _head_bones(rig)
	var bone_maps: Dictionary[StringName, Transform2D] = {}
	for bone: BoneDefinition in rig.bones_parent_first():
		bone_maps[bone.name] = _bone_map(bone, snapshot[bone][&"tip"], in_head, factors)
	var before_low: float = _lowest_leg_point(rig, snapshot, Callable())
	for bone: BoneDefinition in rig.bones_parent_first():
		var saved: Dictionary = snapshot[bone]
		var parent_map: Transform2D = bone_maps.get(bone.parent_name, Transform2D.IDENTITY)
		bone.rest_position = parent_map * saved[&"rest_position"]
		bone.tip = bone_maps[bone.name] * saved[&"tip"]
	_keep_feet_on_ground(rig, before_low)
	for part: BodyPart in definition.parts:
		if part == null or not snapshot.has(part) or not bone_maps.has(part.bone_name):
			continue
		var bone: BoneDefinition = rig.find_bone(part.bone_name)
		var part_map: Transform2D = bone_maps[part.bone_name]
		if not in_head.has(bone.name):
			part_map = part_map * _across(snapshot[bone][&"tip"], factors.get(BUILD, 1.0))
		_apply_to_part(part, snapshot, part_map)


## Returns the change that turns each bone's space from its saved shape into its new one.
static func _bone_map(
	bone: BoneDefinition,
	tip: Vector2,
	in_head: Dictionary[StringName, bool],
	factors: Dictionary[StringName, float]
) -> Transform2D:
	if in_head.has(bone.name):
		return Transform2D.IDENTITY.scaled(Vector2.ONE * factors.get(HEAD, 1.0))
	for group: StringName in [TORSO, ARMS, LEGS]:
		if _in_group(bone.name, group):
			return _along(tip, factors.get(group, 1.0))
	return Transform2D.IDENTITY


static func _apply_to_part(
	part: BodyPart, snapshot: Dictionary[Resource, Dictionary], part_map: Transform2D
) -> void:
	part.offset = part_map * snapshot[part][&"offset"]
	if part is ShapePart:
		# Points live in the part's own space, turned by the part's rotation.
		var turn: Transform2D = Transform2D(part.rotation, Vector2.ZERO)
		var points_map: Transform2D = turn.affine_inverse() * part_map * turn
		part.points = points_map * snapshot[part][&"points"]
		for detail: PartDetail in part.details:
			if detail != null:
				detail.points = points_map * snapshot[detail][&"points"]


## Scales by [param factor] along the bone's direction and leaves the other direction alone.
static func _along(tip: Vector2, factor: float) -> Transform2D:
	return _stretch(_axis(tip), factor)


## Scales by [param factor] across the bone's direction.
static func _across(tip: Vector2, factor: float) -> Transform2D:
	return _stretch(_axis(tip).orthogonal(), factor)


static func _stretch(direction: Vector2, factor: float) -> Transform2D:
	var x: Vector2 = Vector2.RIGHT + (factor - 1.0) * direction.x * direction
	var y: Vector2 = Vector2.DOWN + (factor - 1.0) * direction.y * direction
	return Transform2D(x, y, Vector2.ZERO)


static func _axis(tip: Vector2) -> Vector2:
	return tip.normalized() if tip.length() > 0.001 else Vector2.DOWN


## Moves the bones that hang from the root so the lowest leg point is where it was.
static func _keep_feet_on_ground(rig: RigDefinition, before_low: float) -> void:
	if is_nan(before_low):
		return
	var current: Callable = func(bone: BoneDefinition) -> Array:
		return [bone.rest_position, bone.tip]
	var rise: float = _lowest_leg_point(rig, {}, current) - before_low
	if is_zero_approx(rise):
		return
	for bone: BoneDefinition in rig.bones:
		var parent: BoneDefinition = rig.find_bone(bone.parent_name) if bone != null else null
		if parent != null and parent.is_root():
			bone.rest_position.y -= rise


## Returns the largest y (lowest point) of the pivots and tips of leg bones and the bones
## below them, in the rest pose, or NAN if there are no legs. Reads positions from
## [param snapshot], or from [param read] when it is valid.
static func _lowest_leg_point(
	rig: RigDefinition, snapshot: Dictionary[Resource, Dictionary], read: Callable
) -> float:
	var globals: Dictionary[StringName, Transform2D] = {}
	var below_legs: Dictionary[StringName, bool] = {}
	var lowest: float = NAN
	for bone: BoneDefinition in rig.bones_parent_first():
		var values: Array = (
			read.call(bone)
			if read.is_valid()
			else [snapshot[bone][&"rest_position"], snapshot[bone][&"tip"]]
		)
		var parent: Transform2D = globals.get(bone.parent_name, Transform2D.IDENTITY)
		globals[bone.name] = parent * Transform2D(bone.rest_rotation, values[0])
		if _in_group(bone.name, LEGS) or below_legs.has(bone.parent_name):
			below_legs[bone.name] = true
			for point: Vector2 in [globals[bone.name].origin, globals[bone.name] * values[1]]:
				lowest = point.y if is_nan(lowest) else maxf(lowest, point.y)
	return lowest


static func _head_bones(rig: RigDefinition) -> Dictionary[StringName, bool]:
	var in_head: Dictionary[StringName, bool] = {}
	for bone: BoneDefinition in rig.bones_parent_first():
		if _in_group(bone.name, HEAD) or in_head.has(bone.parent_name):
			in_head[bone.name] = true
	return in_head


static func _in_group(bone_name: StringName, group: StringName) -> bool:
	for word: String in GROUP_WORDS.get(group, PackedStringArray()):
		if String(bone_name).contains(word):
			return true
	return false
