class_name VerletCloth
extends RefCounted
## A sheet of cloth made of hanging ropes, one per column, pinned along its first row.
##
## Each column swings like a scarf: it keeps its length and its joints may only bend so
## far. Neighboring columns are held together loosely, so the sheet keeps its width but
## can bunch up or spread out as limbs move inside it.
##
## Three things keep it calm. Every frame is simulated in several short steps, with the
## pinned edge and the limbs gliding from where they were to where they are now. Limits
## share each correction between the points they join, so none of them adds energy. And
## limbs move the cloth without throwing it: a push changes where a point is, not how fast
## it is going.


## A limb the cloth stays clear of, as a rounded stick. It pushes cloth sideways only, and
## props it up a little above and below itself, as a knee does under a coat: the push fades
## with height instead of ending at the limb's edge. That keeps it smooth however the limb
## moves, so cloth never snaps from one side of a limb to the other.
class Capsule:
	extends RefCounted
	## How much closer to the body cloth may be per pixel above the limb.
	const SLOPE_ABOVE: float = 1.4
	## How much closer to the body cloth may be per pixel below the limb.
	const SLOPE_BELOW: float = 0.2

	var start: Vector2
	var end: Vector2
	var radius: float
	## For each column, which side of the limb it must stay on: 1 for the right
	## (larger x), -1 for the left, 0 for no limit.
	var sides: PackedInt32Array
	## Cloth further right than this, or further left than the other, is clear of the limb.
	var clear_right: float
	var clear_left: float

	func _init(
		from: Vector2, to: Vector2, thickness: float, column_sides: PackedInt32Array
	) -> void:
		start = from
		end = to
		radius = thickness
		sides = column_sides
		var reach: float = thickness * sqrt(1.0 + SLOPE_ABOVE * SLOPE_ABOVE)
		clear_right = maxf(from.x, to.x) + reach
		clear_left = minf(from.x, to.x) - reach

	## Returns this limb on its way here from [param earlier], [param share] of the way.
	func blended_from(earlier: Capsule, share: float) -> Capsule:
		return Capsule.new(
			earlier.start.lerp(start, share), earlier.end.lerp(end, share), radius, sides
		)

	## Returns how far sideways [param point] must move to be clear on [param side], 0 or
	## more.
	func push_for(point: Vector2, side: int) -> float:
		var reach: float = maxf(_reach_of(start, point.y, side), _reach_of(end, point.y, side))
		# Between the rounded ends the limb's edge is a straight line.
		var normal: Vector2 = (end - start).orthogonal().normalized()
		if normal.x * side < 0.0:
			normal = -normal
		var rise: float = end.y - start.y
		if absf(rise) > 0.001:
			var along: float = (point.y - start.y - normal.y * radius) / rise
			if along > 0.0 and along < 1.0:
				var edge: float = lerpf(start.x, end.x, along) + normal.x * radius
				reach = maxf(reach, edge * side)
		return maxf(reach - point.x * side, 0.0)

	## Returns how far toward [param side] one rounded end of the limb holds cloth at
	## [param height]: along its circle, then down a slope that touches the circle.
	func _reach_of(tip: Vector2, height: float, side: int) -> float:
		var away: float = absf(height - tip.y)
		var slope: float = SLOPE_BELOW if height > tip.y else SLOPE_ABOVE
		var steepness: float = sqrt(1.0 + slope * slope)
		if away * steepness < radius * slope:
			return tip.x * side + sqrt(radius * radius - away * away)
		return tip.x * side + radius * steepness - away * slope


## Shortest the gap between two neighboring columns may get, as a share of its rest length.
const ROW_SQUEEZE: float = 0.4
## Longest the gap between two neighboring columns may get, as a share of its rest length.
const ROW_STRETCH: float = 1.5
## Share of a gap's error fixed per pass. Below 1 keeps the sheet soft sideways.
const ROW_STRENGTH: float = 0.4
## Share of the way each point moves per pass toward the middle of its left and right
## neighbors, so inner columns follow the edges and stay in order.
const ROW_EVENNESS: float = 0.15
const PASSES: int = 2
## Longest step simulated in one go. Frames are split into equal steps no longer than this.
const MAX_SUBSTEP: float = 1.0 / 240.0
## Longest frame simulated at all. A longer hitch is simulated as this long, so it can't
## fling the cloth.
const MAX_FRAME: float = 1.0 / 20.0

## Current point positions, row by row.
var points: PackedVector2Array = []
## Points per row.
var columns: int = 0

## Share of speed lost per 1/60 of a second, from 0 (swings forever) to 1 (no swing).
var drag: float = 0.08
## Share of the way points are pulled toward their rest shape per 1/60 of a second.
var stiffness: float = 0.02
## Largest bend at each joint of a column, in radians. A strong push can bend it a bit more.
var max_bend: float = deg_to_rad(70.0)
## Rows, from the top, held exactly at their target: the pinned edge, plus any fitted
## part of a garment such as a coat's bodice.
var pinned_rows: int = 1

var _velocities: PackedVector2Array = []
## Rest length of each segment, indexed by the point at its lower end.
var _segment_lengths: PackedFloat32Array = []
## Rest gap between each point and its right-hand neighbor.
var _row_gaps: PackedFloat32Array = []
## How far limbs and the floor moved each point in the current step.
var _pushes: PackedVector2Array = []
## Where the target and the limbs were last frame.
var _last_target: PackedVector2Array = []
var _last_capsules: Array[Capsule] = []


## Returns which side of the limb from [param start] to [param end] the [param line] of
## points lies on: 1 for the right (larger x), -1 for the left. Points above or below the
## limb don't count. Returns 0 if they lie on both sides, or touch the limb, or none are
## beside it.
static func side_of(
	line: PackedVector2Array, start: Vector2, end: Vector2, radius: float = 0.0
) -> int:
	var side: int = 0
	for point: Vector2 in line:
		if point.y < minf(start.y, end.y) or point.y > maxf(start.y, end.y):
			continue
		var along: float = inverse_lerp(start.y, end.y, point.y) if start.y != end.y else 0.5
		var across: float = point.x - lerpf(start.x, end.x, along)
		var here: int = 0 if absf(across) < radius else int(signf(across))
		if here == 0 or (side != 0 and here != side):
			return 0
		side = here
	return side


## Places the cloth at rest at [param grid] ([param column_count] points per row) and
## records its lengths.
func reset(grid: PackedVector2Array, column_count: int) -> void:
	points = grid.duplicate()
	columns = column_count
	_last_target = grid.duplicate()
	_last_capsules = []
	_velocities.resize(grid.size())
	_velocities.fill(Vector2.ZERO)
	_pushes.resize(grid.size())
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
	var shift: Transform2D = Transform2D(0.0, offset)
	points = shift * points
	_last_target = shift * _last_target
	for capsule: Capsule in _last_capsules:
		capsule.start += offset
		capsule.end += offset


## Flips the cloth left to right around the vertical line at [param axis_x], so it stays
## put when the character turns around. [param axis_speed] is how fast that line moves
## sideways: only movement relative to the character is flipped.
func mirror(axis_x: float, axis_speed: float = 0.0) -> void:
	var flip: Transform2D = Transform2D(Vector2.LEFT, Vector2.DOWN, Vector2(2.0 * axis_x, 0.0))
	points = flip * points
	_last_target = flip * _last_target
	_last_capsules = []
	for index: int in _velocities.size():
		_velocities[index].x = 2.0 * axis_speed - _velocities[index].x


## Advances the cloth by [param delta] seconds.
## [param target] is where every point would be with no physics; its first row is where
## the cloth is pinned. [param floors] is the height of the ground under each
## point, or empty for no ground.
## [param air_velocity] is how fast the cloth's surroundings move past it on top of real
## movement, for a character that runs in place, like in the designer's preview.
func step(
	delta: float,
	target: PackedVector2Array,
	gravity: Vector2,
	capsules: Array[Capsule],
	floors: PackedFloat32Array,
	air_velocity: Vector2 = Vector2.ZERO
) -> void:
	if points.size() != target.size() or columns == 0 or delta <= 0.0:
		return
	var frame: float = minf(delta, MAX_FRAME)
	# The small allowance keeps rounding from adding a step.
	var count: int = maxi(ceili(frame / MAX_SUBSTEP - 0.01), 1)
	var glide: bool = _last_capsules.size() == capsules.size()
	for index: int in count:
		var share: float = float(index + 1) / count
		var limbs: Array[Capsule] = capsules
		if glide:
			limbs = []
			for limb: int in capsules.size():
				limbs.append(capsules[limb].blended_from(_last_capsules[limb], share))
		_substep(frame / count, target, share, gravity, limbs, floors, air_velocity)
	_last_target = target.duplicate()
	_last_capsules = capsules.duplicate()


func _substep(
	delta: float,
	target: PackedVector2Array,
	share: float,
	gravity: Vector2,
	capsules: Array[Capsule],
	floors: PackedFloat32Array,
	air_velocity: Vector2
) -> void:
	var keep: float = pow(1.0 - clampf(drag, 0.0, 1.0), delta * 60.0)
	var spring: float = clampf(stiffness, 0.0, 1.0) * 3600.0 * delta
	var pinned: int = _pinned_count()
	var before: PackedVector2Array = points.duplicate()
	var goals: PackedVector2Array = target.duplicate()
	for index: int in goals.size():
		goals[index] = _last_target[index].lerp(target[index], share)
	for index: int in pinned:
		points[index] = goals[index]
	for index: int in range(pinned, points.size()):
		# Drag slows the cloth relative to the air, not relative to the screen.
		var velocity: Vector2 = (_velocities[index] - air_velocity) * keep + air_velocity
		velocity += gravity * delta + (goals[index] - points[index]) * spring
		points[index] += velocity * delta
	_pushes.fill(Vector2.ZERO)
	for _pass: int in PASSES:
		_hold_rows_together(pinned)
		_hold_columns(pinned, goals)
		_keep_clear(pinned, capsules, floors)
	for index: int in range(pinned, points.size()):
		_velocities[index] = (points[index] - _pushes[index] - before[index]) / delta


## Returns how many points, from the start, are pinned.
func _pinned_count() -> int:
	return clampi(pinned_rows, 1, maxi(get_rows(), 1)) * columns


## Loosely keeps neighboring columns at their rest gap, and inner columns evenly spread.
func _hold_rows_together(pinned: int) -> void:
	for index: int in range(pinned, points.size()):
		var rest: float = _row_gaps[index]
		if rest <= 0.0:
			continue
		var between: Vector2 = points[index + 1] - points[index]
		var distance: float = maxf(between.length(), 0.0001)
		var wanted: float = clampf(distance, rest * ROW_SQUEEZE, rest * ROW_STRETCH)
		if wanted != distance:
			var fix: Vector2 = between * ((distance - wanted) / distance) * ROW_STRENGTH * 0.5
			points[index] += fix
			points[index + 1] -= fix
		if index % columns == 0:
			continue
		var uneven: Vector2 = (points[index - 1] + points[index + 1]) * 0.5 - points[index]
		uneven *= ROW_EVENNESS
		points[index] += uneven
		uneven *= 0.5
		points[index - 1] -= uneven
		points[index + 1] -= uneven


## Gives every segment of the columns its rest length back, and keeps joints from bending
## further than [member max_bend] by keeping the points on either side of them apart.
func _hold_columns(pinned: int, goals: PackedVector2Array) -> void:
	var straightness: float = cos(clampf(max_bend, 0.0, PI) * 0.5)
	for index: int in range(pinned, points.size()):
		var above: int = index - columns
		var length: float = _segment_lengths[index]
		var segment: Vector2 = points[index] - points[above]
		var distance: float = maxf(segment.length(), 0.0001)
		# How much too short the segment is.
		segment *= (length - distance) / distance
		if above < pinned:
			points[index] += segment
		else:
			segment *= 0.5
			points[index] += segment
			points[above] -= segment
		var top: int = above - columns
		if top >= 0:
			var span: float = length + _segment_lengths[above]
			var nearest: float = span * straightness
			var apart: float = points[top].distance_squared_to(points[index])
			# Most joints are fine, and asking first is quicker than the call.
			if apart < nearest * nearest or apart > span * span:
				_hold_apart(top, index, nearest, span, top < pinned)
		else:
			# The first segment bends against the way the cloth hangs at rest.
			var hang: Vector2 = goals[index] - goals[above]
			var from_top: Vector2 = points[index] - (goals[above] - hang)
			var nearest: float = 2.0 * length * straightness
			if from_top.length() < nearest:
				points[index] += from_top.normalized() * (nearest - from_top.length())


## Moves two points of a column so their distance is between [param nearest] and
## [param furthest]. Both move, unless the upper one is [param fixed].
func _hold_apart(upper: int, lower: int, nearest: float, furthest: float, fixed: bool) -> void:
	var between: Vector2 = points[lower] - points[upper]
	var distance: float = maxf(between.length(), 0.0001)
	var wanted: float = clampf(distance, nearest, furthest)
	if wanted == distance:
		return
	var fix: Vector2 = between * ((wanted - distance) / distance)
	if fixed:
		points[lower] += fix
	else:
		points[lower] += fix * 0.5
		points[upper] -= fix * 0.5


## Pushes points to their column's side of every limb, and above the floor. Fitted rows
## below the pinned edge give way too, as a coat's waist does to a raised thigh.
func _keep_clear(pinned: int, capsules: Array[Capsule], floors: PackedFloat32Array) -> void:
	for capsule: Capsule in capsules:
		for column: int in mini(capsule.sides.size(), columns):
			var side: int = capsule.sides[column]
			if side == 0:
				continue
			for index: int in range(columns + column, points.size(), columns):
				var at: Vector2 = points[index]
				if at.x > capsule.clear_right if side > 0 else at.x < capsule.clear_left:
					continue
				var push: float = capsule.push_for(at, side) * side
				points[index].x += push
				_pushes[index].x += push
	if floors.is_empty():
		return
	for index: int in range(maxi(pinned, columns), points.size()):
		var above_floor: float = minf(points[index].y, floors[index])
		_pushes[index].y += above_floor - points[index].y
		points[index].y = above_floor
