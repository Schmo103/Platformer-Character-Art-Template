@tool
class_name ClothPartRenderer
extends PosedPartRenderer
## Simulates and draws a [ClothPart]. The cloth is simulated in world space, so it trails
## behind and swings when the character moves, and is drawn as one smooth shape. A cloth
## that wraps around the body is drawn in two pieces: the front one by a child node with
## its own draw order.

## Share of a bone's drawn thickness used as its collision radius.
const THICKNESS_SHARE: float = 0.85

var _part: ClothPart
var _rest_grid: PackedVector2Array = []
var _cloth: VerletCloth = VerletCloth.new()
## Collision bones: name, tip, radius in character pixels, and the side of the bone each
## column stays on, worked out from the rest pose.
var _colliders: Array[Dictionary] = []
var _facing: int = 1
var _last_root_position: Vector2 = Vector2.INF
## Column ranges drawn by this node and by [member _front], as [first, last].
var _back_columns: Vector2i = Vector2i.ZERO
var _front_columns: Vector2i = Vector2i(-1, -1)
var _front: Node2D
## The simulated points in this node's space, row by row.
var _local_points: PackedVector2Array = []
var _turn: float = 0.0
var _painter: PartPainter = PartPainter.new()


## Prepares [param part]. The thickness of each bone in [member ClothPart.collide_with]
## is measured from the [ShapePart]s of [param definition] drawn on it.
func setup(
	part: ClothPart, definition: CharacterDefinition, rest: Dictionary[StringName, Transform2D]
) -> void:
	_part = part
	z_index = part.z_index
	visible = part.visible
	_painter.setup(part, definition.palette)
	_rest_grid = part.get_rest_grid()
	_cloth = VerletCloth.new()
	_colliders.clear()
	_split_front_and_back()
	if not rest.has(part.bone_name):
		return
	var rest_grid: PackedVector2Array = (
		(rest[part.bone_name] * Transform2D(part.rotation, part.offset)) * _rest_grid
	)
	for bone_name: StringName in part.collide_with:
		var bone: BoneDefinition = definition.rig.find_bone(bone_name)
		if bone == null or not rest.has(bone_name):
			continue
		var start: Vector2 = rest[bone_name].origin
		var end: Vector2 = rest[bone_name] * bone.tip
		var radius: float = measure_thickness(definition.parts, bone) * THICKNESS_SHARE
		var sides: PackedInt32Array = []
		for column: int in part.columns:
			sides.append(VerletCloth.side_of(_column(rest_grid, column), start, end, radius))
		_colliders.append(
			{&"name": bone_name, &"tip": bone.tip, &"radius": radius, &"sides": sides}
		)
	_share_sides()


## Gives each column one side for every collision bone: the side most of them have it on.
## Limbs swap places as they swing, as legs do when running, so a column that was in front
## of one leg and behind the other at rest would be thrown from side to side. With one side
## each, the front of a coat stays in front of both legs and its back behind both.
func _share_sides() -> void:
	var shared: PackedInt32Array = []
	for column: int in _part.columns:
		var votes: int = 0
		for collider: Dictionary in _colliders:
			votes += (collider[&"sides"] as PackedInt32Array)[column]
		shared.append(signi(votes))
	# Packed arrays are copied on assignment, so each collider gets its own copy.
	for collider: Dictionary in _colliders:
		collider[&"sides"] = shared


## Splits the columns between this node and a front node drawn over the body.
func _split_front_and_back() -> void:
	var last: int = _part.columns - 1
	var wrap: int = _part.get_wrap_column()
	_back_columns = Vector2i(wrap, last) if wrap < last else Vector2i(-1, -1)
	_front_columns = Vector2i(0, wrap) if wrap > 0 else Vector2i(-1, -1)
	if _front != null:
		_front.queue_free()
		_front = null
	if wrap > 0:
		_front = Node2D.new()
		_front.name = &"Front"
		# z_index is relative to this node's own.
		_front.z_index = _part.front_z_index - _part.z_index
		_front.draw.connect(_draw_piece.bind(_front, _front_columns))
		add_child(_front, false, Node.INTERNAL_MODE_FRONT)


func _column(grid: PackedVector2Array, column: int) -> PackedVector2Array:
	var line: PackedVector2Array = []
	for row: int in range(1, _part.rows):
		line.append(grid[row * _part.columns + column])
	return line


## Returns how far the [ShapePart]s on [param bone] reach from the bone's line, in
## pixels: roughly half the limb's thickness. Returns 2 if nothing is drawn on it.
static func measure_thickness(parts: Array[BodyPart], bone: BoneDefinition) -> float:
	var reach: float = 0.0
	for part: BodyPart in parts:
		var shape: ShapePart = part as ShapePart
		if shape == null or shape.bone_name != bone.name or shape is BendPart:
			continue
		var to_bone: Transform2D = Transform2D(shape.rotation, shape.offset)
		for point: Vector2 in shape.points:
			var local: Vector2 = to_bone * point
			var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(
				local, Vector2.ZERO, bone.tip
			)
			reach = maxf(reach, local.distance_to(nearest))
	return reach if reach > 0.0 else 2.0


func update_pose(bones: Dictionary[StringName, Node2D], context: MotionContext) -> void:
	var anchor: Node2D = bones.get(_part.bone_name)
	if anchor == null:
		return
	var target: PackedVector2Array = _target_in_world(anchor)
	var axis_x: float = get_parent().global_position.x
	if context.facing != _facing:
		_cloth.mirror(axis_x)
		_facing = context.facing
	if (
		_cloth.points.size() != target.size()
		or _cloth.points[0].distance_to(target[0]) > _part.snap_distance
	):
		_cloth.reset(target, _part.columns)
	var floor_y: float = NAN
	var air_velocity: Vector2 = _follow_character(context)
	if _part.collide_with_ground and context.input.on_floor:
		floor_y = get_parent().global_position.y
	_cloth.drag = _part.drag
	_cloth.stiffness = _part.stiffness
	_cloth.max_bend = _part.max_bend
	_cloth.pinned_rows = _part.fitted_rows
	_cloth.step(
		context.delta,
		target,
		Vector2.DOWN * context.to_world_length(_part.gravity),
		_capsules(bones, context),
		floor_y,
		air_velocity
	)
	_redraw_from_world(anchor)


## Carries the cloth along with the part of the character's movement it should not
## feel, and returns the speed of the air moving past it. The air speed covers a
## character that moves less than its motion says, such as one running in place in the
## designer.
func _follow_character(context: MotionContext) -> Vector2:
	var root_position: Vector2 = get_parent().global_position
	var moved: Vector2 = Vector2.ZERO
	if _last_root_position != Vector2.INF and context.delta > 0.0:
		moved = (root_position - _last_root_position) / context.delta
		_cloth.carry((root_position - _last_root_position) * (1.0 - _part.inertia))
	_last_root_position = root_position
	return -(context.input.velocity - moved) * _part.inertia


func show_rest(bones: Dictionary[StringName, Node2D]) -> void:
	var anchor: Node2D = bones.get(_part.bone_name)
	if anchor == null:
		return
	_cloth.reset(_target_in_world(anchor), _part.columns)
	_facing = 1
	_redraw_from_world(anchor)


func _target_in_world(anchor: Node2D) -> PackedVector2Array:
	return (anchor.global_transform * Transform2D(_part.rotation, _part.offset)) * _rest_grid


func _capsules(
	bones: Dictionary[StringName, Node2D], context: MotionContext
) -> Array[VerletCloth.Capsule]:
	var capsules: Array[VerletCloth.Capsule] = []
	for collider: Dictionary in _colliders:
		var node: Node2D = bones.get(collider[&"name"])
		if node != null:
			var radius: float = context.to_world_length(
				collider[&"radius"] + _part.collision_margin
			)
			# Turning around mirrors the world, which swaps left and right of every bone.
			var sides: PackedInt32Array = collider[&"sides"]
			if context.facing < 0:
				sides = sides.duplicate()
				for column: int in sides.size():
					sides[column] = -sides[column]
			capsules.append(
				VerletCloth.Capsule.new(
					node.global_position, node.global_transform * collider[&"tip"], radius, sides
				)
			)
	return capsules


func _redraw_from_world(anchor: Node2D) -> void:
	_local_points = global_transform.affine_inverse() * _cloth.points
	_turn = bone_transform(anchor).get_rotation()
	queue_redraw()
	if _front != null:
		_front.queue_redraw()


func _draw() -> void:
	_draw_piece(self, _back_columns)


## Draws the columns from [code]columns.x[/code] to [code]columns.y[/code] on
## [param canvas] as one smooth shape with soft fold lines.
func _draw_piece(canvas: CanvasItem, columns: Vector2i) -> void:
	if columns.x < 0 or _local_points.size() != _rest_grid.size():
		return
	var outline: PackedVector2Array = ShapeSmoothing.smooth_closed(
		_piece_outline(columns), _part.smoothing
	)
	if Geometry2D.triangulate_polygon(outline).is_empty():
		_draw_folded_over(canvas, columns, outline)
	else:
		_painter.draw(canvas, outline, _turn)
	if not _part.folds:
		return
	var fold_color: Color = _painter.shade
	fold_color.a = 0.55
	var rows: int = _local_points.size() / _part.columns
	for column: int in range(columns.x + 1, columns.y):
		var fold: PackedVector2Array = []
		for row: int in range(1, rows):
			fold.append(_local_points[row * _part.columns + column])
		canvas.draw_polyline(fold, fold_color, 0.8, true)


## Returns the corners around the columns from [code]columns.x[/code] to
## [code]columns.y[/code]: down the first, along the hem, up the last and back along the
## pinned edge.
func _piece_outline(columns: Vector2i) -> PackedVector2Array:
	var width: int = _part.columns
	var rows: int = _local_points.size() / width
	var corners: PackedVector2Array = []
	for row: int in rows:
		corners.append(_local_points[row * width + columns.x])
	for column: int in range(columns.x + 1, columns.y + 1):
		corners.append(_local_points[(rows - 1) * width + column])
	for row: int in range(rows - 2, -1, -1):
		corners.append(_local_points[row * width + columns.y])
	for column: int in range(columns.y - 1, columns.x, -1):
		corners.append(_local_points[column])
	return corners


## Draws cloth that has folded over itself, which one outline cannot fill, cell by cell.
func _draw_folded_over(canvas: CanvasItem, columns: Vector2i, outline: PackedVector2Array) -> void:
	var width: int = _part.columns
	var rows: int = _local_points.size() / width
	for row: int in rows - 1:
		var color: Color = _painter.fill.lerp(_painter.shade, float(row) / maxf(rows - 2, 1))
		for column: int in range(columns.x, columns.y):
			var top: int = row * width + column
			var corner_a: Vector2 = _local_points[top]
			var corner_b: Vector2 = _local_points[top + 1]
			var corner_c: Vector2 = _local_points[top + width + 1]
			var corner_d: Vector2 = _local_points[top + width]
			# Two triangles always fill a cell, even one twisted into a bow tie.
			canvas.draw_primitive([corner_a, corner_b, corner_d], [color, color, color], [])
			canvas.draw_primitive([corner_b, corner_c, corner_d], [color, color, color], [])
	if _painter.outline_width > 0.0:
		var loop: PackedVector2Array = outline.duplicate()
		loop.append(outline[0])
		canvas.draw_polyline(loop, _painter.outline, _painter.outline_width * 0.6, true)
