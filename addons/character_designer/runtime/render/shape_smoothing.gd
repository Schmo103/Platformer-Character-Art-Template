class_name ShapeSmoothing
extends RefCounted
## Turns a few corner points into a smooth closed outline.


## Returns a closed Catmull-Rom curve through [param corners], with [param steps]
## extra points between each pair of corners. Fewer than 3 corners are returned as they are.
static func smooth_closed(corners: PackedVector2Array, steps: int) -> PackedVector2Array:
	var count: int = corners.size()
	if count < 3 or steps <= 0:
		return corners
	var result: PackedVector2Array = []
	result.resize(count * (steps + 1))
	for index: int in count:
		_curve_into(
			result,
			index * (steps + 1),
			steps,
			corners[index - 1],
			corners[index],
			corners[(index + 1) % count],
			corners[(index + 2) % count]
		)
	return result


## Returns a Catmull-Rom curve from the first to the last of [param corners], with
## [param steps] extra points between each pair.
static func smooth_open(corners: PackedVector2Array, steps: int) -> PackedVector2Array:
	var last: int = corners.size() - 1
	if last < 2 or steps <= 0:
		return corners
	var result: PackedVector2Array = []
	result.resize(last * (steps + 1) + 1)
	for index: int in last:
		_curve_into(
			result,
			index * (steps + 1),
			steps,
			corners[maxi(index - 1, 0)],
			corners[index],
			corners[index + 1],
			corners[mini(index + 2, last)]
		)
	result[-1] = corners[last]
	return result


## Writes [param from] and the [param steps] points between it and [param to] on a Catmull-Rom
## curve into [param line], starting at [param first]. [param before] and [param after] are
## the corners on either side.
static func _curve_into(
	line: PackedVector2Array,
	first: int,
	steps: int,
	before: Vector2,
	from: Vector2,
	to: Vector2,
	after: Vector2
) -> void:
	var slope: Vector2 = (to - before) * 0.5
	var bend: Vector2 = before - 2.5 * from + 2.0 * to - 0.5 * after
	var twist: Vector2 = (3.0 * from - before - 3.0 * to + after) * 0.5
	line[first] = from
	for step: int in range(1, steps + 1):
		var t: float = float(step) / float(steps + 1)
		line[first + step] = from + (slope + (bend + twist * t) * t) * t
