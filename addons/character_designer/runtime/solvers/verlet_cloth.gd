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
	## Points out of the limb on its right side.
	var _normal: Vector2

	func _init(
		from: Vector2, to: Vector2, thickness: float, column_sides: PackedInt32Array
	) -> void:
		radius = thickness
		sides = column_sides
		place(from, to)

	func place(from: Vector2, to: Vector2) -> void:
		start = from
		end = to
		var reach: float = radius * sqrt(1.0 + SLOPE_ABOVE * SLOPE_ABOVE)
		clear_right = maxf(from.x, to.x) + reach
		clear_left = minf(from.x, to.x) - reach
		_normal = (to - from).orthogonal().normalized()
		if _normal.x < 0.0:
			_normal = -_normal

	## Returns how far sideways [param point] must move to be clear on [param side], 0 or
	## more.
	func push_for(point: Vector2, side: int) -> float:
		var reach: float = maxf(_reach_of(start, point.y, side), _reach_of(end, point.y, side))
		# Between the rounded ends the limb's edge is a straight line.
		var normal: Vector2 = _normal * side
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
## The squares of these, to compare without a square root.
const LEAST_SQUARE: float = ROW_SQUEEZE * ROW_SQUEEZE
const MOST_SQUARE: float = ROW_STRETCH * ROW_STRETCH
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
## The square of the distance from each point to the one two rows above it when the column is
## straight. 0 in the first two rows.
var _span_squares: PackedFloat32Array = []
## Rest gap between each point and its right-hand neighbor.
var _row_gaps: PackedFloat32Array = []
## Where each point was before the current step. What limbs and the floor push a point is
## added here too, so that it doesn't count as speed.
var _before: PackedVector2Array = []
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
	_segment_lengths.resize(grid.size())
	_span_squares.resize(grid.size())
	_span_squares.fill(0.0)
	_row_gaps.resize(grid.size())
	for index: int in grid.size():
		var above: int = index - columns
		_segment_lengths[index] = grid[index].distance_to(grid[above]) if above >= 0 else 0.0
		if above >= columns:
			_span_squares[index] = pow(_segment_lengths[index] + _segment_lengths[above], 2.0)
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
	# On frames without a glide the limbs stay where they are.
	var limbs: Array[Capsule] = capsules
	if glide:
		limbs = []
		for capsule: Capsule in capsules:
			limbs.append(Capsule.new(capsule.start, capsule.end, capsule.radius, capsule.sides))
	for index: int in count:
		var share: float = float(index + 1) / count
		if glide:
			for limb: int in limbs.size():
				var earlier: Capsule = _last_capsules[limb]
				var later: Capsule = capsules[limb]
				limbs[limb].place(
					earlier.start.lerp(later.start, share), earlier.end.lerp(later.end, share)
				)
		_substep(frame / count, target, share, gravity, limbs, floors, air_velocity)
	_last_target = target.duplicate()
	_last_capsules = capsules.duplicate()


## Hundreds of points go through this every frame, so it and the methods it calls keep what
## they work on in local variables instead of reading it back.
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
	_before = points.duplicate()
	# Drag slows the cloth relative to the air, not relative to the screen.
	var slowed: Transform2D = Transform2D(
		Vector2(keep, 0.0), Vector2(0.0, keep), air_velocity - air_velocity * keep + gravity * delta
	)
	_velocities = slowed * _velocities
	for index: int in pinned:
		points[index] = _last_target[index].lerp(target[index], share)
	for index: int in range(pinned, points.size()):
		var at: Vector2 = points[index]
		var goal: Vector2 = _last_target[index].lerp(target[index], share)
		points[index] = at + (_velocities[index] + (goal - at) * spring) * delta
	# The first segments bend against the way the cloth hangs at rest.
	var hangs: PackedVector2Array = []
	if pinned == columns and points.size() > columns:
		for column: int in columns:
			var upper: Vector2 = _last_target[column].lerp(target[column], share)
			var lower: int = column + columns
			hangs.append(upper - (_last_target[lower].lerp(target[lower], share) - upper))
	for _pass: int in PASSES:
		_hold_rows_together(pinned)
		_hold_columns(pinned, hangs)
		_keep_clear(pinned, capsules, floors)
	for index: int in range(pinned, points.size()):
		_velocities[index] = (points[index] - _before[index]) / delta


## Returns how many points, from the start, are pinned.
func _pinned_count() -> int:
	return clampi(pinned_rows, 1, maxi(get_rows(), 1)) * columns


## Loosely keeps neighboring columns at their rest gap, and inner columns evenly spread.
func _hold_rows_together(pinned: int) -> void:
	for start: int in range(pinned, points.size(), columns):
		var left: Vector2 = Vector2.ZERO
		var here: Vector2 = points[start]
		for index: int in range(start, start + columns - 1):
			var right: Vector2 = points[index + 1]
			var rest: float = _row_gaps[index]
			if rest > 0.0:
				var between: Vector2 = right - here
				var square: float = between.length_squared()
				rest *= rest
				# Most gaps are fine.
				if square < rest * LEAST_SQUARE or square > rest * MOST_SQUARE:
					rest = _row_gaps[index]
					var distance: float = maxf(between.length(), 0.0001)
					var wanted: float = clampf(distance, rest * ROW_SQUEEZE, rest * ROW_STRETCH)
					between *= (distance - wanted) / distance * ROW_STRENGTH * 0.5
					here += between
					right -= between
				if index > start:
					var uneven: Vector2 = ((left + right) * 0.5 - here) * ROW_EVENNESS
					here += uneven
					uneven *= 0.5
					points[index - 1] = left - uneven
					right -= uneven
			points[index] = here
			left = here
			here = right
		points[start + columns - 1] = here


## Gives every segment of the columns its rest length back, and keeps joints from bending
## further than [member max_bend] by keeping the points on either side of them apart.
## Without fitted rows, [param hangs] holds a point above each pinned one, against which the
## first segment bends.
func _hold_columns(pinned: int, hangs: PackedVector2Array) -> void:
	var straightness: float = cos(clampf(max_bend, 0.0, PI) * 0.5)
	var closest: float = straightness * straightness
	for column: int in columns:
		# The two points above the one that is worked on, and how much of a correction each
		# takes. The first are fixed.
		var above: Vector2 = points[pinned - columns + column]
		var top: Vector2 = points[maxi(pinned - 2 * columns, 0) + column]
		var above_share: float = 0.0
		var top_share: float = 0.0
		for index: int in range(pinned + column, points.size(), columns):
			var here: Vector2 = points[index]
			var length: float = _segment_lengths[index]
			var fix: Vector2 = here - above
			# As much as the segment is too short. The tiny number is for one without length.
			fix *= length / (fix.length() + 0.000001) - 1.0
			here += fix * (1.0 - above_share)
			above -= fix * above_share
			var span: float = _span_squares[index]
			if span > 0.0:
				var apart: float = top.distance_squared_to(here)
				# Most joints are fine.
				if apart < span * closest or apart > span:
					var distance: float = maxf(sqrt(apart), 0.0001)
					span = sqrt(span)
					fix = here - top
					fix *= clampf(distance, span * straightness, span) / distance - 1.0
					# Both points move, unless the upper one is fixed.
					here += fix * (1.0 - top_share)
					if top_share > 0.0:
						points[index - 2 * columns] = top - fix * top_share
			elif not hangs.is_empty():
				var from_top: Vector2 = here - hangs[column]
				var nearest: float = 2.0 * length * straightness
				if from_top.length() < nearest:
					here += from_top.normalized() * (nearest - from_top.length())
			points[index - columns] = above
			top = above
			above = here
			top_share = above_share
			above_share = 0.5
		points[points.size() - columns + column] = above


## Pushes points to their column's side of every limb, and above the floor. Fitted rows
## below the pinned edge give way too, as a coat's waist does to a raised thigh.
func _keep_clear(pinned: int, capsules: Array[Capsule], floors: PackedFloat32Array) -> void:
	for capsule: Capsule in capsules:
		var clear_right: float = capsule.clear_right
		var clear_left: float = capsule.clear_left
		for column: int in mini(capsule.sides.size(), columns):
			var side: int = capsule.sides[column]
			if side == 0:
				continue
			for index: int in range(columns + column, points.size(), columns):
				var at: Vector2 = points[index]
				if at.x > clear_right if side > 0 else at.x < clear_left:
					continue
				var push: float = capsule.push_for(at, side) * side
				points[index].x += push
				_before[index].x += push
	if floors.is_empty():
		return
	for index: int in range(maxi(pinned, columns), points.size()):
		var depth: float = points[index].y - floors[index]
		if depth > 0.0:
			_before[index].y -= depth
			points[index].y = floors[index]
