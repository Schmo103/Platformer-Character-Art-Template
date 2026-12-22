@tool
class_name PartDetail
extends Resource
## Something painted on a [FilledPart]: a patch, a fold, a seam, a strand of hair, a
## highlight. It bends, swings and folds with the part it is painted on.
##
## With [member line_width] at 0 the points outline an area, which is kept inside the part.
## Above 0 they are a brush stroke from the first point to the last.
##
## With a [member texture] it is a stroke of a textured brush, or an area filled with a
## pattern. Both are kept inside the part.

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

@export_group("Texture")
## What the brush or the pattern leaves on the part: it paints where the picture is solid and
## nothing where it is see-through. Its own colors are not used. Leave empty for a smooth
## stroke or area. A texture with no [member points] covers the whole part.
@export var texture: Texture2D:
	set(value):
		texture = value
		emit_changed()

## How much of the part one repeat of the texture covers: along a stroke, or in both
## directions of a pattern.
@export_range(0.5, 200.0, 0.1, "or_greater", "suffix:px") var texture_size: float = 20.0:
	set(value):
		texture_size = value
		emit_changed()

## How far a pattern is turned.
@export_range(-180.0, 180.0, 1.0, "radians_as_degrees") var texture_angle: float = 0.0:
	set(value):
		texture_angle = value
		emit_changed()

## How hard the brush was pressed down, from 0 to 1, spread evenly over [member points].
## Less pressure leaves less paint. Empty is full pressure all along.
@export var pressures: PackedFloat32Array = []:
	set(value):
		pressures = value
		emit_changed()

## How much a lighter touch also makes the stroke thinner.
@export_range(0.0, 1.0, 0.01) var pressure_on_width: float = 0.0:
	set(value):
		pressure_on_width = value
		emit_changed()

@export_group("")
## Shapes rubbed out of it, with corners measured like [member points].
@export var erased: Array[PackedVector2Array] = []:
	set(value):
		erased = value
		emit_changed()


## Whether there is enough of it to draw.
func is_drawable() -> bool:
	return points.size() >= 2 or covers_part()


## Whether it is a pattern over the whole part.
func covers_part() -> bool:
	return texture != null and points.is_empty() and line_width <= 0.0


## Returns the pressure at [param count] places spread evenly over the stroke.
func pressures_along(count: int) -> PackedFloat32Array:
	var spread: PackedFloat32Array = []
	spread.resize(count)
	spread.fill(1.0)
	if pressures.is_empty():
		return spread
	for index: int in count:
		var at: float = float(index) / maxi(count - 1, 1) * (pressures.size() - 1)
		var before: int = int(at)
		var after: int = mini(before + 1, pressures.size() - 1)
		spread[index] = lerpf(pressures[before], pressures[after], at - before)
	return spread
