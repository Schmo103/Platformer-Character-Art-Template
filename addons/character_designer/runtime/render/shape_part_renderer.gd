@tool
class_name ShapePartRenderer
extends Node2D
## Draws one [ShapePart] on its bone as a filled, outlined, smoothed shape, with an
## optional soft shade blended toward one side.

var _outline: PackedVector2Array = []
var _painter: PartPainter = PartPainter.new()


## Copies what is needed from [param part] and [param palette], in [param style], and redraws.
func setup(part: ShapePart, palette: Palette, style: ArtStyle = null) -> void:
	position = part.offset
	rotation = part.rotation
	visible = part.visible
	_outline = ShapeSmoothing.smooth_closed(part.points, part.smoothing)
	_painter.setup(part, palette, style)
	queue_redraw()


## Returns the middle of the shape.
func get_center() -> Vector2:
	return TurnView.center_of(_outline)


func _draw() -> void:
	_painter.paint(_outline, SoftBrush.feather_on(self)).draw(self)
