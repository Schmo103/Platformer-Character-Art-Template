@tool
extends RefCounted
## Gets a whole character ready for the ink look in one go: gives plain parts the marks that
## suit their material, sinks far limbs and hands into shadow, and joins small parts to what
## they lie on. Parts that already have marks keep them.

const ColorRamp: GDScript = preload("res://addons/character_designer/editor/tools/color_ramp.gd")
const InkStamps: GDScript = preload("res://addons/character_designer/editor/tools/ink_stamps.gd")
const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)
const FAR_WORD: String = "back"
const FAR_SHADOW: float = 0.35
const HAND_SHADOW: float = 0.35
## Marks for a part, by words in its color slot. The first match wins.
const MATERIAL_STAMPS: Dictionary[String, StringName] = {
	"hair": InkStamps.STRANDS,
	"beard": InkStamps.STRANDS,
	"fur": InkStamps.STRANDS,
	"steel": InkStamps.EDGE_GLINT,
	"iron": InkStamps.EDGE_GLINT,
	"metal": InkStamps.EDGE_GLINT,
	"gold": InkStamps.EDGE_GLINT,
	"mail": InkStamps.MAIL,
	"wrap": InkStamps.WRAPS,
}
const LIMB_WORDS: PackedStringArray = ["arm", "thigh", "shin", "foot"]
## Parts smaller than this get no marks: they would only turn into blobs.
const SMALLEST_SIZE: float = 5.0


## Returns the changes that ink [param definition], each as [object, property, new value].
static func changes_for(
	definition: CharacterDefinition, stamp_seed: int, size: float
) -> Array[Array]:
	var changes: Array[Array] = []
	var slots: Array[StringName] = []
	for index: int in definition.parts.size():
		var part: FilledPart = definition.parts[index] as FilledPart
		if part == null:
			continue
		var stamp: StringName = stamp_for(part)
		if part.details.is_empty() and stamp != &"":
			var marks: Array[PartDetail] = InkStamps.stamped(part, stamp, stamp_seed + index, size)
			changes.append([part, &"details", marks])
			for mark: PartDetail in marks:
				slots.append(mark.color_slot)
		if part.hidden_in_shadow == 0.0 and _shadow_for(part) > 0.0:
			changes.append([part, &"hidden_in_shadow", _shadow_for(part)])
		if not part.flush and _is_flush(part, definition.parts):
			changes.append([part, &"flush", true])
	if definition.palette != null:
		var colors: Dictionary[StringName, Color] = ColorRamp.with_slots(
			definition.palette.colors, slots
		)
		if colors != definition.palette.colors:
			changes.append([definition.palette, &"colors", colors])
	return changes


## Returns the stamp that suits the material of [param part], or an empty name for none.
static func stamp_for(part: FilledPart) -> StringName:
	var size: Vector2 = PartSurface.size_of(part)
	if minf(size.x, size.y) < SMALLEST_SIZE and not String(part.color_slot).contains("steel"):
		return &""
	for word: String in MATERIAL_STAMPS:
		if String(part.color_slot).contains(word):
			return MATERIAL_STAMPS[word]
	if part is ClothPart:
		return InkStamps.FOLDS
	if String(part.color_slot).contains("skin"):
		return &""
	if _is_limb(part):
		return InkStamps.CREASES
	return &""


static func _shadow_for(part: FilledPart) -> float:
	if String(part.bone_name).contains(FAR_WORD):
		return FAR_SHADOW
	var is_hand: bool = (
		String(part.bone_name).contains("forearm") and String(part.color_slot).contains("skin")
	)
	return HAND_SHADOW if is_hand else 0.0


static func _is_limb(part: FilledPart) -> bool:
	for word: String in LIMB_WORDS:
		if String(part.bone_name).contains(word):
			return true
	return false


## Whether [param part] is a small thing lying on a bigger part of the same bone.
static func _is_flush(part: FilledPart, parts: Array[BodyPart]) -> bool:
	var size: Vector2 = PartSurface.size_of(part)
	if String(part.bone_name).contains("eye"):
		return true
	if part is ClothPart or maxf(size.x, size.y) > SMALLEST_SIZE:
		return false
	var center: Vector2 = PartSurface.bounds_of(PartSurface.outline_of(part)).get_center()
	for other: BodyPart in parts:
		if other == part or not other is ShapePart or other.bone_name != part.bone_name:
			continue
		if (
			other.z_index <= part.z_index
			and PartSurface.size_of(other as FilledPart).length() > size.length()
			and Geometry2D.is_point_in_polygon(center, PartSurface.outline_of(other))
		):
			return true
	return false
