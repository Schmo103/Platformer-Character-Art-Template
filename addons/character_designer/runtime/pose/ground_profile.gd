class_name GroundProfile
extends RefCounted
## The shape of the ground around a character: how high it is at every spot near the feet.
##
## Heights are in rig space, where y points down and the feet stand on y 0. Where there is
## no ground, such as past a ledge, the height is [constant NONE].

## Height where there is nothing to stand on.
const NONE: float = INF
## Spots looked at, spread evenly over the width.
const SPOTS: int = 13
## How far to each side of the character the ground is looked at, in leg lengths.
const REACH: float = 2.2
## How far above and below the feet ground is looked for, in leg lengths.
const ABOVE: float = 0.9
const BELOW: float = 1.6
## Two spots next to each other with ground this much steeper than wide between them are the
## top and bottom of a step.
const STEP_STEEPNESS: float = 1.5
## Extra looks taken to find where a ledge ends.
const EDGE_LOOKS: int = 4
## Half the width, as a share of [constant REACH], over which the slope underfoot is measured.
const UNDERFOOT: float = 0.17

var _heights: PackedFloat32Array = []
## Between each spot and the next, where the ground of the first gives way to that of the
## second, from 0 to 1. Only used at ledges and steps.
var _edges: PackedFloat32Array = []
## 1 for each spot with a ledge or step between it and the next.
var _breaks: PackedByteArray = []
## Whether any ground was found.
var _is_found: bool = false
## Whether the ground is equally high everywhere, as on most floors.
var _is_level: bool = false
var _reach: float = 1.0
var _rig_to_world: Transform2D = Transform2D.IDENTITY
var _world_to_rig: Transform2D = Transform2D.IDENTITY


## Looks at the ground around the character. [param mask] are the physics layers of ground.
func look(context: MotionContext, mask: int) -> void:
	_reach = REACH * context.leg_length
	_rig_to_world = context.rig_to_world
	_world_to_rig = context.rig_to_world.affine_inverse()
	_heights.resize(SPOTS)
	_heights.fill(NONE)
	_edges.resize(SPOTS)
	_edges.fill(0.5)
	if context.ground_probe.is_valid():
		for spot: int in SPOTS:
			_heights[spot] = _look_at(_spot_x(spot), context, mask)
		for spot: int in SPOTS - 1:
			if _breaks_off(spot):
				_edges[spot] = _find_edge(spot, context, mask)
	if context.input.on_floor and _heights.count(NONE) == SPOTS:
		_heights.fill(0.0)
	_remember_shape()


## Works out what [method height_at] needs. It is asked for hundreds of heights a frame.
func _remember_shape() -> void:
	_is_found = _heights.count(NONE) < SPOTS
	_is_level = _heights.count(_heights[0]) == SPOTS
	_breaks.resize(SPOTS)
	_breaks.fill(0)
	if not _is_level:
		for spot: int in SPOTS - 1:
			_breaks[spot] = int(_breaks_off(spot))


func _spot_x(spot: float) -> float:
	return lerpf(-_reach, _reach, spot / (SPOTS - 1))


func _look_at(x: float, context: MotionContext, mask: int) -> float:
	var hit: Dictionary = context.ground_probe.call(
		_rig_to_world * Vector2(x, -ABOVE * context.leg_length),
		_rig_to_world * Vector2(x, BELOW * context.leg_length),
		mask
	)
	return NONE if hit.is_empty() else (_world_to_rig * (hit["position"] as Vector2)).y


## Returns whether the ground breaks off between [param spot] and the next.
func _breaks_off(spot: int) -> bool:
	var from: float = _heights[spot]
	var to: float = _heights[spot + 1]
	if from == NONE or to == NONE:
		return from != to
	return absf(to - from) > STEP_STEEPNESS * 2.0 * _reach / (SPOTS - 1)


func _find_edge(spot: int, context: MotionContext, mask: int) -> float:
	var least: float = 0.0
	var most: float = 1.0
	for look: int in EDGE_LOOKS:
		var middle: float = (least + most) / 2.0
		var height: float = _look_at(_spot_x(spot + middle), context, mask)
		if _is_like(height, _heights[spot], _heights[spot + 1]):
			least = middle
		else:
			most = middle
	return (least + most) / 2.0


## Returns whether [param height] is nearer to [param one] than to [param other].
func _is_like(height: float, one: float, other: float) -> bool:
	if height == NONE or one == NONE or other == NONE:
		return (height == NONE) == (one == NONE)
	return absf(height - one) <= absf(height - other)


## Returns whether there is any ground near.
func has_ground() -> bool:
	return _is_found


## Returns the height of the ground at [param x], in rig space.
func height_at(x: float) -> float:
	if _heights.is_empty():
		return NONE
	if _is_level:
		return _heights[0]
	var place: float = clampf((x + _reach) / (2.0 * _reach), 0.0, 1.0) * (SPOTS - 1)
	var left: int = mini(int(place), SPOTS - 2)
	var part: float = place - left
	if _breaks[left] == 1:
		return _heights[left] if part < _edges[left] else _heights[left + 1]
	if _heights[left] == NONE:
		return NONE
	return lerpf(_heights[left], _heights[left + 1], part)


## Returns how deep the deepest of [param points] is in the ground, in rig space. Below 0 is
## above the ground, and minus infinity is without any ground.
func depth_of(points: PackedVector2Array) -> float:
	var deepest: float = -INF
	if _is_level:
		for point: Vector2 in points:
			if point.y > deepest:
				deepest = point.y
		return deepest - _heights[0]
	for point: Vector2 in points:
		deepest = maxf(deepest, point.y - height_at(point.x))
	return deepest


## Returns the height of the ground at a spot in the world, as a world height.
func world_height_at(spot: Vector2) -> float:
	var x: float = (_world_to_rig * spot).x
	var height: float = height_at(x)
	return NONE if height == NONE else (_rig_to_world * Vector2(x, height)).y


## Returns the same for each of [param spots].
func world_heights_at(spots: PackedVector2Array) -> PackedFloat32Array:
	var heights: PackedFloat32Array = []
	heights.resize(spots.size())
	if _is_level and is_zero_approx(_rig_to_world.x.y) and not spots.is_empty():
		heights.fill(world_height_at(spots[0]))
		return heights
	for index: int in spots.size():
		heights[index] = world_height_at(spots[index])
	return heights


## Returns the angle of the ground between two spots, positive downhill toward the front.
func slope_between(back: float, front: float) -> float:
	var from: float = height_at(back)
	var to: float = height_at(front)
	if from == NONE or to == NONE or front - back < 1.0:
		return 0.0
	return atan2(to - from, front - back)


## Returns the angle of the ground the character stands on, positive downhill toward the
## front. A step or a ledge underfoot is not a slope.
func slope_underfoot() -> float:
	if _heights.is_empty():
		return 0.0
	var middle: int = SPOTS / 2
	if _breaks[middle - 1] == 1 or _breaks[middle] == 1:
		return 0.0
	return slope_between(-UNDERFOOT * _reach, UNDERFOOT * _reach)
