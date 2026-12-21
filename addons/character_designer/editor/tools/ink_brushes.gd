@tool
extends RefCounted
## The brushes of the designer's Ink tab. A brush turns a line on a part into the painted
## details that make it look like a crease, a fold, stitches or a patch.

const ColorRamp: GDScript = preload("res://addons/character_designer/editor/tools/color_ramp.gd")
const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)
const CREASE: StringName = &"crease"
const FOLD: StringName = &"fold"
const GLINT: StringName = &"glint"
const STITCHES: StringName = &"stitches"
const TRIM: StringName = &"trim"
const SHADOW_AREA: StringName = &"shadow_area"
const LIGHT_AREA: StringName = &"light_area"
const PATCH: StringName = &"patch"
## Every brush, with its label and what it does.
const LABELS: Dictionary[StringName, Array] = {
	CREASE: ["Crease", "A black line, thin at both ends. For wrinkles, cuts and muscles."],
	FOLD: ["Fold", "A dark fold that opens toward the end, with light beside it. Draw downward."],
	GLINT: ["Glint", "A thin light line. For metal edges, scratches and strands of hair."],
	STITCHES: ["Stitches", "A dashed line in the light color."],
	TRIM: ["Trim", "An even band with an ink edge, in the accent color."],
	SHADOW_AREA: ["Shadow", "Fills the loop you draw with the shade color."],
	LIGHT_AREA: ["Light", "Fills the loop you draw with the light color."],
	PATCH: ["Patch", "Sews a patch in the shape of the loop you draw, in the accent color."],
}
## Accent used by trims and patches when none is chosen.
const ACCENT: StringName = &"gold"


## Whether [param brush] fills a loop instead of following a line.
static func is_area(brush: StringName) -> bool:
	return brush in [SHADOW_AREA, LIGHT_AREA, PATCH]


## Returns the details that [param brush] leaves on [param part] along [param points] (in
## [PartDetail] points). [param size] is the width in pixels. [param slot] is the color to
## use, or empty for the brush's own.
static func paint(
	brush: StringName,
	part: FilledPart,
	points: PackedVector2Array,
	size: float,
	slot: StringName = &""
) -> Array[PartDetail]:
	var light: StringName = ColorRamp.light_slot(part.color_slot)
	var shade: StringName = ColorRamp.shade_slot(part.color_slot)
	var marks: Array[PartDetail] = []
	match brush:
		CREASE:
			marks = [_stroke("Crease", points, _or(slot, ColorRamp.INK_SLOT), size)]
		GLINT:
			marks = [_stroke("Glint", points, _or(slot, light), size * 0.6)]
		STITCHES:
			var stitches: PartDetail = _stroke(
				"Stitches", points, _or(slot, light), size * 0.5, 0.0, 0.0
			)
			stitches.dash_length = maxf(size * 1.2, 0.8)
			marks = [stitches]
		TRIM:
			marks = [
				_stroke("Trim edge", points, ColorRamp.INK_SLOT, size * 2.0 + 0.9, 0.0, 0.0),
				_stroke("Trim", points, _or(slot, ACCENT), size * 2.0, 0.0, 0.0),
			]
		FOLD:
			var lit: PackedVector2Array = _shifted(part, points, size * 0.9)
			marks = [
				_stroke("Fold light", lit, light, size * 0.6, 0.8, 0.3),
				_stroke("Fold shade", points, _or(slot, shade), size * 2.2, 1.0, 0.15),
				_stroke("Fold", points, ColorRamp.INK_SLOT, size * 0.95, 1.0, 0.1),
			]
		SHADOW_AREA:
			marks = [_area("Shadow", points, _or(slot, shade))]
		LIGHT_AREA:
			marks = [_area("Light", points, _or(slot, light))]
		PATCH:
			var loop: PackedVector2Array = points.duplicate()
			loop.append(points[0])
			var accent: StringName = _or(slot, ACCENT)
			var edge: PartDetail = _stroke(
				"Patch edge", loop, ColorRamp.INK_SLOT, size * 0.8, 0.0, 0.0
			)
			var thread: PartDetail = _stroke(
				"Patch stitches", _inset(loop), ColorRamp.light_slot(accent), size * 0.5, 0.0, 0.0
			)
			thread.dash_length = maxf(size, 0.7)
			var cloth: PartDetail = _area("Patch", points, accent)
			for detail: PartDetail in [cloth, edge, thread]:
				detail.smoothing = 0
			marks = [cloth, edge, thread]
	return marks


static func _or(chosen: StringName, fallback: StringName) -> StringName:
	return chosen if chosen != &"" else fallback


static func _stroke(
	title: String,
	points: PackedVector2Array,
	slot: StringName,
	width: float,
	taper_start: float = 0.4,
	taper_end: float = 0.5
) -> PartDetail:
	var detail: PartDetail = PartDetail.new()
	detail.resource_name = title
	detail.points = points
	detail.color_slot = slot
	detail.line_width = snappedf(width, 0.05)
	detail.taper_start = taper_start
	detail.taper_end = taper_end
	return detail


static func _area(title: String, points: PackedVector2Array, slot: StringName) -> PartDetail:
	var detail: PartDetail = PartDetail.new()
	detail.resource_name = title
	detail.points = points
	detail.color_slot = slot
	detail.smoothing = 1
	return detail


## Moves [param points] toward the front of the part by [param pixels].
static func _shifted(
	part: FilledPart, points: PackedVector2Array, pixels: float
) -> PackedVector2Array:
	var moved: PackedVector2Array = []
	for point: Vector2 in points:
		var place: Vector2 = PartSurface.from_detail(part, point) + Vector2(pixels, 0.0)
		moved.append(PartSurface.to_detail(part, place))
	return moved


## Returns a loop a little inside [param loop].
static func _inset(loop: PackedVector2Array) -> PackedVector2Array:
	var center: Vector2 = Vector2.ZERO
	for index: int in loop.size() - 1:
		center += loop[index] / (loop.size() - 1)
	var inside: PackedVector2Array = []
	for point: Vector2 in loop:
		inside.append(point.lerp(center, 0.22))
	return inside
