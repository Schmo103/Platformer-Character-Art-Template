class_name VerletCloth
extends RefCounted
## A sheet of cloth: a grid of points joined by links, pinned along its first row.
##
## Points are stored row by row. Links along the rows and columns keep the sheet in one
## piece; diagonal links stop it from shearing flat. Cloth may bunch up sideways into
## folds but barely stretches. The two side edges are kept on a chosen side of each
## [Capsule], which stops them from passing through limbs.


## A rounded stick that the cloth's side edges stay clear of.
class Capsule:
	extends RefCounted
	var start: Vector2
	var end: Vector2
	var radius: float
	## Which side of the line from [member start] to [member end] the first and the last
	## column must stay on: 1 for the left of the line, -1 for the right, 0 for no limit.
	var sides: Vector2i

	func _init(from: Vector2, to: Vector2, thickness: float, edge_sides: Vector2i) -> void:
		start = from
		end = to
		radius = thickness
		sides = edge_sides


const ITERATIONS: int = 6
## Shortest a link along a row may get, as a share of its rest length. Lets the sheet fold.
const ROW_SQUEEZE: float = 0.5
## Shortest a link down a column may get, as a share of its rest length.
const COLUMN_SQUEEZE: float = 0.85
## Shortest a diagonal link may get, as a share of its rest length. Keeps the sheet from
## shearing into a thin ribbon when air blows it back.
const DIAGONAL_SQUEEZE: float = 0.75
const DIAGONAL_STRENGTH: float = 0.6

## Current point positions, row by row.
var points: PackedVector2Array = []
## Points per row.
var columns: int = 0

var _previous: PackedVector2Array = []
var _link_ends: PackedInt32Array = []
var _link_lengths: PackedFloat32Array = []
var _link_squeeze: PackedFloat32Array = []
var _link_strength: PackedFloat32Array = []


## Returns which side of the line from [param start] to [param end] the points mostly
## lie on: 1 for the left (as [method Vector2.cross] counts it), -1 for the right.
static func side_of(points: PackedVector2Array, start: Vector2, end: Vector2) -> int:
	var total: float = 0.0
	for point: Vector2 in points:
		total += (end - start).cross(point - start)
	return 1 if total > 0.0 else -1


## Places the cloth at rest at [param grid] ([param column_count] points per row) and
## records the link lengths.
func reset(grid: PackedVector2Array, column_count: int) -> void:
	points = grid.duplicate()
	_previous = grid.duplicate()
	columns = column_count
	_link_ends.clear()
	_link_lengths.clear()
	_link_squeeze.clear()
	_link_strength.clear()
	var rows: int = get_rows()
	for row: int in rows:
		for column: int in columns:
			var here: int = row * columns + column
			if column + 1 < columns:
				_add_link(here, here + 1, ROW_SQUEEZE, 1.0)
			if row + 1 < rows:
				_add_link(here, here + columns, COLUMN_SQUEEZE, 1.0)
				if column + 1 < columns:
					_add_link(here, here + columns + 1, DIAGONAL_SQUEEZE, DIAGONAL_STRENGTH)
				if column > 0:
					_add_link(here, here + columns - 1, DIAGONAL_SQUEEZE, DIAGONAL_STRENGTH)


## Returns the number of rows.
func get_rows() -> int:
	return points.size() / columns if columns > 0 else 0


## Moves the whole cloth by [param offset] without changing how it is moving.
func carry(offset: Vector2) -> void:
	for index: int in points.size():
		points[index] += offset
		_previous[index] += offset


## Flips the cloth left to right around the vertical line at [param axis_x], so it stays
## put when the character turns around.
func mirror(axis_x: float) -> void:
	for index: int in points.size():
		points[index].x = 2.0 * axis_x - points[index].x
		_previous[index].x = 2.0 * axis_x - _previous[index].x


## Advances the cloth by [param delta] seconds.
## [param target] is where every point would be with no physics; its first row is where
## the cloth is pinned. [param stiffness] and [param drag] are shares per 1/60 of a second,
## as in [VerletChain]. [param stretch] is how much longer than at rest links may get.
## Points are kept above [param floor_y] unless it is NAN.
## [param air_velocity] is how fast the cloth's surroundings move past it on top of real
## movement, for a character that runs in place, like in the designer's preview.
func step(
	delta: float,
	target: PackedVector2Array,
	gravity: Vector2,
	drag: float,
	stiffness: float,
	stretch: float,
	capsules: Array[Capsule],
	floor_y: float,
	air_velocity: Vector2 = Vector2.ZERO
) -> void:
	if points.size() != target.size() or columns == 0:
		return
	var frames: float = delta * 60.0
	var pull: float = 1.0 - pow(1.0 - clampf(stiffness, 0.0, 1.0), frames)
	var keep: float = pow(1.0 - clampf(drag, 0.0, 1.0), frames)
	var air_step: Vector2 = air_velocity * delta
	for index: int in points.size():
		if index < columns:
			points[index] = target[index]
			_previous[index] = target[index]
			continue
		# Drag slows the cloth relative to the air, not relative to the screen.
		var velocity: Vector2 = (points[index] - _previous[index] - air_step) * keep + air_step
		_previous[index] = points[index]
		var moved: Vector2 = points[index] + velocity + gravity * delta * delta
		points[index] = moved.lerp(target[index], pull)
	for _pass: int in ITERATIONS:
		_satisfy_links(stretch)
		_keep_edges_clear(capsules)
		if not is_nan(floor_y):
			for index: int in range(columns, points.size()):
				points[index].y = minf(points[index].y, floor_y)


func _add_link(from: int, to: int, squeeze: float, strength: float) -> void:
	_link_ends.append(from)
	_link_ends.append(to)
	_link_lengths.append(points[from].distance_to(points[to]))
	_link_squeeze.append(squeeze)
	_link_strength.append(strength)


func _satisfy_links(stretch: float) -> void:
	for link: int in _link_lengths.size():
		var a: int = _link_ends[link * 2]
		var b: int = _link_ends[link * 2 + 1]
		var between: Vector2 = points[b] - points[a]
		var distance: float = between.length()
		if distance < 0.0001:
			continue
		var rest: float = _link_lengths[link]
		var wanted: float = clampf(distance, rest * _link_squeeze[link], rest * (1.0 + stretch))
		if is_equal_approx(wanted, distance):
			continue
		var fix: Vector2 = between * ((distance - wanted) / distance) * _link_strength[link]
		var a_pinned: bool = a < columns
		var b_pinned: bool = b < columns
		if a_pinned and b_pinned:
			continue
		if a_pinned:
			points[b] -= fix
		elif b_pinned:
			points[a] += fix
		else:
			points[a] += fix * 0.5
			points[b] -= fix * 0.5


## Keeps each side edge on its chosen side of every capsule.
func _keep_edges_clear(capsules: Array[Capsule]) -> void:
	for capsule: Capsule in capsules:
		var axis: Vector2 = capsule.end - capsule.start
		if axis.length_squared() < 0.0001:
			continue
		for edge: int in [0, columns - 1]:
			var side: int = capsule.sides.x if edge == 0 else capsule.sides.y
			if side == 0:
				continue
			# orthogonal() points to the right of the axis, which is side -1.
			var normal: Vector2 = axis.orthogonal().normalized() * -side
			for row: int in range(1, get_rows()):
				var index: int = row * columns + edge
				points[index] = _push_out(points[index], capsule, axis, normal)


func _push_out(point: Vector2, capsule: Capsule, axis: Vector2, normal: Vector2) -> Vector2:
	var along: float = (point - capsule.start).dot(axis) / axis.length_squared()
	var nearest: Vector2 = capsule.start + axis * clampf(along, 0.0, 1.0)
	var offset: Vector2 = point - nearest
	if along > 0.0 and along < 1.0:
		var height: float = offset.dot(normal)
		if height < capsule.radius:
			return point + normal * (capsule.radius - height)
		return point
	if offset.length() < capsule.radius and offset.dot(normal) > -capsule.radius * 0.5:
		var away: Vector2 = offset.normalized() if offset.length() > 0.0001 else normal
		return nearest + away * capsule.radius
	return point
