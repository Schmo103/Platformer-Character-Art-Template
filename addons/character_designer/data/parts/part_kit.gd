@tool
class_name PartKit
extends Resource
## A set of parts that can be swapped onto a character in one go, such as a head,
## a hairstyle or a torso.
##
## Putting a kit on a character removes the parts whose [member BodyPart.group] matches
## [member group] and adds copies of this kit's [member parts].

## The [member group] of weapon kits.
const WEAPON_GROUP: StringName = &"weapon"

## Name shown in the designer.
@export var display_name: String = "":
	set(value):
		display_name = value
		emit_changed()

## Which group of parts this kit replaces, like [code]hair[/code] or [code]head[/code].
@export var group: StringName = &"":
	set(value):
		group = value
		emit_changed()

## The [member RigDefinition.body] the parts were drawn for. The designer offers the kit to
## characters with that body.
@export var body: StringName = &"":
	set(value):
		body = value
		emit_changed()

## For a weapon kit: how the weapon is held and used. Putting the kit on a character sets its
## [member CharacterDefinition.weapon].
@export var weapon: WeaponStyle:
	set(value):
		weapon = value
		emit_changed()

## The parts to add. They attach to bones by name, so the character needs those bones.
## Leave empty for a kit that only removes, like "no hat".
@export var parts: Array[BodyPart] = []:
	set(value):
		parts = value
		emit_changed()

## Colors the parts use. Slots the character's palette lacks are added with these colors.
@export var colors: Dictionary[StringName, Color] = {}:
	set(value):
		colors = value
		emit_changed()


## Returns the names of the bones the parts attach to that [param rig] does not have.
func find_missing_bones(rig: RigDefinition) -> Array[StringName]:
	var missing: Array[StringName] = []
	for part: BodyPart in parts:
		if part == null or missing.has(part.bone_name):
			continue
		if rig == null or rig.find_bone(part.bone_name) == null:
			missing.append(part.bone_name)
	return missing


## Returns [param current] with the parts of this kit's group swapped for copies of
## this kit's parts. Parts on bones [param rig] lacks are left out.
func swap_into(current: Array[BodyPart], rig: RigDefinition) -> Array[BodyPart]:
	var swapped: Array[BodyPart] = []
	for part: BodyPart in current:
		if part != null and part.group != group:
			swapped.append(part)
	var missing: Array[StringName] = find_missing_bones(rig)
	for part: BodyPart in parts:
		if part != null and not missing.has(part.bone_name):
			var copy: BodyPart = part.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
			copy.group = group
			swapped.append(copy)
	return swapped


## Returns [param palette_colors] with this kit's colors added where a slot is missing.
func add_missing_colors(
	palette_colors: Dictionary[StringName, Color]
) -> Dictionary[StringName, Color]:
	var merged: Dictionary[StringName, Color] = palette_colors.duplicate()
	for slot: StringName in colors:
		if not merged.has(slot):
			merged[slot] = colors[slot]
	return merged


## Makes a kit from copies of the parts in [param definition] that belong to
## [param group_name], with the colors they use.
static func from_character(
	definition: CharacterDefinition, group_name: StringName, kit_name: String
) -> PartKit:
	var kit: PartKit = PartKit.new()
	kit.display_name = kit_name
	kit.group = group_name
	if group_name == WEAPON_GROUP:
		kit.weapon = definition.weapon
	kit.body = definition.rig.body if definition.rig != null else &""
	var kit_parts: Array[BodyPart] = []
	var kit_colors: Dictionary[StringName, Color] = {}
	for part: BodyPart in definition.parts:
		if part == null or part.group != group_name:
			continue
		kit_parts.append(part.duplicate_deep(Resource.DEEP_DUPLICATE_ALL))
		if part is FilledPart and definition.palette != null:
			for slot: StringName in (part as FilledPart).get_slots():
				if definition.palette.colors.has(slot):
					kit_colors[slot] = definition.palette.colors[slot]
	kit.parts = kit_parts
	kit.colors = kit_colors
	return kit
