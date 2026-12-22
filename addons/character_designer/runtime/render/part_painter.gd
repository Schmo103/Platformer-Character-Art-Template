class_name PartPainter
extends RefCounted
## Paints a [FilledPart]: fill, soft shade, shadow and light bands, details and outline.
## Shared by the shape, bend and cloth renderers so every part looks alike.

## Size of the pieces a pattern is cut into, so that it bends with the part.
const PATTERN_CELL: float = 7.0

## Colors of one [FilledPart], read from a [Palette].
var fill: Color = Color.WHITE
var shade: Color = Color.WHITE
var outline: Color = Color.BLACK

var _part: FilledPart
var _style: ArtStyle
var _shade_amount: float = 0.0
var _shade_direction: Vector2 = Vector2.DOWN
var _shadow: Color = Color.TRANSPARENT
var _light: Color = Color.TRANSPARENT
var _detail_colors: PackedColorArray = []


## Reads the colors and shading settings of [param part] from [param palette], and what
## [param style] keeps of them.
func setup(part: FilledPart, palette: Palette, style: ArtStyle = null) -> void:
	_part = part
	_style = style
	fill = _color(palette, part.color_slot, Color.WHITE)
	outline = _color(palette, part.outline_slot, Color.BLACK)
	shade = _color(palette, part.shade_slot, fill)
	_shadow = _color(palette, part.shadow_slot, Color.TRANSPARENT)
	_light = _color(palette, part.light_slot, Color.TRANSPARENT)
	_shade_amount = part.shade_amount if palette != null and part.shade_slot != &"" else 0.0
	_shade_direction = part.shade_direction.normalized()
	if _shade_direction == Vector2.ZERO:
		_shade_direction = Vector2.DOWN
	if style != null and not style.keep_shading:
		_shade_amount = 0.0
		_shadow = Color.TRANSPARENT
		_light = Color.TRANSPARENT
	_detail_colors.clear()
	for detail: PartDetail in part.details:
		var color: Color = Color.TRANSPARENT
		if detail != null:
			color = _color(palette, detail.color_slot, Color.WHITE)
			color = over_fill(color, detail.opacity)
		_detail_colors.append(color)
	if style != null and part.hidden_in_shadow > 0.0:
		_sink_into_shadow(style.shadow_color, part.hidden_in_shadow)


## Returns [param color] made see-through. With an [ArtStyle] parts are drawn solid, so
## there it is mixed with the fill instead.
func over_fill(color: Color, opacity: float) -> Color:
	if _style != null:
		return fill.lerp(color, opacity)
	return Color(color, color.a * opacity)


func _sink_into_shadow(shadow: Color, amount: float) -> void:
	fill = fill.lerp(shadow, amount)
	shade = shade.lerp(shadow, amount)
	outline = outline.lerp(shadow, amount)
	for index: int in _detail_colors.size():
		_detail_colors[index] = _detail_colors[index].lerp(shadow, amount)


## Paints the whole part once, in its rest shape, whose outline is [param points]. For
## parts that keep their shape or whose painted points are simply moved along with it.
func paint(points: PackedVector2Array, feather: float) -> PaintMesh:
	return PaintCache.fetch(["part", points, feather, get_look()], _paint.bind(points, feather))


## Returns everything but the shape that decides how the part is painted, for
## [method PaintCache.fetch].
func get_look() -> Array:
	var look: Array = [
		fill,
		shade,
		outline,
		_shadow,
		_light,
		_shade_amount,
		_shade_direction,
		_part.shadow_size,
		_part.light_size,
		_part.outline_width,
		_part.outline_variation,
		_detail_colors,
		_style == null or _style.keep_outlines,
	]
	for detail: PartDetail in _part.details:
		if detail != null and (_style == null or _style.shows_detail(detail)):
			look.append(PaintCache.settings_of(detail))
		else:
			look.append(null)
	return look


func _paint(points: PackedVector2Array, feather: float) -> PaintMesh:
	var mesh: PaintMesh = PaintMesh.new()
	if points.size() < 3:
		return mesh
	var unmoved: Callable = func(corners: PackedVector2Array) -> PackedVector2Array: return corners
	_paint_area(mesh, points, _shade_direction, feather)
	_paint_details(mesh, points, unmoved, feather)
	_paint_outline(mesh, points, _shade_direction, feather)
	return mesh


## Draws the area of a part that changes shape, with its outline now at the closed
## [param points], on [param canvas]. It is shaded along the part's shade direction turned by
## [param turn]. [param painted_points] is the outline at rest. Its details, from
## [method paint_details], and [method draw_outline] go on top.
func draw_area(
	canvas: CanvasItem, points: PackedVector2Array, turn: float, painted_points: PackedVector2Array
) -> void:
	if points.size() < 3:
		return
	var feather: float = SoftBrush.feather_on(canvas)
	var direction: Vector2 = _shade_direction.rotated(turn)
	var area: PaintMesh = PaintMesh.new()
	_paint_area(area, points, direction, feather)
	var painted: PackedVector2Array = area.points
	# The fill has every outline point twice: on the edge and where the edge has faded out.
	if painted.size() == painted_points.size() * 2:
		painted = painted_points + painted_points
	area.draw(canvas, area.points, painted)


## Draws the outline of the same part.
func draw_outline(canvas: CanvasItem, points: PackedVector2Array, turn: float) -> void:
	if not has_outline() or points.size() < 3:
		return
	var line: PaintMesh = PaintMesh.new()
	var feather: float = SoftBrush.feather_on(canvas)
	_paint_outline(line, points, _shade_direction.rotated(turn), feather)
	line.draw(canvas)


## Returns whether the part gets an outline.
func has_outline() -> bool:
	return _part.outline_width > 0.0 and (_style == null or _style.keep_outlines)


## Paints only the part's details, in its rest shape, whose outline is [param area]. Moving
## their points with the part is far quicker than painting them every frame.
## [param place] moves a detail's corner points into the space of [param area].
func paint_details(area: PackedVector2Array, place: Callable, feather: float) -> PaintMesh:
	var mesh: PaintMesh = PaintMesh.new()
	_paint_details(mesh, area, place, feather)
	return mesh


## Splits an outline that crosses itself, as folded cloth's does, into pieces that can each
## be filled. An outline that doesn't is returned whole.
static func fillable_pieces(points: PackedVector2Array) -> Array[PackedVector2Array]:
	var pieces: Array[PackedVector2Array] = []
	if not Geometry2D.triangulate_polygon(points).is_empty():
		pieces.append(points)
		return pieces
	for piece: PackedVector2Array in Geometry2D.merge_polygons(points, PackedVector2Array()):
		if not Geometry2D.triangulate_polygon(piece).is_empty():
			pieces.append(piece)
	return pieces


## Returns one color per point, fading from the fill to the shade color along
## [param direction]. The fade spans [param whole], the outline the points are a piece of.
## Returns a single color for a flat part.
func shade_colors(
	points: PackedVector2Array, direction: Vector2, whole: PackedVector2Array
) -> PackedColorArray:
	if _shade_amount <= 0.0:
		return [fill]
	var lowest: float = INF
	var highest: float = -INF
	for point: Vector2 in whole:
		lowest = minf(lowest, point.dot(direction))
		highest = maxf(highest, point.dot(direction))
	var span: float = maxf(highest - lowest, 0.001)
	var start: float = 1.0 - _shade_amount
	var colors: PackedColorArray = []
	for point: Vector2 in points:
		var along: float = (point.dot(direction) - lowest) / span
		colors.append(fill.lerp(shade, smoothstep(start, 1.0, along)))
	return colors


## Returns the outline's width at each point: heavier where the outline faces along
## [param direction], into the shade, and lighter where it faces the light.
func outline_widths(points: PackedVector2Array, direction: Vector2) -> PackedFloat32Array:
	var widths: PackedFloat32Array = []
	var normals: PackedVector2Array = SoftBrush.outward_normals(points)
	for normal: Vector2 in normals:
		var facing: float = normal.normalized().dot(direction)
		widths.append(_part.outline_width * (1.0 + _part.outline_variation * facing))
	return widths


func _paint_area(
	mesh: PaintMesh, points: PackedVector2Array, direction: Vector2, feather: float
) -> void:
	if not SoftBrush.fill(mesh, points, shade_colors(points, direction, points), feather):
		for piece: PackedVector2Array in fillable_pieces(points):
			SoftBrush.fill(mesh, piece, shade_colors(piece, direction, points), feather)
	_paint_band(mesh, points, direction * _part.shadow_size, _shadow, feather)
	_paint_band(mesh, points, -direction * _part.light_size, _light, feather)


func _paint_outline(
	mesh: PaintMesh, points: PackedVector2Array, direction: Vector2, feather: float
) -> void:
	if has_outline():
		var widths: PackedFloat32Array = outline_widths(points, direction)
		SoftBrush.stroke(mesh, points, widths, outline, feather, true)


func _paint_details(
	mesh: PaintMesh, area: PackedVector2Array, place: Callable, feather: float
) -> void:
	for index: int in _part.details.size():
		var detail: PartDetail = _part.details[index]
		if detail == null or not detail.is_drawable():
			continue
		if _style != null and not _style.shows_detail(detail):
			continue
		var corners: PackedVector2Array = place.call(detail.points)
		var first: int = mesh.triangles.size()
		mesh.use_texture(detail.texture)
		if detail.texture != null:
			_paint_texture(mesh, detail, corners, area, _detail_colors[index])
		else:
			_paint_detail(mesh, detail, corners, area, _detail_colors[index], feather)
		for hole: PackedVector2Array in detail.erased:
			mesh.cut_out(first, place.call(hole))
	mesh.use_texture(null)


## Paints the edge of [param points] that faces along [param reach], as deep as it is long:
## what is left of the shape when a copy of it is moved away from that edge.
func _paint_band(
	mesh: PaintMesh, points: PackedVector2Array, reach: Vector2, color: Color, feather: float
) -> void:
	if color.a <= 0.0 or reach == Vector2.ZERO:
		return
	var moved: PackedVector2Array = Transform2D(0.0, -reach) * points
	for band: PackedVector2Array in Geometry2D.clip_polygons(points, moved):
		if not Geometry2D.is_polygon_clockwise(band):
			SoftBrush.fill(mesh, band, [color], feather)


func _paint_detail(
	mesh: PaintMesh,
	detail: PartDetail,
	corners: PackedVector2Array,
	area: PackedVector2Array,
	color: Color,
	feather: float
) -> void:
	if detail.line_width <= 0.0:
		var patch: PackedVector2Array = ShapeSmoothing.smooth_closed(corners, detail.smoothing)
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(patch, area):
			SoftBrush.fill(mesh, piece, [color], feather)
		return
	var line: PackedVector2Array = ShapeSmoothing.smooth_open(corners, detail.smoothing)
	var strokes: Array[PackedVector2Array] = [line]
	if detail.dash_length > 0.0:
		strokes = SoftBrush.dashes(line, detail.dash_length)
	for stroke: PackedVector2Array in strokes:
		var widths: PackedFloat32Array = SoftBrush.tapered_widths(
			stroke, detail.line_width, detail.taper_start, detail.taper_end
		)
		SoftBrush.stroke(mesh, stroke, widths, color, feather)


## Paints a brush stroke or a pattern, kept inside [param area].
func _paint_texture(
	mesh: PaintMesh,
	detail: PartDetail,
	corners: PackedVector2Array,
	area: PackedVector2Array,
	color: Color
) -> void:
	if detail.line_width <= 0.0:
		var patches: Array[PackedVector2Array] = [area]
		if not corners.is_empty():
			patches = Geometry2D.intersect_polygons(
				ShapeSmoothing.smooth_closed(corners, detail.smoothing), area
			)
		for patch: PackedVector2Array in patches:
			SoftBrush.pattern(
				mesh, patch, color, detail.texture_size, detail.texture_angle, PATTERN_CELL
			)
		return
	var first: int = mesh.triangles.size()
	var line: PackedVector2Array = ShapeSmoothing.smooth_open(corners, detail.smoothing)
	var widths: PackedFloat32Array = SoftBrush.tapered_widths(
		line, detail.line_width, detail.taper_start, detail.taper_end
	)
	var pressures: PackedFloat32Array = detail.pressures_along(line.size())
	for index: int in widths.size():
		widths[index] *= lerpf(1.0, pressures[index], detail.pressure_on_width)
	SoftBrush.ribbon(mesh, line, widths, pressures, color, detail.texture_size)
	mesh.keep_inside(first, area)


static func _color(palette: Palette, slot: StringName, fallback: Color) -> Color:
	return palette.get_color(slot) if palette != null and slot != &"" else fallback
