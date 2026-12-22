@tool
extends Node2D
## The paint brush and the eraser: shows how wide they are, follows the mouse or a drawing
## tablet's pen, and hands over each finished stroke with its pressures.

const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)
const RING_COLOR: Color = Color(1.0, 1.0, 1.0, 0.9)
const RING_SHADE: Color = Color(0.0, 0.0, 0.0, 0.6)
const ERASER_COLOR: Color = Color(1.0, 0.5, 0.45, 0.45)
## How far the stroke's points may stray from the drawn line, in screen pixels.
const TOLERANCE_PIXELS: float = 1.0
## A pen's pressure may differ this much from a stroke's points before it gets another one.
const PRESSURE_STEP: float = 0.12

## Called with the world position when a stroke begins.
var on_started: Callable
## Called with a stroke's points in the preview's world, and the pressure at each.
var on_stroke: Callable
## Called like [member on_stroke] while drawing. Returns the [PaintMesh] to show, in the
## preview's world. Without it, the stroke is shown as wide as the brush.
var look: Callable
## Width of the brush, in the preview's world.
var size: float = 4.0

var _line: PackedVector2Array = []
var _pressures: PackedFloat32Array = []
var _mouse: Vector2 = Vector2.INF


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


## Handles a mouse event at [param world]. Returns true if the event was used.
func handle_mouse(event: InputEvent, world: Vector2) -> bool:
	_mouse = world
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			begin(world)
		else:
			finish()
		return true
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and not _line.is_empty():
		# A mouse has no pressure, which Godot reports as 0.
		add_point(world, motion.pressure if motion.pressure > 0.0 else 1.0)
		return true
	return false


## Starts a stroke at [param world]. With [method add_point] and [method finish], anything
## that can draw may use the brush.
func begin(world: Vector2) -> void:
	if on_started.is_valid():
		on_started.call(world)
	_line = [world]
	_pressures = [1.0]


func add_point(world: Vector2, pressure: float) -> void:
	if _line.is_empty() or _line[-1].distance_to(world) < _pixel() * 0.5:
		return
	if _line.size() == 1:
		_pressures[0] = pressure
	_line.append(world)
	_pressures.append(pressure)


func finish() -> void:
	if _line.is_empty():
		return
	var stroke: Array = _tidied()
	_line = []
	_pressures = []
	if on_stroke.is_valid():
		on_stroke.call(stroke[0], stroke[1])


## Forgets a stroke that was begun.
func cancel() -> void:
	_line = []
	_pressures = []


## Returns [points, pressures] of the stroke with only the points it needs.
func _tidied() -> Array:
	if _line.size() == 1:
		# A click leaves a dab.
		var half: Vector2 = Vector2(size * 0.3, 0.0)
		return [PackedVector2Array([_line[0] - half, _line[0] + half]), _pressures + _pressures]
	var kept: PackedVector2Array = PartSurface.simplified(_line, TOLERANCE_PIXELS * _pixel())
	var points: PackedVector2Array = []
	var touches: PackedFloat32Array = []
	var next: int = 0
	for index: int in _line.size():
		var needed: bool = next < kept.size() and _line[index] == kept[next]
		if needed:
			next += 1
		if needed or absf(_pressures[index] - touches[-1]) > PRESSURE_STEP:
			points.append(_line[index])
			touches.append(_pressures[index])
	return [points, touches]


## Returns the size of a screen pixel in the preview's world.
func _pixel() -> float:
	return 1.0 / maxf(get_viewport().get_canvas_transform().get_scale().x, 0.01)


func _draw() -> void:
	if _line.size() > 1:
		if look.is_valid():
			var stroke: Array = _tidied()
			var mesh: PaintMesh = look.call(stroke[0], stroke[1])
			if mesh != null:
				mesh.draw(self)
		else:
			draw_polyline(_line, ERASER_COLOR, size)
			for end: Vector2 in [_line[0], _line[-1]]:
				draw_circle(end, size * 0.5, ERASER_COLOR)
	if _mouse != Vector2.INF:
		var radius: float = maxf(size * 0.5, _pixel() * 1.5)
		draw_arc(_mouse, radius + _pixel(), 0.0, TAU, 48, RING_SHADE, _pixel(), true)
		draw_arc(_mouse, radius, 0.0, TAU, 48, RING_COLOR, _pixel(), true)
