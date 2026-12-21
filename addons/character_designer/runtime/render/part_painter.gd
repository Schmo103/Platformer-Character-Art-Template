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
	var direction: Vector2 = shade_direction.rotated(turn)
	var colors: PackedColorArray = shade_colors(points, direction)
	for piece: PackedVector2Array in fillable_pieces(points):
		if colors.is_empty():
			canvas.draw_colored_polygon(piece, fill)
		else:
			canvas.draw_polygon(piece, shade_colors(piece, direction, points))
	if outline_width > 0.0:
		var loop: PackedVector2Array = points.duplicate()
		loop.append(points[0])
		canvas.draw_polyline(loop, outline, outline_width, true)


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
## [param direction]. The fade spans [param whole], the outline the points are a piece of,
## or the points themselves if it is empty. Returns an empty array for a flat part.
func shade_colors(
	points: PackedVector2Array, direction: Vector2, whole: PackedVector2Array = PackedVector2Array()
) -> PackedColorArray:
	if shade_amount <= 0.0 or points.is_empty():
		return PackedColorArray()
	var lowest: float = INF
	var highest: float = -INF
	for point: Vector2 in points if whole.is_empty() else whole:
		lowest = minf(lowest, point.dot(direction))
		highest = maxf(highest, point.dot(direction))
	var span: float = maxf(highest - lowest, 0.001)
	var start: float = 1.0 - shade_amount
	var colors: PackedColorArray = []
	for point: Vector2 in points:
		var along: float = (point.dot(direction) - lowest) / span
		colors.append(fill.lerp(shade, smoothstep(start, 1.0, along)))
	return colors
