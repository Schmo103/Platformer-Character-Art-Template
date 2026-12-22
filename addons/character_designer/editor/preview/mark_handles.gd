@tool
extends Node2D
## Handles for the ink marks (painted details) of the selected part, used while the
## designer's Ink tab is open.
##
## Click a mark to select it, drag its points to reshape it, or drag the line itself to move
## all of it. Ctrl+click adds a point and Shift+click removes one. Clicking another part
## selects that part.

## Emitted when a mark is clicked, or null when the click missed them all.
signal mark_clicked(mark: PartDetail)
## Emitted when another part is clicked.
signal part_clicked(part: BodyPart)

const EditHistory: GDScript = preload(
	"res://addons/character_designer/editor/tools/edit_history.gd"
)
const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)
const PART_COLOR: Color = Color(0.3, 0.9, 1.0, 0.7)
const MARK_COLOR: Color = Color(1.0, 0.85, 0.25)
const HANDLE_PIXELS: float = 4.5
const GRAB_PIXELS: float = 8.0
## Drag index that stands for the whole mark.
const WHOLE: int = -1

## The character being edited.
var character: ProceduralCharacter2D
## Undo history to record edits in. Without one, edits are made directly.
var undo_redo: EditorUndoRedoManager
## The part whose marks can be clicked, or null.
var part: FilledPart:
	set(value):
		if value != part:
			mark = null
		part = value
## The mark whose points are shown, or null.
var mark: PartDetail

var _dragging: bool = false
var _drag_index: int = WHOLE
var _drag_from: Vector2
var _points_before: PackedVector2Array = []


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
			return _press(world, button.ctrl_pressed, button.shift_pressed)
		return _release()
	if event is InputEventMouseMotion and _dragging:
		_drag_to(world)
		return true
	return false


func _press(world: Vector2, adding: bool, removing: bool) -> bool:
	var grab: float = GRAB_PIXELS * _pixel()
	if mark != null:
		var line: PackedVector2Array = _in_world(mark)
		var index: int = _point_at(line, world, grab)
		if index != WHOLE and removing:
			_remove_point(index)
			return true
		if index == WHOLE and adding:
			_insert_point(line, world)
			return true
		if index != WHOLE:
			_start_drag(world, index)
			return true
	var clicked: PartDetail = _mark_at(world, grab)
	if clicked != null:
		mark = clicked
		mark_clicked.emit(clicked)
		_start_drag(world, WHOLE)
		return true
	mark = null
	mark_clicked.emit(null)
	var other: BodyPart = PartSurface.part_at(character, world)
	if other != null and other != part:
		part_clicked.emit(other)
	return other != null


func _start_drag(world: Vector2, index: int) -> void:
	_dragging = true
	_drag_index = index
	_drag_from = world
	_points_before = mark.points.duplicate()


func _drag_to(world: Vector2) -> void:
	var to_part: Transform2D = PartSurface.transform_of(character, part).affine_inverse()
	var step: Vector2 = to_part * world - to_part * _drag_from
	var moved: PackedVector2Array = _points_before.duplicate()
	for index: int in moved.size():
		if _drag_index == WHOLE or index == _drag_index:
			var place: Vector2 = PartSurface.from_detail(part, moved[index]) + step
			moved[index] = PartSurface.to_detail(part, place)
	mark.points = moved


func _release() -> bool:
	if not _dragging:
		return false
	_dragging = false
	var moved: PackedVector2Array = mark.points
	if moved != _points_before:
		mark.points = _points_before
		_commit("Move ink mark", moved)
	return true


func _remove_point(index: int) -> void:
	if mark.points.size() <= (2 if mark.line_width > 0.0 else 3):
		return
	var fewer: PackedVector2Array = mark.points.duplicate()
	fewer.remove_at(index)
	_commit("Remove ink point", fewer)


func _insert_point(line: PackedVector2Array, world: Vector2) -> void:
	var best_index: int = 0
	var best_distance: float = INF
	var pairs: int = line.size() - 1 if mark.line_width > 0.0 else line.size()
	for index: int in pairs:
		var distance: float = _distance_to_segment(
			world, line[index], line[(index + 1) % line.size()]
		)
		if distance < best_distance:
			best_distance = distance
			best_index = index + 1
	var more: PackedVector2Array = mark.points.duplicate()
	var local: Vector2 = PartSurface.transform_of(character, part).affine_inverse() * world
	more.insert(best_index, PartSurface.to_detail(part, local))
	_commit("Add ink point", more)


func _commit(action: String, points: PackedVector2Array) -> void:
	EditHistory.commit(undo_redo, action, character.definition, [[mark, &"points", points]])


func _point_at(line: PackedVector2Array, world: Vector2, grab: float) -> int:
	for index: int in line.size():
		if line[index].distance_to(world) <= grab:
			return index
	return WHOLE


## Returns the mark drawn nearest to [param world], the top one first, or null. Lines win
## over areas, which usually lie below them.
func _mark_at(world: Vector2, grab: float) -> PartDetail:
	if part == null:
		return null
	var best: PartDetail = null
	var best_distance: float = grab
	var area: PartDetail = null
	for detail: PartDetail in part.details:
		if detail == null or detail.points.size() < 2:
			continue
		var line: PackedVector2Array = _in_world(detail)
		if detail.line_width <= 0.0:
			if line.size() > 2 and Geometry2D.is_point_in_polygon(world, line):
				area = detail
			continue
		for index: int in line.size() - 1:
			var distance: float = _distance_to_segment(world, line[index], line[index + 1])
			if distance <= best_distance:
				best_distance = distance
				best = detail
	return best if best != null else area


func _in_world(detail: PartDetail) -> PackedVector2Array:
	var place: Transform2D = PartSurface.transform_of(character, part)
	var line: PackedVector2Array = []
	for point: Vector2 in detail.points:
		line.append(place * PartSurface.from_detail(part, point))
	return line


func _distance_to_segment(point: Vector2, a: Vector2, b: Vector2) -> float:
	return Geometry2D.get_closest_point_to_segment(point, a, b).distance_to(point)


## Returns the size of a screen pixel in the preview's world.
func _pixel() -> float:
	return 1.0 / maxf(get_viewport().get_canvas_transform().get_scale().x, 0.01)


func _draw() -> void:
	if character == null or character.definition == null or part == null:
		return
	var outline: PackedVector2Array = (
		PartSurface.transform_of(character, part) * PartSurface.outline_of(part)
	)
	if outline.size() > 2:
		outline.append(outline[0])
		draw_polyline(outline, PART_COLOR, _pixel() * 1.5, true)
	if mark == null or mark.points.size() < 2:
		return
	var line: PackedVector2Array = _in_world(mark)
	draw_polyline(line, MARK_COLOR, _pixel() * 1.5, true)
	for point: Vector2 in line:
		draw_circle(point, HANDLE_PIXELS * _pixel(), MARK_COLOR)
