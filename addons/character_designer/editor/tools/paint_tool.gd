@tool
extends RefCounted
## Turns strokes of the designer's paint brushes into [PartDetail]s on a part, covers parts
## with patterns, and rubs paint out again. All lines are in the part's own space.

const ColorRamp: GDScript = preload("res://addons/character_designer/editor/tools/color_ramp.gd")
const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)
## What the names of painted details start with.
const NAME_START: String = "Paint: "
## Accent used by brushes that want one when no color is picked.
const ACCENT: StringName = &"gold"
## A stroke gets corners at least this often, as a share of its length, so that it can thin
## out and run dry evenly.
const LONGEST_STEP: float = 0.12
## Rubbing out leaves shapes along at most this many points of the eraser's path each.
const HOLE_POINTS: int = 8
## Godot rounds the ends of small shapes coarsely, so holes are made this many times larger.
const HOLE_SCALE: float = 16.0
## Scraps of paint smaller than this, in square pixels, count as rubbed out.
const SCRAP: float = 0.05


static func is_paint(detail: PartDetail) -> bool:
	return detail != null and detail.resource_name.begins_with(NAME_START)


## Returns the color [param brush] uses on [param part] when none is picked.
static func own_slot(brush: PaintBrush, part: FilledPart) -> StringName:
	match brush.tone:
		PaintBrush.Tone.SHADE:
			return ColorRamp.shade_slot(part.color_slot)
		PaintBrush.Tone.LIGHT:
			return ColorRamp.light_slot(part.color_slot)
		PaintBrush.Tone.BASE:
			return part.color_slot
		PaintBrush.Tone.ACCENT:
			return ACCENT
	return ColorRamp.INK_SLOT


## Returns a stroke of [param brush] along [param line], [param size] pixels wide.
## [param pressures] has one value for each point. [param slot] is its color, or empty for
## the brush's own.
static func stroke(
	brush: PaintBrush,
	part: FilledPart,
	line: PackedVector2Array,
	pressures: PackedFloat32Array,
	size: float,
	slot: StringName = &""
) -> PartDetail:
	var detail: PartDetail = PartDetail.new()
	detail.resource_name = NAME_START + brush.resource_name
	detail.texture = brush.texture
	detail.color_slot = slot if slot != &"" else own_slot(brush, part)
	detail.line_width = size
	detail.texture_size = size * brush.repeat
	detail.pressure_on_width = brush.pressure_on_width
	detail.taper_start = brush.taper_start
	detail.taper_end = brush.taper_end
	detail.smoothing = 2
	var length: float = 0.0
	for index: int in range(1, line.size()):
		length += line[index].distance_to(line[index - 1])
	var points: PackedVector2Array = []
	var touches: PackedFloat32Array = []
	var travelled: float = 0.0
	for index: int in line.size():
		var before: int = maxi(index - 1, 0)
		var gap: float = line[index].distance_to(line[before])
		var steps: int = maxi(ceili(gap / maxf(length * LONGEST_STEP, 0.01)), 1)
		for step: int in range(1 if index > 0 else steps, steps + 1):
			var share: float = float(step) / steps
			var along: float = (travelled + gap * share) / maxf(length, 0.01)
			var dry: float = 1.0 - brush.runs_dry * smoothstep(0.35, 1.0, along)
			points.append(
				PartSurface.to_detail(part, line[before].lerp(line[index], share)).snappedf(0.001)
			)
			touches.append(snappedf(lerpf(pressures[before], pressures[index], share) * dry, 0.01))
		travelled += gap
	detail.points = points
	detail.pressures = touches
	return detail


## Returns the details of [param part] with a pattern of [param brush] added. With an empty
## [param loop] it covers the whole part, below everything painted on it, and takes the
## place of the same pattern put there before. Otherwise it fills the loop.
static func with_pattern(
	brush: PaintBrush,
	part: FilledPart,
	loop: PackedVector2Array,
	size: float,
	angle: float,
	slot: StringName = &""
) -> Array[PartDetail]:
	var details: Array[PartDetail] = part.details.duplicate()
	var place: int = details.size()
	if loop.is_empty():
		details = without_cover(brush, part)
		place = 0
		while place < details.size() and details[place] != null and details[place].covers_part():
			place += 1
	var layer: PaintBrush = brush
	while layer != null:
		var detail: PartDetail = PartDetail.new()
		detail.resource_name = NAME_START + layer.resource_name
		detail.texture = layer.texture
		detail.texture_size = size
		detail.texture_angle = angle
		detail.smoothing = 1
		# A picked color is for the pattern itself. Its glints keep their own.
		detail.color_slot = slot if slot != &"" and layer == brush else own_slot(layer, part)
		var points: PackedVector2Array = []
		for point: Vector2 in loop:
			points.append(PartSurface.to_detail(part, point).snappedf(0.001))
		detail.points = points
		details.insert(place, detail)
		place += 1
		layer = layer.companion
	return details


## Returns the details of [param part] without the pattern of [param brush] that covers all
## of it.
static func without_cover(brush: PaintBrush, part: FilledPart) -> Array[PartDetail]:
	var names: Array[String] = []
	var layer: PaintBrush = brush
	while layer != null:
		names.append(NAME_START + layer.resource_name)
		layer = layer.companion
	return part.details.filter(
		func(detail: PartDetail) -> bool:
			return detail == null or not (detail.covers_part() and detail.resource_name in names)
	)


## Returns the details of [param part] with everything within [param radius] of [param path]
## rubbed out. Details that are only touched are copied, so the old ones stay as they are.
static func erased(part: FilledPart, path: PackedVector2Array, radius: float) -> Array[PartDetail]:
	var holes: Array[PackedVector2Array] = _holes_along(path, radius)
	var details: Array[PartDetail] = []
	for detail: PartDetail in part.details:
		if detail == null or not detail.is_drawable():
			details.append(detail)
			continue
		var areas: Array[PackedVector2Array] = _areas_of(detail, part)
		var touching: Array[PackedVector2Array] = holes.filter(
			func(hole: PackedVector2Array) -> bool:
				return areas.any(
					func(area: PackedVector2Array) -> bool:
						return not Geometry2D.intersect_polygons(area, hole).is_empty()
				)
		)
		if touching.is_empty():
			details.append(detail)
			continue
		var rubbed: PartDetail = detail.duplicate()
		rubbed.erased = detail.erased.duplicate()
		for hole: PackedVector2Array in touching:
			var corners: PackedVector2Array = []
			for point: Vector2 in hole:
				corners.append(PartSurface.to_detail(part, point).snappedf(0.001))
			rubbed.erased.append(corners)
		if _is_left(rubbed, areas, part):
			details.append(rubbed)
	return details


## Returns the shapes an eraser [param radius] pixels wide leaves along [param path].
static func _holes_along(path: PackedVector2Array, radius: float) -> Array[PackedVector2Array]:
	var line: PackedVector2Array = path
	if line.size() == 1:
		line = [path[0], path[0] + Vector2(0.01, 0.0)]
	var larger: Transform2D = Transform2D().scaled(Vector2.ONE * HOLE_SCALE)
	var holes: Array[PackedVector2Array] = []
	for start: int in range(0, line.size() - 1, HOLE_POINTS - 1):
		for hole: PackedVector2Array in Geometry2D.offset_polyline(
			larger * line.slice(start, start + HOLE_POINTS),
			radius * HOLE_SCALE,
			Geometry2D.JOIN_ROUND,
			Geometry2D.END_ROUND
		):
			if not Geometry2D.is_polygon_clockwise(hole):
				var shape: PackedVector2Array = larger.affine_inverse() * hole
				holes.append(PartSurface.simplified_loop(shape, radius * 0.015))
	return holes


## Returns the shapes [param detail] covers, before anything was rubbed out of it.
static func _areas_of(detail: PartDetail, part: FilledPart) -> Array[PackedVector2Array]:
	if detail.covers_part():
		return [PartSurface.outline_of(part)]
	var corners: PackedVector2Array = []
	for point: Vector2 in detail.points:
		corners.append(PartSurface.from_detail(part, point))
	if detail.line_width <= 0.0:
		return [ShapeSmoothing.smooth_closed(corners, detail.smoothing)]
	return Geometry2D.offset_polyline(
		ShapeSmoothing.smooth_open(corners, detail.smoothing), detail.line_width * 0.5
	)


## Whether any of [param areas] is left once everything rubbed out of [param detail] is gone.
static func _is_left(
	detail: PartDetail, areas: Array[PackedVector2Array], part: FilledPart
) -> bool:
	var left: Array[PackedVector2Array] = areas
	for hole: PackedVector2Array in detail.erased:
		var shape: PackedVector2Array = []
		for point: Vector2 in hole:
			shape.append(PartSurface.from_detail(part, point))
		var pieces: Array[PackedVector2Array] = []
		for area: PackedVector2Array in left:
			for piece: PackedVector2Array in Geometry2D.clip_polygons(area, shape):
				if Geometry2D.is_polygon_clockwise(piece):
					# The hole is inside, so there is paint all around it.
					return true
				if PartSurface.area_of(piece) > SCRAP:
					pieces.append(piece)
		left = pieces
	return not left.is_empty()
