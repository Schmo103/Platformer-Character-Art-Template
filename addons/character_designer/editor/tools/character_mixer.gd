@tool
extends RefCounted
## Makes up a new character: picks a kit for every group, a color scheme and a build.
##
## It often picks a family first, such as beast or drake, and then prefers kits of that
## [member PartKit.families], so that the result looks like someone and not like a jumble.

const KitLibrary: GDScript = preload("res://addons/character_designer/editor/tools/kit_library.gd")
const ProportionTool: GDScript = preload(
	"res://addons/character_designer/editor/tools/proportion_tool.gd"
)
const ColorRamp: GDScript = preload("res://addons/character_designer/editor/tools/color_ramp.gd")
const SCHEME_FOLDER: String = "res://addons/character_designer/presets/schemes/"
## The character each [member RigDefinition.body] starts from, for its undisturbed bones.
const BODY_PRESETS: Dictionary[StringName, String] = {
	&"hero": "res://addons/character_designer/presets/hero/hero.tres",
	&"": "res://addons/character_designer/presets/humanoid/humanoid.tres",
}
## How likely a character wears something of a group. Groups that are not listed always get
## a kit.
const CHANCES: Dictionary[StringName, float] = {
	&"face": 0.35,
	&"hair": 0.85,
	&"beard": 0.4,
	&"horns": 0.25,
	&"scarf": 0.3,
	&"shoulders": 0.65,
	&"waist": 0.8,
	&"back": 0.35,
	&"wings": 0.1,
	&"tail": 0.08,
	&"companion": 0.2,
	&"shield": 0.25,
}
## The same for groups in which the character's family has kits.
const FAMILY_CHANCE: float = 0.75
## How likely a character belongs to a family, and how likely someone without a family still
## wears a single kit of one, like a stone arm.
const HAS_FAMILY: float = 0.6
const ODD_ONE_OUT: float = 0.12

## How far each proportion may be from 100%, down and up.
const BUILD_RANGES: Dictionary[StringName, Vector2] = {
	ProportionTool.HEAD: Vector2(0.92, 1.14),
	ProportionTool.TORSO: Vector2(0.92, 1.1),
	ProportionTool.ARMS: Vector2(0.95, 1.1),
	ProportionTool.LEGS: Vector2(0.86, 1.14),
	ProportionTool.BUILD: Vector2(0.88, 1.16),
	ProportionTool.SHOULDERS: Vector2(0.86, 1.16),
	ProportionTool.HIPS: Vector2(0.88, 1.12),
	ProportionTool.HANDS: Vector2(0.95, 1.25),
	ProportionTool.FEET: Vector2(0.95, 1.12),
}
## Natural colors to pick from, by slot. Everything else follows the color scheme.
const COLOR_CHOICES: Dictionary[StringName, Array] = {
	&"skin":
	[
		Color("c49a7c"),
		Color("b98a6c"),
		Color("8f6248"),
		Color("6a4534"),
		Color("a9a39a"),
		Color("7d8f6a"),
		Color("8a7f96"),
	],
	&"hair":
	[
		Color("2a2426"),
		Color("4a2f22"),
		Color("7a3d22"),
		Color("9a7a4c"),
		Color("a09a90"),
		Color("5c2a30"),
	],
	&"pelt": [Color("6a5f58"), Color("3d3a40"), Color("8a6a48"), Color("a39c90"), Color("6e4030")],
	&"scale": [Color("4f6b58"), Color("74403a"), Color("48586e"), Color("8a7a4c"), Color("4a4452")],
	&"plume": [Color("34363f"), Color("8f8a80"), Color("6a3a34"), Color("3a4c56")],
	&"membrane": [Color("6a2f33"), Color("3f3a48"), Color("5e5a3c"), Color("35505a")],
	&"ember": [Color("e88a34"), Color("5fb8a8"), Color("b45ad0"), Color("c8d060")],
	&"rune": [Color("4fa3a8"), Color("c0703a"), Color("9a62c0"), Color("8fae48")],
}
## How far the colors of a scheme are turned around the color wheel, at most.
const HUE_SHIFT: float = 0.06


## Changes [param definition] into someone new, except for the groups in [param locked].
## With groups locked the build stays too, because locked parts already have it.
static func mix(
	definition: CharacterDefinition,
	kits: Dictionary[StringName, Array],
	locked: Array[StringName],
	new_colors: bool,
	new_build: bool,
	dice: RandomNumberGenerator
) -> void:
	new_build = new_build and locked.is_empty()
	if new_build:
		_reset_bones(definition)
	for kit: PartKit in pick_kits(kits, locked, dice):
		kit.put_on(definition)
	if new_colors:
		definition.palette.colors = _pick_colors(definition.palette.colors, dice)
	if new_build:
		var factors: Dictionary[StringName, float] = {}
		for group: StringName in BUILD_RANGES:
			var reach: Vector2 = BUILD_RANGES[group]
			# Two throws make a body near 100% more likely than an extreme one.
			factors[group] = (
				(dice.randf_range(reach.x, reach.y) + dice.randf_range(reach.x, reach.y)) * 0.5
			)
		ProportionTool.apply(definition, ProportionTool.capture(definition), factors)


## Returns one kit for each group of [param kits] that is not in [param locked].
static func pick_kits(
	kits: Dictionary[StringName, Array], locked: Array[StringName], dice: RandomNumberGenerator
) -> Array[PartKit]:
	var family: StringName = &""
	var families: Array[StringName] = _families_of(kits)
	if not families.is_empty() and dice.randf() < HAS_FAMILY:
		family = families[dice.randi_range(0, families.size() - 1)]
	var picked: Array[PartKit] = []
	var clashing: Array[StringName] = []
	for group: StringName in kits:
		if locked.has(group):
			continue
		var kit: PartKit = null
		if not clashing.has(group):
			var fitting: Array = kits[group].filter(
				func(option: PartKit) -> bool: return not _clashes_with_any(option, picked)
			)
			kit = _pick_from(fitting, group, family, dice)
		if kit == null:
			kit = _empty_kit(group)
		clashing.append_array(kit.clashes)
		picked.append(kit)
	return picked


static func _pick_from(
	kits: Array, group: StringName, family: StringName, dice: RandomNumberGenerator
) -> PartKit:
	var worn: Array = kits.filter(func(kit: PartKit) -> bool: return not kit.parts.is_empty())
	var own: Array = worn.filter(func(kit: PartKit) -> bool: return kit.families.has(family))
	if not own.is_empty():
		var chance: float = FAMILY_CHANCE if CHANCES.has(group) else 1.0
		return null if dice.randf() > chance else own[dice.randi_range(0, own.size() - 1)]
	if dice.randf() > CHANCES.get(group, 1.0):
		return null
	if dice.randf() > ODD_ONE_OUT or family != &"":
		var plain: Array = worn.filter(func(kit: PartKit) -> bool: return kit.families.is_empty())
		worn = plain if not plain.is_empty() else worn
	return null if worn.is_empty() else worn[dice.randi_range(0, worn.size() - 1)]


static func _clashes_with_any(kit: PartKit, picked: Array[PartKit]) -> bool:
	for other: PartKit in picked:
		if not other.parts.is_empty() and kit.clashes.has(other.group):
			return true
	return false


static func _empty_kit(group: StringName) -> PartKit:
	var kit: PartKit = PartKit.new()
	kit.group = group
	return kit


static func _families_of(kits: Dictionary[StringName, Array]) -> Array[StringName]:
	var families: Array[StringName] = []
	for group: StringName in kits:
		for kit: PartKit in kits[group]:
			for family: StringName in kit.families:
				if not families.has(family):
					families.append(family)
	return families


## Puts the bones of the body back to how its preset has them, for a build from scratch.
static func _reset_bones(definition: CharacterDefinition) -> void:
	var path: String = BODY_PRESETS.get(definition.rig.body, "")
	if path == "":
		return
	var original: RigDefinition = (load(path) as CharacterDefinition).rig
	for bone: BoneDefinition in definition.rig.bones:
		var before: BoneDefinition = original.find_bone(bone.name)
		if before != null:
			bone.rest_position = before.rest_position
			bone.rest_rotation = before.rest_rotation
			bone.tip = before.tip


static func _pick_colors(
	colors: Dictionary[StringName, Color], dice: RandomNumberGenerator
) -> Dictionary[StringName, Color]:
	var changed: Dictionary[StringName, Color] = colors.duplicate()
	var schemes: PackedStringArray = ResourceLoader.list_directory(SCHEME_FOLDER)
	if not schemes.is_empty():
		var file: String = schemes[dice.randi_range(0, schemes.size() - 1)]
		var scheme: Palette = load(SCHEME_FOLDER + file)
		var shift: float = dice.randf_range(-HUE_SHIFT, HUE_SHIFT)
		for slot: StringName in scheme.colors:
			if changed.has(slot):
				var color: Color = scheme.colors[slot]
				color.h = fposmod(color.h + shift, 1.0)
				changed = ColorRamp.recolored(changed, slot, color)
	for slot: StringName in COLOR_CHOICES:
		if changed.has(slot):
			var choices: Array = COLOR_CHOICES[slot]
			var color: Color = choices[dice.randi_range(0, choices.size() - 1)]
			changed = ColorRamp.recolored(changed, slot, color)
			if slot == &"hair" and changed.has(&"beard"):
				changed = ColorRamp.recolored(changed, &"beard", color)
	return changed
