@tool
extends Node2D
## Handles for editing the character directly in the preview while in edit mode.
##
## Click a shape to select it.
## Drag a round handle to move a bone's pivot, a square handle to move a bone's tip.
## With a shape selected, drag its corner points; Ctrl+click adds a point on the nearest
## edge and Shift+click removes the point under the mouse. Every drag is one undo step.

## Emitted when a shape is clicked away from any handle.
signal part_clicked(part: BodyPart)

const JOINT_COLOR: Color = Color(1.0, 0.75, 0.2)
const TIP_COLOR: Color = Color(1.0, 0.45, 0.2)
const POINT_COLOR: Color = Color(0.3, 0.9, 1.0)
const HANDLE_PIXELS: float = 5.0
const GRAB_PIXELS: float = 9.0

## The character being edited.
var character: ProceduralCharacter2D
## Undo history to record edits in. Without one, edits are made directly.
var undo_redo: EditorUndoRedoManager
## The shape whose points are shown, or null.
var selected_shape: ShapePart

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
	if selected_shape != null:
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
	var bone_handle: Array = _bone_handle_at(world, grab)
	if not bone_handle.is_empty():
		_start_drag(bone_handle[0], bone_handle[1], -1)
		return true
	var clicked: ShapePart = _shape_at(world)
	if clicked != null:
		part_clicked.emit(clicked)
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
	elif _drag_target is ShapePart:
		var moved: PackedVector2Array = selected_shape.points.duplicate()
		moved[_drag_index] = (_shape_transform().affine_inverse() * world).snappedf(0.5)
		selected_shape.points = moved


func _release() -> bool:
	if _drag_target == null:
		return false
	var final: Variant = _drag_target.get(_drag_property)
	_commit("Move handle", _drag_target, _drag_property, _drag_start, final)
	_drag_target = null
	return true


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


func _shape_transform(shape: ShapePart = selected_shape) -> Transform2D:
	var node: Node2D = character.get_bone(shape.bone_name)
	if node == null:
		return Transform2D.IDENTITY
	return node.global_transform * Transform2D(shape.rotation, shape.offset)


## Returns the front-most visible shape under [param world], or null.
func _shape_at(world: Vector2) -> ShapePart:
	var best: ShapePart = null
	for part: BodyPart in character.definition.parts:
		var shape: ShapePart = part as ShapePart
		if shape == null or not shape.visible or shape.points.size() < 3:
			continue
		if best != null and shape.z_index < best.z_index:
			continue
		var local: Vector2 = _shape_transform(shape).affine_inverse() * world
		var outline: PackedVector2Array = ShapeSmoothing.smooth_closed(
			shape.points, shape.smoothing
		)
		if Geometry2D.is_point_in_polygon(local, outline):
			best = shape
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
