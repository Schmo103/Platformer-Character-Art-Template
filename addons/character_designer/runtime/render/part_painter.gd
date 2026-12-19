class_name PartPainter
extends RefCounted
## Draws the outline of a [FilledPart]: fill, soft shade and outline. Shared by the
## shape, bend and cloth renderers so every part looks alike.

## Colors of one [FilledPart], read from a [Palette].
var fill: Color = Color.WHITE
var shade: Color = Color.WHITE
var outline: Color = Color.BLACK
var outline_width: float = 0.0
var shade_amount: float = 0.0
var shade_direction: Vector2 = Vector2.DOWN


## Reads the colors and shading settings of [param part] from [param palette].
func setup(part: FilledPart, palette: Palette) -> void:
	fill = palette.get_color(part.color_slot) if palette != null else Color.WHITE
	outline = palette.get_color(part.outline_slot) if palette != null else Color.BLACK
	outline_width = part.outline_width
	var shaded: bool = palette != null and part.shade_slot != &""
	shade = palette.get_color(part.shade_slot) if shaded else fill
	shade_amount = part.shade_amount if shaded else 0.0
	shade_direction = part.shade_direction.normalized()
	if shade_direction == Vector2.ZERO:
		shade_direction = Vector2.DOWN


## Draws the closed [param points] on [param canvas], shaded along
## [member shade_direction] turned by [param turn].
func draw(canvas: CanvasItem, points: PackedVector2Array, turn: float = 0.0) -> void:
	if points.size() < 3:
		return
	if Geometry2D.triangulate_polygon(points).is_empty():
		_draw_crossing(canvas, points)
		return
	var colors: PackedColorArray = shade_colors(points, shade_direction.rotated(turn))
	if colors.is_empty():
		canvas.draw_colored_polygon(points, fill)
	else:
		canvas.draw_polygon(points, colors)
	if outline_width > 0.0:
		var loop: PackedVector2Array = points.duplicate()
		loop.append(points[0])
		canvas.draw_polyline(loop, outline, outline_width, true)


## Returns one color per point, fading from the fill to the shade color along
## [param direction]. Returns an empty array for a flat part.
func shade_colors(points: PackedVector2Array, direction: Vector2) -> PackedColorArray:
	if shade_amount <= 0.0 or points.is_empty():
		return PackedColorArray()
	var lowest: float = INF
	var highest: float = -INF
	for point: Vector2 in points:
		lowest = minf(lowest, point.dot(direction))
		highest = maxf(highest, point.dot(direction))
	var span: float = maxf(highest - lowest, 0.001)
	var start: float = 1.0 - shade_amount
	var colors: PackedColorArray = []
	for point: Vector2 in points:
		var along: float = (point.dot(direction) - lowest) / span
		colors.append(fill.lerp(shade, smoothstep(start, 1.0, along)))
	return colors


## Draws an outline that crosses itself, which cannot be filled in one piece, as an
## outlined strip so it never disappears.
func _draw_crossing(canvas: CanvasItem, points: PackedVector2Array) -> void:
	var loop: PackedVector2Array = points.duplicate()
	loop.append(points[0])
	if outline_width > 0.0:
		canvas.draw_polyline(loop, outline, outline_width * 2.0 + 2.0, true)
	canvas.draw_polyline(loop, fill, 2.0, true)
