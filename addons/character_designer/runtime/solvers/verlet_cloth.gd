class_name VerletCloth
extends RefCounted
## A sheet of cloth made of hanging ropes, one per column, pinned along its first row.
##
## Each column swings like the rope of a [VerletChain]: it keeps its length exactly and
## each joint may only bend so far from the rest shape, which gives the soft, whipping
## follow-through of a scarf. Neighboring columns are held together loosely, so the sheet
## keeps its width but can bunch up into folds or turn edge-on and overlap itself, as real
## cloth does seen from the side. Columns are kept on their own side of each [Capsule],
## which stops cloth from passing through limbs.


## A rounded stick that the cloth stays clear of.
class Capsule:
	extends RefCounted
	var start: Vector2
	var end: Vector2
	var radius: float
	## For each column, which side of the line from [member start] to [member end] it
	## must stay on: 1 for the left of the line, -1 for the right, 0 for no limit.
	var sides: PackedInt32Array

	func _init(
		from: Vector2, to: Vector2, thickness: float, column_sides: PackedInt32Array
	) -> void:
		start = from
		end = to
		radius = thickness
		sides = column_sides


## Shortest the gap between two neighboring columns may get, as a share of its rest
## length. Low values let the sheet fold and turn edge-on.
const ROW_SQUEEZE: float = 0.3
## Longest the gap between two neighboring columns may get, as a share of its rest length.
const ROW_STRETCH: float = 1.8
## Share of a gap's error fixed per pass. Below 1 keeps the sheet soft sideways.
const ROW_STRENGTH: float = 0.5
const ROW_PASSES: int = 3

## Current point positions, row by row.
var points: PackedVector2Array = []
## Points per row.
var columns: int = 0

## Share of speed lost per 1/60 of a second, from 0 (swings forever) to 1 (no swing).
var drag: float = 0.08
## Share of the way points are pulled toward their rest shape per 1/60 of a second.
var stiffness: float = 0.02
## Largest bend at each joint of a column away from the rest shape, in radians.
var max_bend: float = deg_to_rad(70.0)
## Rows, from the top, held exactly at their target: the pinned edge, plus any fitted
## part of a garment such as a coat's bodice.
var pinned_rows: int = 1

var _previous: PackedVector2Array = []
## Rest length of each segment, indexed by the point at its lower end.
var _segment_lengths: PackedFloat32Array = []
## Rest gap between each point and its right-hand neighbor.
var _row_gaps: PackedFloat32Array = []


## Returns which side of the line from [param start] to [param end] the [param points]
## lie on: 1 for the left (as [method Vector2.cross] counts it), -1 for the right.
## Returns 0 if they lie on both sides, or closer to the stick than [param radius], or
## nowhere beside it: such a column is left free.
static func side_of(
	points: PackedVector2Array, start: Vector2, end: Vector2, radius: float = 0.0
) -> int:
	var axis: Vector2 = end - start
	if axis.length_squared() < 0.0001:
		return 0
	var normal: Vector2 = axis.orthogonal().normalized()
	var side: int = 0
	for point: Vector2 in points:
		var along: float = (point - start).dot(axis) / axis.length_squared()
		if along < 0.0 or along > 1.0:
			continue
		# orthogonal() points to the right of the axis, which is side -1.
		var height: float = -(point - start).dot(normal)
		if absf(height) < radius:
			return 0
		var here: int = 1 if height > 0.0 else -1
		if side != 0 and here != side:
			return 0
		side = here
	return side


## Places the cloth at rest at [param grid] ([param column_count] points per row) and
## records its lengths.
func reset(grid: PackedVector2Array, column_count: int) -> void:
	points = grid.duplicate()
	_previous = grid.duplicate()
	columns = column_count
	_segment_lengths.resize(grid.size())
	_row_gaps.resize(grid.size())
	for index: int in grid.size():
		var above: int = index - columns
		_segment_lengths[index] = grid[index].distance_to(grid[above]) if above >= 0 else 0.0
		var right_edge: bool = index % columns == columns - 1
		_row_gaps[index] = 0.0 if right_edge else grid[index].distance_to(grid[index + 1])


## Returns the number of rows.
func get_rows() -> int:
	return points.size() / columns if columns > 0 else 0


## Returns the points of [param column], from the pinned edge down.
func get_column(column: int) -> PackedVector2Array:
	var line: PackedVector2Array = []
	for row: int in get_rows():
		line.append(points[row * columns + column])
	return line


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
## the cloth is pinned. Points are kept above [param floor_y] unless it is NAN.
## [param air_velocity] is how fast the cloth's surroundings move past it on top of real
## movement, for a character that runs in place, like in the designer's preview.
func step(
	delta: float,
	target: PackedVector2Array,
	gravity: Vector2,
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
	var pinned: int = _pinned_count()
	for index: int in points.size():
		if index < pinned:
			points[index] = target[index]
			_previous[index] = target[index]
			continue
		# Drag slows the cloth relative to the air, not relative to the screen.
		var velocity: Vector2 = (points[index] - _previous[index] - air_step) * keep + air_step
		_previous[index] = points[index]
		var moved: Vector2 = points[index] + velocity + gravity * delta * delta
		points[index] = moved.lerp(target[index], pull)
	for _pass: int in ROW_PASSES:
		_hold_rows_together()
		_keep_clear(capsules)
	_hang_columns(target)
	_keep_clear(capsules)
	if not is_nan(floor_y):
		for index: int in range(pinned, points.size()):
			points[index].y = minf(points[index].y, floor_y)


## Loosely keeps neighboring columns at their rest gap.
func _pinned_count() -> int:
	return clampi(pinned_rows, 1, maxi(get_rows(), 1)) * columns


func _hold_rows_together() -> void:
	for index: int in range(_pinned_count(), points.size()):
		var rest: float = _row_gaps[index]
		if rest <= 0.0:
			continue
		var between: Vector2 = points[index + 1] - points[index]
		var distance: float = between.length()
		if distance < 0.0001:
			continue
		var wanted: float = clampf(distance, rest * ROW_SQUEEZE, rest * ROW_STRETCH)
		var fix: Vector2 = between * ((distance - wanted) / distance) * ROW_STRENGTH * 0.5
		points[index] += fix
		points[index + 1] -= fix


## Lays each column out from the pinned edge down, like a rope: every segment gets its
## rest length back and bends no further than [member max_bend] from the rest shape.
func _hang_columns(target: PackedVector2Array) -> void:
	for index: int in range(_pinned_count(), points.size()):
		var above: int = index - columns
		var direction: Vector2 = points[index] - points[above]
		if direction.length_squared() < 0.000001:
			direction = target[index] - target[above]
		var rest_direction: Vector2 = target[index] - target[above]
		var bend: float = angle_difference(rest_direction.angle(), direction.angle())
		if above >= columns:
			# Measure the bend against the segment above, as a joint does.
			var parent: Vector2 = points[above] - points[above - columns]
			var rest_parent: Vector2 = target[above] - target[above - columns]
			bend = angle_difference(
				angle_difference(rest_parent.angle(), rest_direction.angle()),
				angle_difference(parent.angle(), direction.angle())
			)
			rest_direction = rest_direction.rotated(
				angle_difference(rest_parent.angle(), parent.angle())
			)
		var limited: float = clampf(bend, -max_bend, max_bend)
		var aim: Vector2 = Vector2.from_angle(rest_direction.angle() + limited)
		points[index] = points[above] + aim * _segment_lengths[index]


## Keeps each column on its chosen side of every capsule.
func _keep_clear(capsules: Array[Capsule]) -> void:
	for capsule: Capsule in capsules:
		var axis: Vector2 = capsule.end - capsule.start
		if axis.length_squared() < 0.0001:
			continue
		var right: Vector2 = axis.orthogonal().normalized()
		for column: int in mini(columns, capsule.sides.size()):
			var side: int = capsule.sides[column]
			if side == 0:
				continue
			var normal: Vector2 = right * -side
			for row: int in range(clampi(pinned_rows, 1, get_rows()), get_rows()):
				var index: int = row * columns + column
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
