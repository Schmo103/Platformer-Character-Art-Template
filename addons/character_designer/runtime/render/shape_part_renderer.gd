@tool
class_name ShapePartRenderer
extends Node2D
## Draws one [ShapePart] as a filled, outlined, smoothed shape, with an optional soft
## shade blended toward one side.

var _outline: PackedVector2Array = []
var _fill_color: Color = Color.WHITE
var _outline_color: Color = Color.BLACK
var _outline_width: float = 0.0
var _vertex_colors: PackedColorArray = []


## Copies what is needed from [param part] and [param palette] and redraws.
func setup(part: ShapePart, palette: Palette) -> void:
	position = part.offset
	rotation = part.rotation
	z_index = part.z_index
	visible = part.visible
	_outline = ShapeSmoothing.smooth_closed(part.points, part.smoothing)
	_outline_width = part.outline_width
	_fill_color = palette.get_color(part.color_slot) if palette != null else Color.WHITE
	_outline_color = palette.get_color(part.outline_slot) if palette != null else Color.BLACK
	_vertex_colors = _shade_colors(part, palette)
	queue_redraw()


func _draw() -> void:
	if _outline.size() < 3:
		return
	if Geometry2D.triangulate_polygon(_outline).is_empty():
		return
	if _vertex_colors.size() == _outline.size():
		draw_polygon(_outline, _vertex_colors)
	else:
		draw_colored_polygon(_outline, _fill_color)
	if _outline_width > 0.0:
		var loop: PackedVector2Array = _outline.duplicate()
		loop.append(_outline[0])
		draw_polyline(loop, _outline_color, _outline_width, true)


## Returns one color per outline point, fading from the fill to the shade color along
## the shade direction. Returns an empty array for a flat shape.
func _shade_colors(part: ShapePart, palette: Palette) -> PackedColorArray:
	if palette == null or part.shade_slot == &"" or part.shade_amount <= 0.0 or _outline.is_empty():
		return PackedColorArray()
	var shade: Color = palette.get_color(part.shade_slot)
	var direction: Vector2 = part.shade_direction.normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.DOWN
	var lowest: float = INF
	var highest: float = -INF
	for point: Vector2 in _outline:
		lowest = minf(lowest, point.dot(direction))
		highest = maxf(highest, point.dot(direction))
	var span: float = maxf(highest - lowest, 0.001)
	var start: float = 1.0 - part.shade_amount
	var colors: PackedColorArray = []
	for point: Vector2 in _outline:
		var along: float = (point.dot(direction) - lowest) / span
		colors.append(_fill_color.lerp(shade, smoothstep(start, 1.0, along)))
	return colors
