@tool
class_name PartDetail
extends Resource
## Something painted on a [FilledPart]: a patch, a fold, a seam, a strand of hair, a
## highlight. It bends, swings and folds with the part it is painted on.
##
## With [member line_width] at 0 the points outline an area, which is kept inside the part.
## Above 0 they are a brush stroke from the first point to the last.

## Corner points. On a [ShapePart] or [BendPart] they are in the same space as the part's
## own points. On a [ClothPart] they are shares of the sheet: x goes from 0 at the
## [member ClothPart.pin_start] side to 1 at the other, y from 0 at the pinned edge to 1
## at the hem.
@export var points: PackedVector2Array = []:
	set(value):
		points = value
		emit_changed()

## How many extra points are added between each pair of corners to round the shape.
@export_range(0, 12) var smoothing: int = 3:
	set(value):
		smoothing = value
		emit_changed()

## Palette slot used to paint it.
@export var color_slot: StringName = &"":
	set(value):
		color_slot = value
		emit_changed()

## How strongly it covers what is below, from 0 (invisible) to 1.
@export_range(0.0, 1.0, 0.01) var opacity: float = 1.0:
	set(value):
		opacity = value
		emit_changed()

@export_group("Stroke")
## Width of the stroke in pixels. 0 fills the area inside the points instead.
@export_range(0.0, 20.0, 0.05, "suffix:px") var line_width: float = 0.0:
	set(value):
		line_width = value
		emit_changed()

## Share of the stroke, from its first point, over which it grows from nothing to full
## width. 1 makes a wedge, like a fold that opens toward the hem.
@export_range(0.0, 1.0, 0.01) var taper_start: float = 0.4:
	set(value):
		taper_start = value
		emit_changed()

## Share of the stroke, up to its last point, over which it thins out to nothing.
@export_range(0.0, 1.0, 0.01) var taper_end: float = 0.4:
	set(value):
		taper_end = value
		emit_changed()

## Length of each dash, for stitches. The gaps are as long as the dashes. 0 draws one
## unbroken stroke.
@export_range(0.0, 20.0, 0.1, "suffix:px") var dash_length: float = 0.0:
	set(value):
		dash_length = value
		emit_changed()
