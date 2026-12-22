@tool
class_name RigDefinition
extends Resource
## The skeleton of a character: a tree of [BoneDefinition]s linked by name.

## All bones. Order does not matter; parents are found by name.
@export var bones: Array[BoneDefinition] = []:
	set(value):
		ChangeRelay.relink(self, bones, value)
		bones = value
		emit_changed()

## Which kind of body this is, like [code]hero[/code]. Characters with the same body can
## wear the same [PartKit]s. Leave empty for the simple humanoid.
@export var body: StringName = &"":
	set(value):
		body = value
		emit_changed()

## Where in [member bones] each bone was last found, to look there first.
var _places: Dictionary[StringName, int] = {}
## What [method line_to] returned since the last change.
var _lines: Dictionary[StringName, Array] = {}


func _init() -> void:
	changed.connect(_forget_lines)


## Returns the bone called [param bone_name], or null.
func find_bone(bone_name: StringName) -> BoneDefinition:
	var place: int = _places.get(bone_name, bones.size())
	if place < bones.size():
		var known: BoneDefinition = bones[place]
		if known != null and known.name == bone_name:
			return known
	if bone_name == &"":
		return null
	for index: int in bones.size():
		var bone: BoneDefinition = bones[index]
		if bone != null and bone.name == bone_name:
			_places[bone_name] = index
			return bone
	return null


## Returns the bones from the root to the one called [param bone_name], or none if there is no
## such bone. Do not change the result, it is kept until the rig changes.
func line_to(bone_name: StringName) -> Array[BoneDefinition]:
	if _lines.has(bone_name):
		return _lines[bone_name]
	var line: Array[BoneDefinition] = []
	var bone: BoneDefinition = find_bone(bone_name)
	while bone != null and not line.has(bone):
		line.push_front(bone)
		bone = find_bone(bone.parent_name)
	_lines[bone_name] = line
	return line


## Returns the bones sorted so every parent comes before its children.
## Bones that cannot be reached from a root are left out; [method validate] reports them.
func bones_parent_first() -> Array[BoneDefinition]:
	var ordered: Array[BoneDefinition] = []
	var placed: Dictionary[StringName, bool] = {}
	var progress: bool = true
	while progress:
		progress = false
		for bone: BoneDefinition in bones:
			if bone == null or placed.has(bone.name):
				continue
			if bone.is_root() or placed.has(bone.parent_name):
				ordered.append(bone)
				placed[bone.name] = true
				progress = true
	return ordered


## Returns a list of problems, or an empty list if the rig is usable.
func validate() -> PackedStringArray:
	var problems: PackedStringArray = []
	var seen: Dictionary[StringName, bool] = {}
	for index: int in bones.size():
		var bone: BoneDefinition = bones[index]
		if bone == null:
			problems.append("Bone slot %d is empty." % index)
		elif bone.name == &"":
			problems.append("Bone slot %d has no name." % index)
		elif seen.has(bone.name):
			problems.append("Bone name '%s' is used twice." % bone.name)
		else:
			seen[bone.name] = true
	for bone: BoneDefinition in bones:
		if bone != null and not bone.is_root() and not seen.has(bone.parent_name):
			problems.append("Bone '%s' has unknown parent '%s'." % [bone.name, bone.parent_name])
	if problems.is_empty() and bones_parent_first().size() != bones.size():
		problems.append("Some bones form a loop and never reach a root bone.")
	return problems


func _forget_lines() -> void:
	_lines.clear()
