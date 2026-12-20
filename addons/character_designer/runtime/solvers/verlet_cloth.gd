class_name VerletCloth
extends RefCounted
## A sheet of cloth made of hanging ropes, one per column, pinned along its first row.
##
## Each column swings like the rope of a [VerletChain]: it keeps its length exactly and
## each joint may only bend so far from the rest shape, which gives the soft, whipping
## follow-through of a scarf. Neighboring columns are held together loosely, so the sheet
## keeps its width but can bunch up into folds or turn edge-on and overlap itself, as real
## cloth does seen from the side. Columns are kept on their own side of each [Capsule],
## which stops cloth from passing through limbs. Sides are measured across the character,
## left and right, so a limb that swings up pushes cloth ahead of it and the cloth hangs
## over it like a curtain, rather than being flung up and over it.


## A rounded stick that the cloth stays clear of.
class Capsule:
	extends RefCounted
	var start: Vector2
	var end: Vector2
	var radius: float
	## For each column, which side of the capsule it must stay on: 1 for the right
	## (larger x), -1 for the left, 0 for no limit.
	var sides: PackedInt32Array

	func _init(
		from: Vector2, to: Vector2, thickness: float, column_sides: PackedInt32Array
	) -> void:
		start = from
		end = to
		radius = thickness
		sides = column_sides

	## Returns the left and right edges of the capsule along the horizontal line at
	## [param height], or [code]Vector2.INF[/code] if the line misses it.
	func span_at(height: float) -> Vector2:
		var left: float = INF
		var right: float = -INF
		for center: Vector2 in [start, end]:
			var rise: float = height - center.y
			if absf(rise) <= radius:
				var half: float = sqrt(radius * radius - rise * rise)
				left = minf(left, center.x - half)
				right = maxf(right, center.x + half)
		var axis: Vector2 = end - start
		if absf(axis.y) > 0.0001:
			var normal: Vector2 = axis.orthogonal().normalized() * radius
			for offset: Vector2 in [normal, -normal]:
				var along: float = (height - start.y - offset.y) / axis.y
				if along >= 0.0 and along <= 1.0:
					var x: float = start.x + offset.x + axis.x * along
					left = minf(left, x)
					right = maxf(right, x)
		return Vector2(left, right) if left <= right else Vector2.INF


## Shortest the gap between two neighboring columns may get, as a share of its rest
## length. Low values let the sheet fold and turn edge-on.
const ROW_SQUEEZE: float = 0.3
## Longest the gap between two neighboring columns may get, as a share of its rest length.
const ROW_STRETCH: float = 1.8
## Share of a gap's error fixed per pass. Below 1 keeps the sheet soft sideways.
const ROW_STRENGTH: float = 0.5
const ROW_PASSES: int = 3
## Longest time simulated in one go. Longer frames are split into equal steps, as the
## cloth's settings are tuned for 60 steps a second.
const MAX_SUBSTEP: float = 1.0 / 60.0
## Longest frame simulated at all. A longer hitch is simulated as this long, so it can't
## fling the cloth.
const MAX_FRAME: float = 1.0 / 20.0
## Times a segment is swung to clear limbs before it is pushed clear instead.
const DRAPE_TRIES: int = 3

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
## Last bend of each joint, so a bend past half a turn keeps its direction instead of
## flipping to the other side.
var _bends: PackedFloat32Array = []
## Length of the last simulated step, to keep speeds right when steps change length.
var _last_substep: float = 0.0


## Returns which side of the capsule from [param start] to [param end] the [param points]
## lie on: 1 for the right (larger x), -1 for the left. Points above or below the capsule
## don't count. Returns 0 if they lie on both sides, or touch the capsule, or none are
## beside it: such a column is left free.
static func side_of(
	points: PackedVector2Array, start: Vector2, end: Vector2, radius: float = 0.0
) -> int:
	var capsule: Capsule = Capsule.new(start, end, radius, [])
	var side: int = 0
	for point: Vector2 in points:
		var span: Vector2 = capsule.span_at(point.y)
		if span == Vector2.INF:
			continue
		var here: int = 0
		if point.x > span.y:
			here = 1
		elif point.x < span.x:
			here = -1
		if here == 0 or (side != 0 and here != side):
			return 0
		side = here
	return side


## Places the cloth at rest at [param grid] ([param column_count] points per row) and
## records its lengths.
func reset(grid: PackedVector2Array, column_count: int) -> void:
	points = grid.duplicate()
	_previous = grid.duplicate()
	columns = column_count
	_last_substep = 0.0
	_bends.resize(grid.size())
	_bends.fill(0.0)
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
	for index: int in _bends.size():
		_bends[index] = -_bends[index]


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
	if points.size() != target.size() or columns == 0 or delta <= 0.0:
		return
	var frame: float = minf(delta, MAX_FRAME)
	var count: int = ceili(frame / MAX_SUBSTEP)
	var substep: float = frame / count
	for _index: int in count:
		_substep(substep, target, gravity, capsules, floor_y, air_velocity)


func _substep(
	delta: float,
	target: PackedVector2Array,
	gravity: Vector2,
	capsules: Array[Capsule],
	floor_y: float,
	air_velocity: Vector2
) -> void:
	var frames: float = delta * 60.0
	var pull: float = 1.0 - pow(1.0 - clampf(stiffness, 0.0, 1.0), frames)
	var keep: float = pow(1.0 - clampf(drag, 0.0, 1.0), frames)
	# Verlet speeds are distances per step: rescale them if the step length changed.
	var rescale: float = delta / _last_substep if _last_substep > 0.0 else 1.0
	_last_substep = delta
	var air_step: Vector2 = air_velocity * delta
	var pinned: int = _pinned_count()
	for index: int in points.size():
		if index < pinned:
			points[index] = target[index]
			_previous[index] = target[index]
			continue
		# Drag slows the cloth relative to the air, not relative to the screen.
		var travelled: Vector2 = (points[index] - _previous[index]) * rescale
		var velocity: Vector2 = (travelled - air_step) * keep + air_step
		_previous[index] = points[index]
		var moved: Vector2 = points[index] + velocity + gravity * delta * delta
		points[index] = moved.lerp(target[index], pull)
	for _pass: int in ROW_PASSES:
		_hold_rows_together()
		_keep_clear(capsules)
	_hang_columns(target, capsules)
	if not is_nan(floor_y):
		for index: int in range(pinned, points.size()):
			points[index].y = minf(points[index].y, floor_y)


## Returns how many points, from the start, are pinned.
func _pinned_count() -> int:
	return clampi(pinned_rows, 1, maxi(get_rows(), 1)) * columns


## Loosely keeps neighboring columns at their rest gap.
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
func _hang_columns(target: PackedVector2Array, capsules: Array[Capsule]) -> void:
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
		# Measured bends wrap around at half a turn; carry on from the last one instead.
		bend = _bends[index] + angle_difference(_bends[index], bend)
		var limited: float = clampf(bend, -max_bend, max_bend)
		_bends[index] = limited
		var aim: Vector2 = Vector2.from_angle(rest_direction.angle() + limited)
		points[index] = points[above] + aim * _segment_lengths[index]
		_drape(index, above, capsules)


## Keeps each column on its chosen side of every capsule.
func _keep_clear(capsules: Array[Capsule]) -> void:
	for index: int in range(_pinned_count(), points.size()):
		points[index] = _clear_point(index, capsules)


## Swings the segment from [param above] down to point [param index] around its top until
## the point is on its column's side of every capsule, keeping the segment's length. Done
## while laying out a column, it drapes the column over a limb: everything below hangs from
## where the limb moved this point, and the point moves smoothly as the limb does.
## A limb too far out to swing clear of pushes the point sideways instead.
func _drape(index: int, above: int, capsules: Array[Capsule]) -> void:
	var top: Vector2 = points[above]
	var length: float = _segment_lengths[index]
	for _attempt: int in DRAPE_TRIES:
		var cleared: Vector2 = _clear_point(index, capsules)
		if cleared == points[index]:
			return
		var reach: float = cleared.x - top.x
		if absf(reach) >= length:
			points[index] = cleared
			return
		var drop: float = sqrt(length * length - reach * reach)
		points[index] = top + Vector2(reach, drop if points[index].y >= top.y else -drop)


## Returns where point [param index] must move to be on its column's side of every capsule.
## A point inside a capsule moves straight left or right to the capsule's edge; a point
## already past the far edge has gone around the limb and is left alone.
func _clear_point(index: int, capsules: Array[Capsule]) -> Vector2:
	var point: Vector2 = points[index]
	var column: int = index % columns
	for capsule: Capsule in capsules:
		if column >= capsule.sides.size() or capsule.sides[column] == 0:
			continue
		var span: Vector2 = capsule.span_at(point.y)
		if span == Vector2.INF or point.x <= span.x or point.x >= span.y:
			continue
		point.x = span.y if capsule.sides[column] > 0 else span.x
	return point
