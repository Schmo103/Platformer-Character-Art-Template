@tool
class_name ClothPartRenderer
extends PosedPartRenderer
## Moves and draws a [ClothPart] as one smooth shape. A cloth that hangs to one side of the
## limbs, like a cape, is simulated in world space by [VerletCloth], so it trails behind. A
## cloth that goes around the legs is laid over them by [GarmentDrape] instead. A cloth
## that wraps around the body is drawn in two pieces: the front one by the node from
## [method get_front], which has its own place in the draw order.

const PLAIN: Shader = preload(
	"res://addons/character_designer/runtime/shaders/sheet_plain.gdshader"
)
const SURFACE: Shader = preload(
	"res://addons/character_designer/runtime/shaders/sheet_surface.gdshader"
)
## Share of a bone's drawn thickness used as its collision radius.
const THICKNESS_SHARE: float = 0.85
## How long, and how strongly, cloth is pulled back into shape after a roll.
const UNTANGLE_TIME: float = 0.4
const UNTANGLE_STIFFNESS: float = 0.5
const SPINNING_STIFFNESS: float = 0.12
## Where on a thigh, besides at the knee, a [GarmentDrape] lies on it.
const THIGH_SPOT: float = 0.45
## How far a [GarmentDrape] leans back per pixel per second of speed, for each unit of drag and
## inertia, and how far it opens while falling.
const LEAN_PER_SPEED: float = 0.026
const FLARE_PER_SPEED: float = 0.0009


## What is painted on a part of the cloth that is drawn as one shape.
class Paint:
	extends RefCounted
	## The corners around it.
	var corners: SheetPoints
	## Its smooth outline at rest.
	var painted_outline: PackedVector2Array = []
	var details: PosedPaint.Model


## A part of the cloth that is drawn as one shape: its area on [member canvas], then its details
## and its lines above that.
class Piece:
	extends RefCounted
	var canvas: Node2D
	## The first and last column.
	var columns: Vector2i
	## Made the first time it is drawn.
	var paint: Paint
	var details: PosedPaint
	## Draws the outline and folds. Null for cloth that has neither.
	var lines: Node2D
	## The smooth outline as it is now.
	var outline: PackedVector2Array = []


var _part: ClothPart
var _rest_grid: PackedVector2Array = []
var _cloth: VerletCloth = VerletCloth.new()
## Moves the cloth instead of [member _cloth] when it goes around the legs. Otherwise null.
var _drape: GarmentDrape
## Bone the legs hang on.
var _hips: StringName
var _last_height: float = INF
## Collision bones: name, tip, radius in character pixels, and the side of the bone each
## column stays on, worked out from the rest pose.
var _colliders: Array[Dictionary] = []
## 1 while the body is turned over, going to 0 afterwards.
var _tangled: float = 0.0
var _facing: int = 1
var _last_root_position: Vector2 = Vector2.INF
## Draws the piece in front of the body, if there is one.
var _front: Node2D
## The simulated points in this node's space, row by row.
var _local_points: PackedVector2Array = []
var _turn: float = 0.0
## How far each point is from its place at rest, while the character turns around.
var _swings: PackedVector2Array = []
## The one or two pieces the cloth is drawn in.
var _pieces: Array[Piece] = []
var _painter: PartPainter = PartPainter.new()


## Prepares [param part]. The thickness of each bone in [member ClothPart.collide_with]
## is measured from the [ShapePart]s of [param definition] drawn on it.
func setup(
	part: ClothPart,
	definition: CharacterDefinition,
	rest: Dictionary[StringName, Transform2D],
	style: ArtStyle
) -> void:
	_part = part
	visible = part.visible
	_painter.setup(part, definition.palette, style)
	_rest_grid = part.get_rest_grid()
	_cloth = VerletCloth.new()
	_drape = null
	_colliders.clear()
	_split_front_and_back(style)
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
	if _goes_around_limbs():
		_create_drape(definition, rest, rest_grid)
	elif _part.stays_behind:
		# Seen from the side, legs pass in front of a cape. Pushing it only made it jump.
		_colliders = _colliders.filter(
			func(collider: Dictionary) -> bool: return not _hangs_down(collider, rest)
		)
		_share_sides()
	else:
		_share_sides()


func _hangs_down(collider: Dictionary, rest: Dictionary[StringName, Transform2D]) -> bool:
	var bone: Transform2D = rest[collider[&"name"]]
	return (bone * (collider[&"tip"] as Vector2)).y > bone.origin.y


## Returns whether the cloth hangs on both sides of its collision bones, like a coat or skirt.
func _goes_around_limbs() -> bool:
	if _part.stays_behind:
		return false
	var in_front: bool = false
	var behind: bool = false
	for collider: Dictionary in _colliders:
		var sides: PackedInt32Array = collider[&"sides"]
		in_front = in_front or sides.has(1)
		behind = behind or sides.has(-1)
	return in_front and behind


func _create_drape(
	definition: CharacterDefinition,
	rest: Dictionary[StringName, Transform2D],
	rest_grid: PackedVector2Array
) -> void:
	# Only bones that hang down are legs, so not the spine.
	var legs: Array[Dictionary] = _colliders.filter(
		func(collider: Dictionary) -> bool: return _hangs_down(collider, rest)
	)
	_colliders = legs
	var hip_height: float = INF
	for leg: Dictionary in legs:
		var parent: StringName = definition.rig.find_bone(leg[&"name"]).parent_name
		leg[&"is_thigh"] = not _part.collide_with.has(parent)
		if leg[&"is_thigh"]:
			_hips = parent
			hip_height = minf(hip_height, rest[leg[&"name"]].origin.y - leg[&"radius"])
	for leg: Dictionary in legs:
		var limb: BoneDefinition = definition.rig.find_bone(leg[&"name"])
		leg[&"radius"] = maxf(leg[&"radius"], _measure_sleeve(definition.parts, limb))
		var end: Vector2 = rest[leg[&"name"]] * (leg[&"tip"] as Vector2)
		leg[&"reach"] = end.y - rest[_hips].origin.y
	_drape = GarmentDrape.new()
	_drape.setup(_part, _rest_grid, rest_grid, hip_height)


## Gives each column one side for every collision bone: the side most of them have it on.
## Limbs swap places as they swing, as legs do when running, so a column that was in front
## of one leg and behind the other at rest would be thrown from side to side.
func _share_sides() -> void:
	var shared: PackedInt32Array = []
	for column: int in _part.columns:
		var votes: int = 0
		for collider: Dictionary in _colliders:
			votes += (collider[&"sides"] as PackedInt32Array)[column]
		shared.append(signi(votes))
	if _part.stays_behind:
		for column: int in _part.columns:
			shared[column] = mini(shared[column], 0)
	# Packed arrays are copied on assignment, so each collider gets its own copy.
	for collider: Dictionary in _colliders:
		collider[&"sides"] = shared


## Splits the columns between this node and a front node drawn over the body.
func _split_front_and_back(style: ArtStyle) -> void:
	_pieces.clear()
	var last: int = _part.columns - 1
	var wrap: int = _part.get_wrap_column()
	if wrap < last:
		_add_piece(self, Vector2i(wrap, last), style)
	if wrap > 0:
		_front = Node2D.new()
		_front.name = &"Front"
		_front.visible = _part.visible
		_add_piece(_front, Vector2i(0, wrap), style)


func _add_piece(canvas: Node2D, columns: Vector2i, style: ArtStyle) -> void:
	var piece: Piece = Piece.new()
	piece.canvas = canvas
	piece.columns = columns
	piece.details = PosedPaint.new(PLAIN if style == null else SURFACE)
	piece.details.set_value(&"columns", _part.columns)
	canvas.draw.connect(_draw_area.bind(piece))
	canvas.add_child(piece.details)
	if _part.folds or _painter.has_outline():
		piece.lines = Node2D.new()
		piece.lines.draw.connect(_draw_lines.bind(piece))
		canvas.add_child(piece.lines)
	_pieces.append(piece)


## Returns the node that draws the piece in front of the body, or null when the cloth
## doesn't wrap around it. Whoever builds the character has to add it.
func get_front() -> Node2D:
	return _front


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


## Returns half the thickness of the trousers around [param bone], if there are any.
static func _measure_sleeve(parts: Array[BodyPart], bone: BoneDefinition) -> float:
	var reach: float = 0.0
	for part: BodyPart in parts:
		var sleeve: BendPart = part as BendPart
		if sleeve == null or sleeve.bone_name != bone.name:
			continue
		for point: Vector2 in Transform2D(sleeve.rotation, sleeve.offset) * sleeve.points:
			var along: float = point.dot(bone.tip) / bone.tip.length_squared()
			if along > THIGH_SPOT and along < 1.0:
				reach = maxf(reach, absf(point.cross(bone.tip.normalized())))
	return reach


func update_pose(bones: Dictionary[StringName, Node2D], context: MotionContext) -> void:
	var anchor: Node2D = bones.get(_part.bone_name)
	if anchor == null:
		return
	if _drape != null:
		_update_drape(anchor, bones, context)
		return
	var target: PackedVector2Array = _target_in_world(anchor)
	var axis_x: float = get_parent().global_position.x
	if context.facing != _facing:
		_cloth.mirror(axis_x, _root_speed(context.delta))
		_facing = context.facing
	if (
		_cloth.points.size() != target.size()
		or _cloth.points[0].distance_to(target[0]) > _part.snap_distance
	):
		_cloth.reset(target, _part.columns)
	var air_velocity: Vector2 = _follow_character(context)
	var floors: PackedFloat32Array = []
	if _part.collide_with_ground and context.ground != null and context.ground.has_ground():
		floors = context.ground.world_heights_at(_cloth.points)
	_cloth.drag = _part.drag
	_cloth.stiffness = _part.stiffness + _untangle(context)
	_cloth.max_bend = _part.max_bend
	_cloth.pinned_rows = _part.fitted_rows
	_cloth.step(
		context.delta,
		target,
		Vector2.DOWN * context.to_world_length(_part.gravity),
		_capsules(bones, context),
		floors,
		air_velocity
	)
	_redraw_from_world(anchor)


func _update_drape(
	anchor: Node2D, bones: Dictionary[StringName, Node2D], context: MotionContext
) -> void:
	var place: Transform2D = bone_transform(anchor)
	if _drape.points.is_empty():
		_drape.reset(place * _on_bone())
	if context.facing != _facing:
		_drape.swap_sides()
		_facing = context.facing
	var joints: Array[GarmentDrape.Joint] = []
	for leg: Dictionary in _colliders:
		var node: Node2D = bones.get(leg[&"name"])
		if node != null:
			var end: Vector2 = bone_transform(node) * (leg[&"tip"] as Vector2)
			var radius: float = leg[&"radius"] + _part.collision_margin
			var is_thigh: bool = leg[&"is_thigh"]
			var reach: float = leg[&"reach"]
			joints.append(GarmentDrape.Joint.new(end, radius, is_thigh, reach))
			if is_thigh:
				var spot: Vector2 = bone_transform(node).origin.lerp(end, THIGH_SPOT)
				joints.append(GarmentDrape.Joint.new(spot, radius, true, reach * THIGH_SPOT))
	var speed: Vector2 = context.rig_velocity * _part.inertia
	if _last_height != INF and context.delta > 0.0:
		speed.y += (place.origin.y - _last_height) / context.delta * _part.inertia
	_last_height = place.origin.y
	var hips: Transform2D = bone_transform(bones[_hips])
	var pull: Vector2 = Vector2(-speed.x * LEAN_PER_SPEED * _part.drag, speed.y * FLARE_PER_SPEED)
	var flutter: float = clampf(speed.length() / GarmentDrape.FLUTTER_SPEED, 0.0, 1.0)
	var ground: GroundProfile = context.ground if _part.collide_with_ground else null
	_drape.step(context.delta, place * _on_bone(), hips, joints, pull, flutter, ground)
	_show(_drape.points, place)


## Returns where the cloth is now, in this node's space, row by row.
func get_points() -> PackedVector2Array:
	return _local_points


## Returns the number of points in each row of [method get_points].
func get_columns() -> int:
	return _part.columns


## Returns whether the cloth is laid over the legs instead of hanging to one side of them.
func goes_over_legs() -> bool:
	return _drape != null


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


## Returns the extra stiffness that shakes the cloth back into shape after the body has been
## turned over, as after a roll, which leaves it wrapped around the limbs.
func _untangle(context: MotionContext) -> float:
	if context.action.is_spinning():
		_tangled = 1.0
		# A collar or mantle keeps its shape, while a cape may fly.
		return UNTANGLE_STIFFNESS if _part.fitted_rows > 1 else SPINNING_STIFFNESS
	_tangled = move_toward(_tangled, 0.0, context.delta / UNTANGLE_TIME)
	return _tangled * UNTANGLE_STIFFNESS


## Returns how fast the character has moved sideways since the last frame.
func _root_speed(delta: float) -> float:
	if _last_root_position == Vector2.INF or delta <= 0.0:
		return 0.0
	return (get_parent().global_position.x - _last_root_position.x) / delta


func show_rest(bones: Dictionary[StringName, Node2D]) -> void:
	var anchor: Node2D = bones.get(_part.bone_name)
	if anchor == null:
		return
	if _drape != null:
		_drape.reset(bone_transform(anchor) * _on_bone())
		_last_height = INF
		_facing = 1
		_show(_drape.points, bone_transform(anchor))
		return
	_cloth.reset(_target_in_world(anchor), _part.columns)
	_facing = 1
	_redraw_from_world(anchor)


func settle(bones: Dictionary[StringName, Node2D], context: MotionContext) -> void:
	show_rest(bones)
	_facing = context.facing
	_last_root_position = Vector2.INF


func _target_in_world(anchor: Node2D) -> PackedVector2Array:
	return (anchor.global_transform * _on_bone()) * _rest_grid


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
	_show(global_transform.affine_inverse() * _cloth.points, bone_transform(anchor))


## Draws the cloth with its points at [param local_points], on a bone at [param place].
func _show(local_points: PackedVector2Array, place: Transform2D) -> void:
	_local_points = local_points
	_turn = place.get_rotation()
	_redraw()


## Draws every piece again with the points where they are now.
func _redraw() -> void:
	for piece: Piece in _pieces:
		piece.outline.clear()
		piece.canvas.queue_redraw()
		if piece.lines != null:
			piece.lines.queue_redraw()


## Remembers how far each point hangs from its place at rest, before the bones move.
func before_turn(bones: Dictionary[StringName, Node2D]) -> void:
	var anchor: Node2D = bones.get(_part.bone_name)
	if anchor == null or _local_points.size() != _rest_grid.size():
		return
	var at_rest: PackedVector2Array = (bone_transform(anchor) * _on_bone()) * _rest_grid
	_swings = _local_points.duplicate()
	for index: int in _swings.size():
		_swings[index] -= at_rest[index]


## The cloth keeps its width around the body, while everything that hangs or trails to one
## side swings around with the turn.
func show_turn(bones: Dictionary[StringName, Node2D], view: TurnView) -> void:
	var anchor: Node2D = bones.get(_part.bone_name)
	if anchor == null or _swings.size() != _rest_grid.size():
		return
	var place: Transform2D = bone_transform(anchor)
	var seen: TurnView.View = view.views[_part.bone_name]
	var columns: int = _part.columns
	var on_bone: PackedVector2Array = _on_bone() * _rest_grid
	for row: int in on_bone.size() / columns:
		var start: int = row * columns
		var middle: Vector2 = (on_bone[start] + on_bone[start + columns - 1]) / 2.0
		var shift: Vector2 = seen.shift_of(middle)
		for index: int in range(start, start + columns):
			var swing: Vector2 = _swings[index] * Vector2(seen.turn, 1.0)
			_local_points[index] = place * (on_bone[index] + shift) + swing
	_turn = place.get_rotation()
	_redraw()


## Returns where the cloth is on its bone.
func _on_bone() -> Transform2D:
	return Transform2D(_part.rotation, _part.offset)


## Draws what is below the lines of [param piece]: one smooth shape and what is painted on it.
func _draw_area(piece: Piece) -> void:
	if _local_points.size() != _rest_grid.size():
		return
	if piece.paint == null:
		var feather: float = SoftBrush.feather_on(piece.canvas)
		var look: Array = ["cloth", PaintCache.settings_of(_part), piece.columns, feather]
		look.append(_painter.get_look())
		piece.paint = PaintCache.fetch(look, _create_paint.bind(piece.columns, feather))
		piece.details.show_model(piece.paint.details)
	_painter.draw_area(piece.canvas, _outline_of(piece), _turn, piece.paint.painted_outline)
	if piece.paint.details.meshes.is_empty():
		return
	piece.details.set_value(&"grid", _local_points)
	var least: Vector2 = _local_points[0]
	var most: Vector2 = least
	for point: Vector2 in _local_points:
		least = least.min(point)
		most = most.max(point)
	piece.details.set_reach(Rect2(least, most - least))


## Draws the outline of [param piece] and soft fold lines.
func _draw_lines(piece: Piece) -> void:
	if _local_points.size() != _rest_grid.size() or piece.paint == null:
		return
	_painter.draw_outline(piece.lines, _outline_of(piece), _turn)
	if not _part.folds:
		return
	var fold_color: Color = _painter.over_fill(_painter.shade, 0.55)
	var rows: int = _local_points.size() / _part.columns
	for column: int in range(piece.columns.x + 1, piece.columns.y):
		var fold: PackedVector2Array = []
		for row: int in range(1, rows):
			fold.append(_local_points[row * _part.columns + column])
		piece.lines.draw_polyline(fold, fold_color, 0.8, true)


func _outline_of(piece: Piece) -> PackedVector2Array:
	if piece.outline.is_empty():
		piece.outline = ShapeSmoothing.smooth_closed(
			piece.paint.corners.placed(_local_points), _part.smoothing
		)
	return piece.outline


## Paints the piece between [param columns] on the cloth at rest.
func _create_paint(columns: Vector2i, feather: float) -> Paint:
	var paint: Paint = Paint.new()
	paint.corners = _on_sheet(_piece_outline(columns))
	paint.painted_outline = ShapeSmoothing.smooth_closed(
		paint.corners.placed(_rest_grid), _part.smoothing
	)
	var place: Callable = func(shares: PackedVector2Array) -> PackedVector2Array:
		return _on_sheet(shares).placed(_rest_grid)
	var mesh: PaintMesh = _painter.paint_details(paint.painted_outline, place, feather)
	var from: float = float(columns.x) / (_part.columns - 1)
	var to: float = float(columns.y) / (_part.columns - 1)
	if from > 0.0 or to < 1.0:
		mesh = mesh.filtered(
			func(point: Vector2) -> bool:
				var across: float = _part.share_at(point).x
				return across >= from and across <= to
		)
	var shares: PackedVector2Array = []
	for point: Vector2 in mesh.points:
		shares.append(_part.share_at(point))
	paint.details = PosedPaint.create_model(mesh, mesh.points, _on_sheet(shares).for_shader())
	return paint


## Returns the corners around the columns from [code]columns.x[/code] to
## [code]columns.y[/code], in shares of the sheet: down the first, along the hem, up the last
## and back along the pinned edge.
func _piece_outline(columns: Vector2i) -> PackedVector2Array:
	var hem: PackedVector2Array = _hem_between(columns)
	var corners: PackedVector2Array = _side(columns.x, hem[0].y)
	corners.append_array(hem)
	var far_side: PackedVector2Array = _side(columns.y, hem[-1].y)
	far_side.reverse()
	corners.append_array(far_side)
	for column: int in range(columns.y - 1, columns.x, -1):
		corners.append(Vector2(float(column) / (_part.columns - 1), 0.0))
	return corners


## Returns the points of [param column] above the hem, which is at [param hem] there.
func _side(column: int, hem: float) -> PackedVector2Array:
	var side: PackedVector2Array = []
	for row: int in _part.rows:
		var down: float = float(row) / (_part.rows - 1)
		# A point right next to the hem would make a kink.
		if row == 0 or down < hem - 0.02:
			side.append(Vector2(float(column) / (_part.columns - 1), down))
	return side


## Returns the bottom edge between two columns, in shares of the sheet.
func _hem_between(columns: Vector2i) -> PackedVector2Array:
	var last: float = _part.columns - 1
	var hem: PackedVector2Array = []
	if _part.hem_cut.size() < 2:
		for column: int in range(columns.x, columns.y + 1):
			hem.append(Vector2(column / last, 1.0))
		return hem
	var from: float = columns.x / last
	var to: float = columns.y / last
	hem.append(Vector2(from, _hem_height(from)))
	for point: Vector2 in _part.hem_cut:
		if point.x > from + 0.001 and point.x < to - 0.001:
			hem.append(point)
	hem.append(Vector2(to, _hem_height(to)))
	return hem


func _hem_height(across: float) -> float:
	var cut: PackedVector2Array = _part.hem_cut
	for index: int in range(1, cut.size()):
		if across <= cut[index].x:
			var gap: float = maxf(cut[index].x - cut[index - 1].x, 0.001)
			var along: float = clampf((across - cut[index - 1].x) / gap, 0.0, 1.0)
			return lerpf(cut[index - 1].y, cut[index].y, along)
	return cut[-1].y


## Ties [param shares] of the sheet, as in [member PartDetail.points], to the cloth.
func _on_sheet(shares: PackedVector2Array) -> SheetPoints:
	return SheetPoints.new(shares, _part.columns, _part.rows)
