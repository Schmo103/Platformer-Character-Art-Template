@tool
extends RefCounted
## Makes new parts for a character: drawn by hand, copied, or mirrored to the other side.

const ColorRamp: GDScript = preload("res://addons/character_designer/editor/tools/color_ramp.gd")
const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)
const NEAR_WORD: String = "front"
const FAR_WORD: String = "back"
const FAR_SHADOW: float = 0.35


## Returns a new shape on [param bone_name] with the corners [param points], in the bone's
## space. It takes its color, smoothing and group from [param like], if given, and goes
## right on top of it.
static func new_shape(
	definition: CharacterDefinition,
	bone_name: StringName,
	points: PackedVector2Array,
	like: FilledPart = null
) -> ShapePart:
	var shape: ShapePart = ShapePart.new()
	shape.resource_name = "New part"
	shape.bone_name = bone_name
	shape.points = points
	shape.smoothing = 1
	if like != null:
		shape.color_slot = like.color_slot
		shape.shade_slot = like.shade_slot
		shape.light_slot = like.light_slot
		shape.shadow_slot = like.shadow_slot
		shape.outline_width = like.outline_width
		shape.group = like.group
		shape.z_index = PartSurface.front_z_of(like) + 1
		return shape
	if definition.palette != null and not definition.palette.colors.is_empty():
		shape.color_slot = definition.palette.colors.keys()[0]
	for part: BodyPart in definition.parts:
		if part != null and part.bone_name == bone_name:
			shape.z_index = maxi(shape.z_index, PartSurface.front_z_of(part) + 1)
	return shape


## Returns the changes, for [EditHistory], that give [param part] the painted
## [param details], and the palette any colors they need.
static func detail_changes(
	definition: CharacterDefinition, part: FilledPart, details: Array[PartDetail]
) -> Array[Array]:
	var changes: Array[Array] = [[part, &"details", details]]
	if definition.palette != null:
		var slots: Array[StringName] = []
		for detail: PartDetail in details:
			if detail != null:
				slots.append(detail.color_slot)
		var colors: Dictionary[StringName, Color] = ColorRamp.with_slots(
			definition.palette.colors, slots
		)
		if colors != definition.palette.colors:
			changes.push_front([definition.palette, &"colors", colors])
	return changes


static func copy_of(part: BodyPart) -> BodyPart:
	var copy: BodyPart = part.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	copy.resource_name = part.resource_name + " copy"
	return copy


## Returns [param bone_name] on the other side of the body, or the same name if it has none.
static func other_side(bone_name: StringName, rig: RigDefinition) -> StringName:
	var text: String = String(bone_name)
	var other: String = text
	if text.contains(NEAR_WORD):
		other = text.replace(NEAR_WORD, FAR_WORD)
	elif text.contains(FAR_WORD):
		other = text.replace(FAR_WORD, NEAR_WORD)
	return StringName(other) if rig.find_bone(StringName(other)) != null else bone_name


## Returns a copy of [param part] for the same limb on the other side, or null if its bone
## has no other side. It is layered among the parts already there. Far copies sink into
## shadow.
static func mirrored(definition: CharacterDefinition, part: BodyPart) -> BodyPart:
	var bone_name: StringName = other_side(part.bone_name, definition.rig)
	if bone_name == part.bone_name:
		return null
	var copy: BodyPart = part.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	copy.bone_name = bone_name
	var to_far: bool = String(bone_name).contains(FAR_WORD)
	copy.resource_name = (
		part.resource_name.replace(NEAR_WORD, FAR_WORD)
		if to_far
		else part.resource_name.replace(FAR_WORD, NEAR_WORD)
	)
	copy.z_index = clampi(
		part.z_index + _layer_step(definition, part.bone_name, bone_name), -64, 64
	)
	copy.hidden_in_shadow = maxf(part.hidden_in_shadow, FAR_SHADOW) if to_far else 0.0
	if copy is BendPart:
		var bones: Array[StringName] = []
		for bone: StringName in (copy as BendPart).bend_bones:
			bones.append(other_side(bone, definition.rig))
		(copy as BendPart).bend_bones = bones
	return copy


## Returns how much higher the parts on bone [param to] are drawn than those on
## [param from], going by the lowest part on each.
static func _layer_step(definition: CharacterDefinition, from: StringName, to: StringName) -> int:
	var lowest: Dictionary[StringName, int] = {}
	for part: BodyPart in definition.parts:
		if part != null and part.bone_name in [from, to]:
			lowest[part.bone_name] = mini(lowest.get(part.bone_name, 64), part.z_index)
	if lowest.has(from) and lowest.has(to):
		return lowest[to] - lowest[from]
	return -8 if String(to).contains(FAR_WORD) else 8
