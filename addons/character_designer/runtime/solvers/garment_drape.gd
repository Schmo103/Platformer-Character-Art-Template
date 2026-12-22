class_name GarmentDrape
extends RefCounted
## Cloth that goes around the legs: skirts, coats, robes and long shirts.
##
## Legs don't push this cloth, it is laid over them. Its front and back edge are followed
## down from the waist, row by row. Each row hangs its own way, and swings there like a
## scarf, unless a leg is further out: then it lies on the leg. So the cloth always covers the
## thighs, keeps its length, and can't tangle or be thrown, whatever the legs do. The columns
## between the edges are spread evenly over the legs.
##
## Everything is in rig space, with angles from straight down: positive is outward, so to the
## front for the front edge and to the back for the back edge. When the whole body is turned
## over, as in a roll, the cloth doesn't hang but goes along the legs, however they are tucked.


## A round spot on a leg that the cloth lies over: on the thigh, the knee or the ankle.
class Joint:
	extends RefCounted
	var place: Vector2
	var radius: float
	## Thighs and knees lift the cloth all the way. A shin or foot only lifts it so far, and
	## then comes out from under it, as when kicking.
	var is_thigh: bool
	## How far down a straight leg it is.
	var reach: float

	func _init(at: Vector2, thickness: float, on_thigh: bool, down_leg: float) -> void:
		place = at
		radius = thickness
		is_thigh = on_thigh
		reach = down_leg


## One side of the garment as it hangs now.
class Edge:
	extends RefCounted
	var column: int
	## 1 for the front edge, -1 for the back edge.
	var side: float
	## Length and rest angle of the piece above each row.
	var lengths: PackedFloat32Array = []
	var angles: PackedFloat32Array = []
	## How far each row swings from its rest angle, and how fast.
	var swings: PackedFloat32Array = []
	var speeds: PackedFloat32Array = []
	## How far each row is below the last fixed one when nothing lifts it.
	var drops: PackedFloat32Array = []
	var line: PackedVector2Array = []


## Highest a knee lifts the cloth.
const KNEE_LIFT: float = deg_to_rad(150.0)
## Highest a shin lifts the cloth, for the front and the back edge.
const SHIN_LIFT_AHEAD: float = deg_to_rad(42.0)
const SHIN_LIFT_BEHIND: float = deg_to_rad(64.0)
## Angle over which a lift slows down before its limit.
const LIFT_SOFTNESS: float = deg_to_rad(16.0)
## A joint this far to the outside may as well be one the cloth already went past.
const BEHIND: float = deg_to_rad(100.0)
## Cloth this much further down than a joint, as a share, has gone past it.
const PASSED: float = 1.4
## Swings per second at the top and at the hem. The hem is slower, so a swing runs down the
## cloth as a wave.
const TOP_RATE: float = 3.4
const HEM_RATE: float = 1.7
const SWING_DAMPING: float = 0.42
## Furthest wind and movement swing the cloth.
const MOST_LEAN: float = deg_to_rad(38.0)
const MOST_FLARE: float = deg_to_rad(30.0)
## Fastest a leg sends the cloth off, in radians per second.
const FASTEST_SEND: float = 2.0
## Flutter of the hem at a full run.
const FLUTTER: float = deg_to_rad(4.5)
const FLUTTER_RATE: float = 8.5
const FLUTTER_SPEED: float = 260.0
## How much of an edge's lift the cloth beside it hangs down again.
const SAG: float = 2.2
## Hips turned this far mean a body that is lying or rolling.
const TIPPED_OVER: float = deg_to_rad(50.0)

## The cloth as it hangs now, row by row.
var points: PackedVector2Array = []

var _grid: PackedVector2Array = []
var _columns: int = 0
var _rows: int = 0
var _fitted: int = 1
## First row that gives way to a raised thigh.
var _loose: int = 1
var _front: Edge
var _back: Edge
## For each row, where its points are between the edges: x along the line from back to front, y
## beside it.
var _spreads: Array[PackedVector2Array] = []
## How much each point sags when the front edge (x) or the back edge (y) of its row is lifted.
var _sags: PackedVector2Array = []
var _rate: float = 1.0
var _max_bend: float = 0.5
var _clock: float = 0.0


## [param grid] is the cloth at rest, in its bone's space, and [param at_rest] the same in rig
## space. Rows that start above [param hip_height] stay fixed to the bone.
func setup(
	part: ClothPart, grid: PackedVector2Array, at_rest: PackedVector2Array, hip_height: float
) -> void:
	_grid = grid
	_columns = part.columns
	_rows = part.rows
	_fitted = clampi(part.fitted_rows, 1, _rows)
	_max_bend = maxf(part.max_bend, deg_to_rad(12.0))
	# Stiff cloth swings faster and so less far.
	_rate = 1.0 + 3.0 * part.stiffness
	_loose = 1
	while _loose < _fitted and at_rest[_loose * _columns].y < hip_height:
		_loose += 1
	var last: int = _columns - 1
	var starts_in_front: bool = at_rest[0].x >= at_rest[last].x
	_front = _create_edge(at_rest, 0 if starts_in_front else last, 1.0)
	_back = _create_edge(at_rest, last if starts_in_front else 0, -1.0)
	_spreads.clear()
	_sags.clear()
	for row: int in _rows:
		_spreads.append(PackedVector2Array())
	for index: int in at_rest.size():
		var row: int = index / _columns
		var across: Vector2 = _front.line[row] - _back.line[row]
		var spot: Vector2 = at_rest[index] - _back.line[row]
		var size: float = maxf(across.length_squared(), 0.01)
		var spread: Vector2 = Vector2(spot.dot(across), across.cross(spot)) / size
		_spreads[row].append(spread)
		var to_front: float = clampf(spread.x, 0.0, 1.0)
		var to_back: float = 1.0 - to_front
		_sags.append(Vector2(to_front, to_back) * to_front * to_back * SAG)


func _create_edge(at_rest: PackedVector2Array, column: int, side: float) -> Edge:
	var edge: Edge = Edge.new()
	edge.column = column
	edge.side = side
	for row: int in _rows:
		var spot: Vector2 = at_rest[row * _columns + column]
		var piece: Vector2 = spot - edge.line[row - 1] if row > 0 else Vector2.ZERO
		edge.line.append(spot)
		edge.lengths.append(piece.length())
		edge.angles.append(atan2(piece.x * side, piece.y) if row > 0 else 0.0)
		edge.drops.append(maxf(spot.y - at_rest[(_loose - 1) * _columns + column].y, 0.0))
	edge.swings.resize(_rows)
	edge.speeds.resize(_rows)
	return edge


## Hangs the cloth still, as it is drawn, on a bone at [param bone].
func reset(bone: Transform2D) -> void:
	points = bone * _grid
	for edge: Edge in [_front, _back]:
		edge.swings.fill(0.0)
		edge.speeds.fill(0.0)


## Call when the character turned around: what trailed behind is now in front.
func swap_sides() -> void:
	var swings: PackedFloat32Array = _front.swings
	var speeds: PackedFloat32Array = _front.speeds
	_front.swings = _back.swings
	_front.speeds = _back.speeds
	_back.swings = swings
	_back.speeds = speeds


## Moves on by [param delta] seconds.
## [param bone] is where the cloth hangs, [param hips] where the legs hang, [param joints]
## what the cloth lies over and [param pull] how far moving air pushes it: x to the front and y
## outward, in radians. [param flutter] is from 0 to 1. [param ground] may be null.
func step(
	delta: float,
	bone: Transform2D,
	hips: Transform2D,
	joints: Array[Joint],
	pull: Vector2,
	flutter: float,
	ground: GroundProfile
) -> void:
	if delta <= 0.0:
		return
	_clock = fmod(_clock + delta, 1000.0)
	points = bone * _grid
	var upright: float = 1.0 - smoothstep(0.0, TIPPED_OVER, absf(hips.get_rotation()))
	var downs: PackedFloat32Array = _down_angles(hips, 1.0 - upright, joints)
	for edge: Edge in [_front, _back]:
		var lean: float = clampf(pull.x, -MOST_LEAN, MOST_LEAN) * edge.side
		var flare: float = clampf(pull.y, -MOST_FLARE * 0.2, MOST_FLARE)
		_swing(edge, minf(delta, 0.05), (lean + flare) * upright, flutter * upright)
		_lay(edge, minf(delta, 0.05), downs, joints, ground)
	points.resize(_loose * _columns)
	for row: int in range(_loose, _rows):
		var back: Vector2 = _back.line[row]
		var across: Vector2 = _front.line[row] - back
		points.append_array(Transform2D(across, -across.orthogonal(), back) * _spreads[row])
		# Where a leg lifts an edge, the cloth beside it falls over the side of the leg.
		var lifts: Vector2 = Vector2(_lift_of(_front, row), _lift_of(_back, row)) * upright
		if lifts != Vector2.ZERO:
			for index: int in range(row * _columns, points.size()):
				points[index].y += lifts.dot(_sags[index])


## Returns how much higher the row is on [param edge] than when it hangs straight down.
func _lift_of(edge: Edge, row: int) -> float:
	return maxf(edge.drops[row] - (edge.line[row].y - edge.line[_loose - 1].y), 0.0)


## Returns, for each row, how far "down" is turned: not at all while standing, and along the
## legs once the body is turned over, for [param tipped] from 0 to 1.
func _down_angles(hips: Transform2D, tipped: float, joints: Array[Joint]) -> PackedFloat32Array:
	var angles: PackedFloat32Array = []
	angles.resize(_rows)
	if tipped <= 0.0:
		return angles
	var knees: Vector2 = _middle_of(joints, true, hips * Vector2(0.0, 1.0))
	var feet: Vector2 = _middle_of(joints, false, 2.0 * knees - hips.origin)
	var thigh: float = hips.origin.distance_to(knees)
	var along_thigh: float = Vector2.DOWN.angle_to(knees - hips.origin)
	var along_shin: float = Vector2.DOWN.angle_to(feet - knees)
	var length: float = 0.0
	for row: int in range(_loose, _rows):
		length += _front.lengths[row]
		var past_knee: float = smoothstep(0.7 * thigh, 1.3 * thigh, length)
		var along: float = lerp_angle(along_thigh, along_shin, past_knee)
		# The waist follows the hips, and the rows below bend from there toward the legs.
		along = lerp_angle(hips.get_rotation(), along, smoothstep(0.0, 0.5 * thigh, length))
		angles[row] = lerp_angle(0.0, along, tipped)
	return angles


## Returns the middle of the knees, or of the feet, or [param otherwise] if there are none.
func _middle_of(joints: Array[Joint], knees: bool, otherwise: Vector2) -> Vector2:
	var sum: Vector2 = Vector2.ZERO
	var count: int = 0
	var lowest: float = 0.0
	for joint: Joint in joints:
		if joint.is_thigh == knees:
			lowest = maxf(lowest, joint.reach)
	for joint: Joint in joints:
		if joint.is_thigh == knees and is_equal_approx(joint.reach, lowest):
			sum += joint.place
			count += 1
	return sum / count if count > 0 else otherwise


## Swings each row toward where the air pushes it.
func _swing(edge: Edge, delta: float, push: float, flutter: float) -> void:
	for row: int in range(_fitted, _rows):
		var down: float = float(row - _fitted + 1) / (_rows - _fitted)
		var wave: float = sin(_clock * FLUTTER_RATE - row * 0.75) * edge.side
		var goal: float = push * lerpf(0.45, 1.0, down) + wave * FLUTTER * flutter * down
		var rate: float = lerpf(TOP_RATE, HEM_RATE, down) * _rate * TAU
		# Solved for the end of the step, which stays calm however long the step is.
		var speed: float = edge.speeds[row] + rate * rate * delta * (goal - edge.swings[row])
		speed /= 1.0 + 2.0 * SWING_DAMPING * rate * delta + rate * rate * delta * delta
		edge.speeds[row] = speed
		edge.swings[row] += speed * delta


## Follows the edge down from the waist, over the legs.
func _lay(
	edge: Edge, delta: float, downs: PackedFloat32Array, joints: Array[Joint], ground: GroundProfile
) -> void:
	for row: int in _loose:
		edge.line[row] = points[row * _columns + edge.column]
	var spot: Vector2 = edge.line[_loose - 1]
	var above: float = -INF
	var length: float = 0.0
	var side: float = edge.side
	var is_over_ground: bool = ground != null and ground.has_ground()
	for row: int in range(_loose, _rows):
		var outward: Vector2 = Vector2(side, 0.0)
		var down: Vector2 = Vector2.DOWN
		if downs[row] != 0.0:
			outward = outward.rotated(downs[row])
			down = down.rotated(downs[row])
		var free: float = 0.0
		if row < _fitted:
			var piece: Vector2 = points[row * _columns + edge.column]
			piece -= points[(row - 1) * _columns + edge.column]
			free = atan2(piece.dot(outward), piece.dot(down))
		else:
			free = edge.angles[row] + edge.swings[row]
		var angle: float = maxf(free, above - _max_bend)
		for joint: Joint in joints:
			var way: Vector2 = joint.place - spot
			var ahead: float = way.dot(down)
			if ahead < 0.0 and length >= joint.reach * PASSED:
				# Long past it, as most rows are.
				angle = maxf(angle, 0.0)
				continue
			var over: float = _angle_over(joint, way, atan2(way.dot(outward), ahead), side)
			if over > BEHIND or ahead < 0.0:
				over *= 1.0 - smoothstep(joint.reach, joint.reach * PASSED, length)
			angle = maxf(angle, over)
		if row >= _fitted and angle > free:
			# Lying on a leg. When the leg leaves, the cloth swings down from here.
			var swing: float = angle - edge.angles[row]
			var speed: float = (swing - edge.swings[row]) / delta
			edge.speeds[row] = clampf(speed, -FASTEST_SEND, FASTEST_SEND)
			edge.swings[row] = swing
		above = angle
		length += edge.lengths[row]
		spot += (outward * sin(angle) + down * cos(angle)) * edge.lengths[row]
		if is_over_ground:
			spot.y = minf(spot.y, ground.height_at(spot.x))
		edge.line[row] = spot


## Returns the angle at which cloth goes past the outer side of [param joint], whose middle is
## [param way] from the cloth, at [param angle].
func _angle_over(joint: Joint, way: Vector2, angle: float, side: float) -> float:
	angle += asin(minf(joint.radius / maxf(way.length(), 0.01), 1.0))
	var most: float = KNEE_LIFT
	if not joint.is_thigh:
		most = SHIN_LIFT_AHEAD if side > 0.0 else SHIN_LIFT_BEHIND
	var start: float = most - LIFT_SOFTNESS
	if angle > start:
		angle = most - LIFT_SOFTNESS * exp((start - angle) / LIFT_SOFTNESS)
	return angle
