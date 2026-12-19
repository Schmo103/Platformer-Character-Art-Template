@tool
class_name ClothPartRenderer
extends PosedPartRenderer
## Simulates and draws a [ClothPart]. The cloth is simulated in world space, so it trails
## behind and swings when the character moves, and is drawn as one smooth shape.

## Share of a bone's drawn thickness used as its collision radius.
const THICKNESS_SHARE: float = 0.85

var _part: ClothPart
var _rest_grid: PackedVector2Array = []
var _cloth: VerletCloth = VerletCloth.new()
## Collision bones: name, tip, radius in character pixels, and the side of the bone each
## side edge stays on, worked out from the rest pose.
var _colliders: Array[Dictionary] = []
var _facing: int = 1
var _last_root_position: Vector2 = Vector2.INF
var _outline: PackedVector2Array = []
var _folds: Array[PackedVector2Array] = []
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
		(
			_colliders
			. append(
				{
					&"name": bone_name,
					&"tip": bone.tip,
					&"radius": measure_thickness(definition.parts, bone) * THICKNESS_SHARE,
					&"sides":
					Vector2i(
						VerletCloth.side_of(_edge(rest_grid, 0), start, end),
						VerletCloth.side_of(_edge(rest_grid, part.columns - 1), start, end)
					),
				}
			)
		)


func _edge(grid: PackedVector2Array, column: int) -> PackedVector2Array:
	var edge: PackedVector2Array = []
	for row: int in range(1, _part.rows):
		edge.append(grid[row * _part.columns + column])
	return edge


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
	_cloth.step(
		context.delta,
		target,
		Vector2.DOWN * context.to_world_length(_part.gravity),
		_part.drag,
		_part.stiffness,
		_part.stretch,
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
			var sides: Vector2i = collider[&"sides"] * context.facing
			capsules.append(
				VerletCloth.Capsule.new(
					node.global_position, node.global_transform * collider[&"tip"], radius, sides
				)
			)
	return capsules


func _redraw_from_world(anchor: Node2D) -> void:
	var local: PackedVector2Array = global_transform.affine_inverse() * _cloth.points
	_local_points = local
	var columns: int = _part.columns
	var rows: int = _cloth.get_rows()
	var corners: PackedVector2Array = []
	for row: int in rows:
		corners.append(local[row * columns])
	for column: int in range(1, columns):
		corners.append(local[(rows - 1) * columns + column])
	for row: int in range(rows - 2, -1, -1):
		corners.append(local[row * columns + columns - 1])
	for column: int in range(columns - 2, 0, -1):
		corners.append(local[column])
	_outline = ShapeSmoothing.smooth_closed(corners, _part.smoothing)
	_folds.clear()
	if _part.folds:
		for column: int in range(1, columns - 1):
			var fold: PackedVector2Array = []
			for row: int in range(1, rows):
				fold.append(local[row * columns + column])
			_folds.append(fold)
	_turn = bone_transform(anchor).get_rotation()
	queue_redraw()


func _draw() -> void:
	if Geometry2D.triangulate_polygon(_outline).is_empty():
		_draw_folded_over()
	else:
		_painter.draw(self, _outline, _turn)
	var fold_color: Color = _painter.shade
	fold_color.a = 0.55
	for fold: PackedVector2Array in _folds:
		draw_polyline(fold, fold_color, 0.8, true)


## Draws cloth that has folded over itself, which one outline cannot fill, cell by cell.
func _draw_folded_over() -> void:
	var columns: int = _part.columns
	var rows: int = _local_points.size() / columns
	for row: int in rows - 1:
		var color: Color = _painter.fill.lerp(_painter.shade, float(row) / maxf(rows - 2, 1))
		for column: int in columns - 1:
			var top: int = row * columns + column
			var cell: PackedVector2Array = [
				_local_points[top],
				_local_points[top + 1],
				_local_points[top + columns + 1],
				_local_points[top + columns],
			]
			if not Geometry2D.triangulate_polygon(cell).is_empty():
				draw_colored_polygon(cell, color)
	if _painter.outline_width > 0.0:
		var loop: PackedVector2Array = _outline.duplicate()
		loop.append(_outline[0])
		draw_polyline(loop, _painter.outline, _painter.outline_width * 0.6, true)
