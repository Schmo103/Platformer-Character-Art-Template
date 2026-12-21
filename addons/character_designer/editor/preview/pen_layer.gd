@tool
extends Node2D
## Lets the user draw a line or a loop freehand over the character, and hands it to
## whoever asked for it as a few corner points.

## Emitted when the pen is put down, so that buttons that picked it up can pop out.
signal put_away

const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)
const COLOR: Color = Color(1.0, 0.35, 0.3)
const LINE_PIXELS: float = 2.0
## How far the corner points may stray from the drawn line, in screen pixels.
const TOLERANCE_PIXELS: float = 2.5
## Shorter lines than this are taken for a slip of the mouse, in screen pixels.
const SHORTEST_PIXELS: float = 6.0

var _on_drawn: Callable
var _closed: bool = false
var _line: PackedVector2Array = []


## Picks the pen up. [param on_drawn] is called with the corner points of every line, in the
## preview's world, until the pen is put down. With [param closed] lines are loops.
func pick_up(on_drawn: Callable, closed: bool) -> void:
	if is_held():
		put_down()
	_on_drawn = on_drawn
	_closed = closed


func put_down() -> void:
	_on_drawn = Callable()
	_line.clear()
	queue_redraw()
	put_away.emit()


func is_held() -> bool:
	return _on_drawn.is_valid()


## Handles a mouse event at [param world]. Returns true if the event was used.
func handle_mouse(event: InputEvent, world: Vector2) -> bool:
	if not is_held():
		return false
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null:
		if button.button_index != MOUSE_BUTTON_LEFT:
			return false
		if button.pressed:
			_line = [world]
		else:
			_finish_line()
		return true
	if event is InputEventMouseMotion and not _line.is_empty():
		_line.append(world)
		queue_redraw()
		return true
	return false


func _finish_line() -> void:
	var pixel: float = 1.0 / maxf(get_viewport().get_canvas_transform().get_scale().x, 0.01)
	var drawn: PackedVector2Array = _line
	_line = []
	queue_redraw()
	var size: Vector2 = PartSurface.bounds_of(drawn).size
	if maxf(size.x, size.y) < SHORTEST_PIXELS * pixel:
		return
	var corners: PackedVector2Array = _simplified(drawn, TOLERANCE_PIXELS * pixel)
	if not _closed or corners.size() >= 3:
		_on_drawn.call(corners)


func _simplified(drawn: PackedVector2Array, tolerance: float) -> PackedVector2Array:
	if not _closed:
		return PartSurface.simplified(drawn, tolerance)
	# A loop starts and ends in the same place, so it is simplified in two halves.
	var half: int = drawn.size() / 2
	var first: PackedVector2Array = PartSurface.simplified(drawn.slice(0, half + 1), tolerance)
	var second: PackedVector2Array = PartSurface.simplified(drawn.slice(half), tolerance)
	second.remove_at(0)
	var loop: PackedVector2Array = first + second
	if loop.size() > 3 and loop[0].distance_to(loop[loop.size() - 1]) < tolerance * 3.0:
		loop.remove_at(loop.size() - 1)
	return loop


func _draw() -> void:
	if _line.size() < 2:
		return
	var width: float = LINE_PIXELS / maxf(get_viewport().get_canvas_transform().get_scale().x, 0.01)
	draw_polyline(_line, COLOR, width, true)
	if _closed:
		draw_dashed_line(_line[_line.size() - 1], _line[0], COLOR, width * 0.6, width * 2.0)
