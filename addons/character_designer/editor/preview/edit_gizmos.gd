@tool
extends Node2D
## Handles for editing the character directly in the preview while in edit mode.
##
## Click a shape to select it.
## Drag a round handle to move a bone's pivot, a square handle to move a bone's tip.
## With a shape selected, drag its corner points; Ctrl+click adds a point on the nearest
## edge and Shift+click removes the point under the mouse. With a cloth selected, drag
## the ends of its pinned edge, or the hem handle to set how far and which way it hangs.
## Every drag is one undo step.

## Emitted when a shape is clicked away from any handle.
signal part_clicked(part: BodyPart)

const JOINT_COLOR: Color = Color(1.0, 0.75, 0.2)
const TIP_COLOR: Color = Color(1.0, 0.45, 0.2)
const POINT_COLOR: Color = Color(0.3, 0.9, 1.0)
const CLOTH_COLOR: Color = Color(0.85, 0.5, 1.0)
## Drag property that stands for a cloth's length and hang direction together.
const HEM: StringName = &"hem"
const HANDLE_PIXELS: float = 5.0
const GRAB_PIXELS: float = 9.0

## The character being edited.
var character: ProceduralCharacter2D
## Undo history to record edits in. Without one, edits are made directly.
var undo_redo: EditorUndoRedoManager
## The shape whose points are shown, or null.
var selected_shape: ShapePart
## The cloth whose handles are shown, or null.
var selected_cloth: ClothPart

var _drag_target: Resource
var _drag_property: StringName = &""
var _drag_index: int = -1
var _drag_start: Variant


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


## Handles a mouse event at [param world] (a point in the preview's world).
## Returns true if the event was used.
func handle_mouse(event: InputEvent, world: Vector2) -> bool:
	if character == null or character.definition == null:
		return false
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event as InputEventMouseButton
		if button.button_index != MOUSE_BUTTON_LEFT:
			return false
		if button.pressed:
			return _press(world, button.ctrl_pressed, button.shift_pressed)
		return _release()
	if event is InputEventMouseMotion and _drag_target != null:
		_drag_to(world)
		return true
	return false


func _press(world: Vector2, adding: bool, removing: bool) -> bool:
	var grab: float = GRAB_PIXELS / _zoom()
	if selected_shape != null and _press_shape_point(world, grab, adding, removing):
		return true
	var handle: Array = _cloth_handle_at(world, grab) if selected_cloth != null else []
	if handle.is_empty():
		handle = _bone_handle_at(world, grab)
	if not handle.is_empty():
		_start_drag(handle[0], handle[1], -1)
		return true
	var clicked: BodyPart = _shape_at(world)
	if clicked != null:
		part_clicked.emit(clicked)
	return clicked != null


## Drags, adds or removes a point of the selected shape. Returns true if one was used.
func _press_shape_point(world: Vector2, grab: float, adding: bool, removing: bool) -> bool:
	var index: int = _shape_point_at(world, grab)
	if removing and index >= 0 and selected_shape.points.size() > 3:
		var fewer: PackedVector2Array = selected_shape.points.duplicate()
		fewer.remove_at(index)
		_commit("Remove shape point", selected_shape, &"points", selected_shape.points, fewer)
		return true
	if adding:
		_insert_shape_point(world)
		return true
	if index >= 0:
		_start_drag(selected_shape, &"points", index)
		return true
	return false


## Returns [bone, property] for the handle under [param world], or an empty array.
## Pivots win over tips, since a tip often sits on a child bone's pivot.
func _bone_handle_at(world: Vector2, grab: float) -> Array:
	for property: StringName in [&"rest_position", &"tip"]:
		for bone: BoneDefinition in character.definition.rig.bones:
			var node: Node2D = character.get_bone(bone.name) if bone != null else null
			if node == null:
				continue
			var handle: Vector2 = node.global_position
			if property == &"tip":
				handle = node.global_transform * bone.tip
			if handle.distance_to(world) <= grab:
				return [bone, property]
	return []


func _start_drag(target: Resource, property: StringName, index: int) -> void:
	_drag_target = target
	_drag_property = property
	_drag_index = index
	if property == HEM:
		_drag_start = [selected_cloth.length, selected_cloth.hang_direction]
		return
	var value: Variant = target.get(property)
	_drag_start = value.duplicate() if value is PackedVector2Array else value


func _drag_to(world: Vector2) -> void:
	if _drag_target is BoneDefinition:
		var bone: BoneDefinition = _drag_target as BoneDefinition
		var node: Node2D = character.get_bone(bone.name)
		if _drag_property == &"tip":
			bone.tip = (node.global_transform.affine_inverse() * world).round()
		else:
			var parent: Node2D = node.get_parent() as Node2D
			bone.rest_position = (parent.global_transform.affine_inverse() * world).round()
	elif _drag_target is ClothPart:
		var local: Vector2 = _shape_transform(selected_cloth).affine_inverse() * world
		if _drag_property == HEM:
			var hang: Vector2 = local - _cloth_middle()
			selected_cloth.hang_direction = hang.normalized()
			selected_cloth.length = maxf(roundf(hang.length()), 1.0)
		else:
			selected_cloth.set(_drag_property, local.snappedf(0.5))
	elif _drag_target is ShapePart:
		var moved: PackedVector2Array = selected_shape.points.duplicate()
		moved[_drag_index] = (_shape_transform().affine_inverse() * world).snappedf(0.5)
		selected_shape.points = moved


func _release() -> bool:
	if _drag_target == null:
		return false
	if _drag_property == HEM:
		_commit_hem()
		_drag_target = null
		return true
	var final: Variant = _drag_target.get(_drag_property)
	_commit("Move handle", _drag_target, _drag_property, _drag_start, final)
	_drag_target = null
	return true


func _commit_hem() -> void:
	var cloth: ClothPart = _drag_target as ClothPart
	if undo_redo == null:
		return
	undo_redo.create_action("Move cloth hem", UndoRedo.MERGE_DISABLE, cloth)
	undo_redo.add_do_property(cloth, &"length", cloth.length)
	undo_redo.add_do_property(cloth, &"hang_direction", cloth.hang_direction)
	undo_redo.add_undo_property(cloth, &"length", _drag_start[0])
	undo_redo.add_undo_property(cloth, &"hang_direction", _drag_start[1])
	undo_redo.commit_action()


## Returns [cloth, property] for the cloth handle under [param world]: a pinned edge
## end or [constant HEM]. Returns an empty array if there is none.
func _cloth_handle_at(world: Vector2, grab: float) -> Array:
	var transform: Transform2D = _shape_transform(selected_cloth)
	for property: StringName in [&"pin_start", &"pin_end"]:
		if (transform * (selected_cloth.get(property) as Vector2)).distance_to(world) <= grab:
			return [selected_cloth, property]
	if (transform * _cloth_hem()).distance_to(world) <= grab:
		return [selected_cloth, HEM]
	return []


func _cloth_middle() -> Vector2:
	return (selected_cloth.pin_start + selected_cloth.pin_end) * 0.5


func _cloth_hem() -> Vector2:
	return _cloth_middle() + selected_cloth.hang_direction.normalized() * selected_cloth.length


## Returns the rest outline of [param cloth] in its bone's space.
func _cloth_outline(cloth: ClothPart) -> PackedVector2Array:
	var grid: PackedVector2Array = cloth.get_rest_grid()
	var last_row: int = (cloth.rows - 1) * cloth.columns
	return PackedVector2Array(
		[grid[0], grid[last_row], grid[last_row + cloth.columns - 1], grid[cloth.columns - 1]]
	)


func _insert_shape_point(world: Vector2) -> void:
	var local: Vector2 = _shape_transform().affine_inverse() * world
	var points: PackedVector2Array = selected_shape.points
	var best_index: int = 0
	var best_distance: float = INF
	for index: int in points.size():
		var a: Vector2 = points[index]
		var b: Vector2 = points[(index + 1) % points.size()]
		var distance: float = Geometry2D.get_closest_point_to_segment(local, a, b).distance_to(
			local
		)
		if distance < best_distance:
			best_distance = distance
			best_index = index + 1
	var more: PackedVector2Array = points.duplicate()
	more.insert(best_index, local.snappedf(0.5))
	_commit("Add shape point", selected_shape, &"points", points, more)


func _shape_point_at(world: Vector2, grab: float) -> int:
	var transform: Transform2D = _shape_transform()
	for index: int in selected_shape.points.size():
		if (transform * selected_shape.points[index]).distance_to(world) <= grab:
			return index
	return -1


func _shape_transform(shape: BodyPart = selected_shape) -> Transform2D:
	var node: Node2D = character.get_bone(shape.bone_name)
	if node == null:
		return Transform2D.IDENTITY
	return node.global_transform * Transform2D(shape.rotation, shape.offset)


## Returns the front-most visible shape or cloth under [param world], or null.
## Cloth is tested in its rest shape, as edit mode shows it.
func _shape_at(world: Vector2) -> BodyPart:
	var best: BodyPart = null
	for part: BodyPart in character.definition.parts:
		if part == null or not part.visible or (best != null and part.z_index < best.z_index):
			continue
		var outline: PackedVector2Array = []
		if part is ShapePart and (part as ShapePart).points.size() >= 3:
			var shape: ShapePart = part as ShapePart
			outline = ShapeSmoothing.smooth_closed(shape.points, shape.smoothing)
		elif part is ClothPart:
			outline = _cloth_outline(part as ClothPart)
		var local: Vector2 = _shape_transform(part).affine_inverse() * world
		if outline.size() >= 3 and Geometry2D.is_point_in_polygon(local, outline):
			best = part
	return best


func _commit(
	action: String, target: Object, property: StringName, old: Variant, new: Variant
) -> void:
	if undo_redo == null:
		target.set(property, new)
		return
	undo_redo.create_action(action, UndoRedo.MERGE_DISABLE, target)
	undo_redo.add_do_property(target, property, new)
	undo_redo.add_undo_property(target, property, old)
	undo_redo.commit_action()


func _zoom() -> float:
	return maxf(get_viewport().get_canvas_transform().get_scale().x, 0.01)


func _draw() -> void:
	if character == null or character.definition == null or character.definition.rig == null:
		return
	var size: float = HANDLE_PIXELS / _zoom()
	for bone: BoneDefinition in character.definition.rig.bones:
		var node: Node2D = character.get_bone(bone.name) if bone != null else null
		if node == null:
			continue
		var joint: Vector2 = to_local(node.global_position)
		var tip: Vector2 = to_local(node.global_transform * bone.tip)
		draw_line(joint, tip, JOINT_COLOR, size * 0.3, true)
		draw_rect(Rect2(tip - Vector2.ONE * size * 0.7, Vector2.ONE * size * 1.4), TIP_COLOR)
		draw_circle(joint, size, JOINT_COLOR)
	if selected_cloth != null:
		_draw_cloth_handles(size)
	if selected_shape != null:
		var transform: Transform2D = _shape_transform()
		var outline: PackedVector2Array = []
		for point: Vector2 in selected_shape.points:
			outline.append(to_local(transform * point))
		if outline.size() > 1:
			outline.append(outline[0])
			draw_polyline(outline, POINT_COLOR, size * 0.3, true)
		for point: Vector2 in outline:
			draw_circle(point, size * 0.8, POINT_COLOR)


func _draw_cloth_handles(size: float) -> void:
	var transform: Transform2D = _shape_transform(selected_cloth)
	var outline: PackedVector2Array = []
	for point: Vector2 in _cloth_outline(selected_cloth):
		outline.append(to_local(transform * point))
	outline.append(outline[0])
	draw_polyline(outline, CLOTH_COLOR, size * 0.3, true)
	var middle: Vector2 = to_local(transform * _cloth_middle())
	var hem: Vector2 = to_local(transform * _cloth_hem())
	draw_dashed_line(middle, hem, CLOTH_COLOR, size * 0.3, size)
	for pin: Vector2 in [selected_cloth.pin_start, selected_cloth.pin_end]:
		draw_circle(to_local(transform * pin), size * 0.9, CLOTH_COLOR)
	draw_rect(Rect2(hem - Vector2.ONE * size, Vector2.ONE * size * 2.0), CLOTH_COLOR)
