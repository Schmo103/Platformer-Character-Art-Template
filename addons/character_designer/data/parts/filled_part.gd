@tool
class_name FilledPart
extends BodyPart
## A part drawn as a filled, shaded and outlined area with painted details. Use a subclass:
## [ShapePart], [BendPart] or [ClothPart].

## How many extra points are added between each pair of corners to round the outline.
## 0 keeps sharp corners.
@export_range(0, 12) var smoothing: int = 4:
	set(value):
		smoothing = value
		emit_changed()

## Palette slot used to fill the part.
@export var color_slot: StringName = &"":
	set(value):
		color_slot = value
		emit_changed()

## Palette slot blended in on the shadow side. Leave empty for a flat color.
@export var shade_slot: StringName = &"":
	set(value):
		shade_slot = value
		emit_changed()

## Direction the shadow falls toward, in the bone's space. (0, 1) shades the bottom.
@export var shade_direction: Vector2 = Vector2(-0.4, 1.0):
	set(value):
		shade_direction = value
		emit_changed()

## How much of the part is shaded, from 0 (none) to 1 (all of it, softly).
@export_range(0.0, 1.0, 0.01) var shade_amount: float = 0.6:
	set(value):
		shade_amount = value
		emit_changed()

## Palette slot of a crisp band of shadow along the edge that faces
## [member shade_direction]. Leave empty for none.
@export var shadow_slot: StringName = &"":
	set(value):
		shadow_slot = value
		emit_changed()

## How deep the shadow band is.
@export_range(0.0, 40.0, 0.1, "suffix:px") var shadow_size: float = 2.0:
	set(value):
		shadow_size = value
		emit_changed()

## Palette slot of a crisp band of light along the opposite edge. Leave empty for none.
@export var light_slot: StringName = &"":
	set(value):
		light_slot = value
		emit_changed()

## How deep the light band is.
@export_range(0.0, 40.0, 0.1, "suffix:px") var light_size: float = 1.0:
	set(value):
		light_size = value
		emit_changed()

## Folds, seams, patches and highlights painted on the part, the first one at the bottom.
@export var details: Array[PartDetail] = []:
	set(value):
		ChangeRelay.relink(self, details, value)
		details = value
		emit_changed()

## Width of the outline in pixels. 0 draws no outline.
@export_range(0.0, 8.0, 0.1) var outline_width: float = 1.5:
	set(value):
		outline_width = value
		emit_changed()

## Palette slot used for the outline.
@export var outline_slot: StringName = &"outline":
	set(value):
		outline_slot = value
		emit_changed()

## How much the outline thickens on the shaded side and thins on the lit side, like a line
## drawn with a brush. 0 keeps one width all around.
@export_range(0.0, 1.0, 0.01) var outline_variation: float = 0.0:
	set(value):
		outline_variation = value
		emit_changed()


## Returns the palette slots the part and its details are painted with, each once.
func get_slots() -> Array[StringName]:
	var used: Array[StringName] = [color_slot, shade_slot, shadow_slot, light_slot, outline_slot]
	for detail: PartDetail in details:
		if detail != null:
			used.append(detail.color_slot)
	var slots: Array[StringName] = []
	for slot: StringName in used:
		if slot != &"" and not slots.has(slot):
			slots.append(slot)
	return slots
