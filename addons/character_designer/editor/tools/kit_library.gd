@tool
extends RefCounted
## Finds the [PartKit]s in the project.

## Folders searched, including their subfolders.
const FOLDERS: PackedStringArray = [
	"res://addons/character_designer/presets/kits", "res://characters/kits"
]
## Groups of the built-in kits, from head to toe. Others come after them.
const GROUP_ORDER: Array[StringName] = [
	&"head",
	&"face",
	&"hair",
	&"beard",
	&"horns",
	&"scarf",
	&"shoulders",
	&"torso",
	&"arms",
	&"waist",
	&"legs",
	&"back",
	&"wings",
	&"tail",
	&"companion",
	&"weapon",
	&"shield",
]


## Returns the kits drawn for [param body], by their [member PartKit.group], in the order they
## are listed in the designer.
static func find_kits(body: StringName) -> Dictionary[StringName, Array]:
	var paths: PackedStringArray = []
	for folder: String in FOLDERS:
		_collect_resources(folder, paths)
	paths.sort()
	var found: Dictionary[StringName, Array] = {}
	for path: String in paths:
		var kit: PartKit = load(path) as PartKit
		if kit != null and kit.group != &"" and kit.body == body:
			if not found.has(kit.group):
				found[kit.group] = []
			found[kit.group].append(kit)
	var kits: Dictionary[StringName, Array] = {}
	for group: StringName in sort_groups(found.keys()):
		kits[group] = found[group]
	return kits


## Returns [param groups] sorted from head to toe.
static func sort_groups(groups: Array[StringName]) -> Array[StringName]:
	var sorted: Array[StringName] = []
	for group: StringName in GROUP_ORDER:
		if groups.has(group):
			sorted.append(group)
	var others: Array[StringName] = groups.filter(
		func(group: StringName) -> bool: return not GROUP_ORDER.has(group)
	)
	others.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	sorted.append_array(others)
	return sorted


static func _collect_resources(folder: String, into: PackedStringArray) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for file: String in DirAccess.get_files_at(folder):
		if file.get_extension() == "tres":
			into.append(folder.path_join(file))
	for subfolder: String in DirAccess.get_directories_at(folder):
		_collect_resources(folder.path_join(subfolder), into)
