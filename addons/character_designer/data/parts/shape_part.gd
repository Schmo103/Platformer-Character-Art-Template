@tool
class_name ShapePart
extends BodyPart
## A smooth vector shape drawn in the designer.

## Corner points of the shape, in the bone's space. They are joined into a closed loop.
@export var points: PackedVector2Array = []:
	set(value):
		points = value
		emit_changed()

## How many extra points are added between each pair of corners to round the shape.
## 0 keeps sharp corners.
@export_range(0, 12) var smoothing: int = 4:
	set(value):
		smoothing = value
		emit_changed()

## Palette slot used to fill the shape.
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

## How much of the shape is shaded, from 0 (none) to 1 (all of it, softly).
@export_range(0.0, 1.0, 0.01) var shade_amount: float = 0.6:
	set(value):
		shade_amount = value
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
