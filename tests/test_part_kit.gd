extends GutTest


func _rig_with(bone_names: Array[StringName]) -> RigDefinition:
	var rig: RigDefinition = RigDefinition.new()
	var bones: Array[BoneDefinition] = []
	for bone_name: StringName in bone_names:
		var bone: BoneDefinition = BoneDefinition.new()
		bone.name = bone_name
		bones.append(bone)
	rig.bones = bones
	return rig


func _shape(bone_name: StringName, group: StringName) -> ShapePart:
	var shape: ShapePart = ShapePart.new()
	shape.bone_name = bone_name
	shape.group = group
	return shape


func _kit(parts: Array[BodyPart]) -> PartKit:
	var kit: PartKit = PartKit.new()
	kit.group = &"hair"
	kit.parts = parts
	kit.colors = {&"hair": Color.RED, &"skin": Color.BLUE}
	return kit


func test_swap_replaces_only_the_kit_group() -> void:
	var torso: ShapePart = _shape(&"spine", &"torso")
	var old_hair: ShapePart = _shape(&"head", &"hair")
	var kit: PartKit = _kit([_shape(&"head", &"")])
	var swapped: Array[BodyPart] = kit.swap_into([torso, old_hair], _rig_with([&"head", &"spine"]))
	assert_eq(swapped.size(), 2)
	assert_true(swapped.has(torso))
	assert_false(swapped.has(old_hair))
	assert_eq(swapped[1].group, &"hair", "added parts join the kit's group")
	assert_ne(swapped[1], kit.parts[0], "parts are copied, not shared")


func test_parts_on_missing_bones_are_skipped() -> void:
	var kit: PartKit = _kit([_shape(&"head", &""), _shape(&"tail", &"")])
	assert_eq(kit.find_missing_bones(_rig_with([&"head"])), [&"tail"] as Array[StringName])
	assert_eq(kit.swap_into([], _rig_with([&"head"])).size(), 1)


func test_only_missing_colors_are_added() -> void:
	var merged: Dictionary[StringName, Color] = _kit([]).add_missing_colors({&"skin": Color.WHITE})
	assert_eq(merged[&"skin"], Color.WHITE)
	assert_eq(merged[&"hair"], Color.RED)


func test_every_preset_kit_fits_a_preset_with_its_body() -> void:
	var presets: String = "res://addons/character_designer/presets/"
	var rigs: Dictionary[StringName, RigDefinition] = {}
	for path: String in ["humanoid/humanoid.tres", "hero/hero.tres"]:
		var rig: RigDefinition = (load(presets + path) as CharacterDefinition).rig
		rigs[rig.body] = rig
	var folder: String = presets + "kits"
	var counts: Dictionary[StringName, int] = {}
	for group: String in DirAccess.get_directories_at(folder):
		for file: String in DirAccess.get_files_at(folder.path_join(group)):
			if file.get_extension() != "tres":
				continue
			var kit: PartKit = load(folder.path_join(group).path_join(file)) as PartKit
			assert_eq(String(kit.group), group, file)
			assert_eq(kit.find_missing_bones(rigs[kit.body]).size(), 0, file)
			for part: BodyPart in kit.parts:
				for slot: StringName in (part as FilledPart).get_slots():
					assert_true(kit.colors.has(slot) or slot == &"outline", "%s: %s" % [file, slot])
			counts[kit.body] = counts.get(kit.body, 0) + 1
	assert_gt(counts[&""], 8)
	assert_gt(counts[&"hero"], 20)
