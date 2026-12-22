@tool
extends Node2D
## Pushes the outline of the selected part around, like clay. Whatever is under the round
## brush follows the mouse. Each push is one undo step.

## Emitted when another part is clicked.
signal part_clicked(part: BodyPart)

const EditHistory: GDScript = preload(
	"res://addons/character_designer/editor/tools/edit_history.gd"
)
const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)
const ShapeTool: GDScript = preload("res://addons/character_designer/editor/tools/shape_tool.gd")
const OUTLINE_COLOR: Color = Color(0.3, 0.9, 1.0, 0.8)
const RING_COLOR: Color = Color(1.0, 1.0, 1.0, 0.9)

## The character being edited.
var character: ProceduralCharacter2D
## Undo history to record pushes in. Without one, they are made directly.
var undo_redo: EditorUndoRedoManager
## The part that is pushed, or null.
var part: FilledPart
## Width of the brush, in the preview's world.
var size: float = 16.0

var _mouse: Vector2 = Vector2.INF
var _pushing: bool = false
## What the push has changed, as [object, property, value before].
var _before: Array[Array] = []


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


## Handles a mouse event at [param world]. Returns true if the event was used.
func handle_mouse(event: InputEvent, world: Vector2) -> bool:
	if character == null or character.definition == null:
		return false
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			return _press(world)
		return _release()
	if event is InputEventMouseMotion:
		if _pushing:
			_push(_mouse, world)
		_mouse = world
		return _pushing
	return false


func _press(world: Vector2) -> bool:
	_mouse = world
	var under: BodyPart = PartSurface.part_at(character, world)
	if part == null or not _reaches(world):
		if under is FilledPart and under != part:
			part_clicked.emit(under)
		return under != null
	_pushing = true
	_before = []
	if part is ShapePart:
		var shape: ShapePart = part as ShapePart
		var at: Vector2 = PartSurface.transform_of(character, part).affine_inverse() * world
		_before.append([shape, &"points", shape.points])
		shape.points = ShapeTool.with_corner_near(shape, at, size * 0.5)
	return true


## Whether the brush at [param world] touches the part.
func _reaches(world: Vector2) -> bool:
	var at: Vector2 = PartSurface.transform_of(character, part).affine_inverse() * world
	var outline: PackedVector2Array = PartSurface.outline_of(part)
	if Geometry2D.is_point_in_polygon(at, outline):
		return true
	for index: int in outline.size():
		var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(
			at, outline[index - 1], outline[index]
		)
		if nearest.distance_to(at) < size * 0.5:
			return true
	return false


func _push(from: Vector2, to: Vector2) -> void:
	var to_part: Transform2D = PartSurface.transform_of(character, part).affine_inverse()
	for change: Array in ShapeTool.pushed(
		part, to_part * from, size * 0.5, to_part.basis_xform(to - from)
	):
		if not _has_before(change[0], change[1]):
			_before.append([change[0], change[1], change[0].get(change[1])])
		change[0].set(change[1], change[2])


func _has_before(object: Object, property: StringName) -> bool:
	for change: Array in _before:
		if change[0] == object and change[1] == property:
			return true
	return false


func _release() -> bool:
	if not _pushing:
		return false
	_pushing = false
	var changes: Array[Array] = []
	for change: Array in _before:
		var pushed: Variant = change[0].get(change[1])
		if pushed != change[2]:
			changes.append([change[0], change[1], pushed])
		change[0].set(change[1], change[2])
	EditHistory.commit(undo_redo, "Push shape", character.definition, changes)
	return true


func _draw() -> void:
	if character == null or character.definition == null:
		return
	var pixel: float = 1.0 / maxf(get_viewport().get_canvas_transform().get_scale().x, 0.01)
	if part != null:
		var outline: PackedVector2Array = (
			PartSurface.transform_of(character, part) * PartSurface.outline_of(part)
		)
		if outline.size() > 2:
			outline.append(outline[0])
			draw_polyline(outline, OUTLINE_COLOR, pixel * 1.5, true)
	if _mouse != Vector2.INF:
		draw_arc(_mouse, size * 0.5, 0.0, TAU, 48, RING_COLOR, pixel, true)
