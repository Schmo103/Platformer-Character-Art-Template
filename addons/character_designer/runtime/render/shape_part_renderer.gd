@tool
class_name ShapePartRenderer
extends Node2D
## Draws one [ShapePart] as a filled, outlined, smoothed shape.

var _outline: PackedVector2Array = []
var _fill_color: Color = Color.WHITE
var _outline_color: Color = Color.BLACK
var _outline_width: float = 0.0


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
	queue_redraw()


func _draw() -> void:
	if _outline.size() < 3:
		return
	if Geometry2D.triangulate_polygon(_outline).is_empty():
		return
	draw_colored_polygon(_outline, _fill_color)
	if _outline_width > 0.0:
		var loop: PackedVector2Array = _outline.duplicate()
		loop.append(_outline[0])
		draw_polyline(loop, _outline_color, _outline_width, true)
