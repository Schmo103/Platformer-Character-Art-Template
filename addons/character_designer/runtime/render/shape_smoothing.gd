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
	for index: int in count:
		var p0: Vector2 = corners[(index - 1 + count) % count]
		var p1: Vector2 = corners[index]
		var p2: Vector2 = corners[(index + 1) % count]
		var p3: Vector2 = corners[(index + 2) % count]
		for step: int in steps + 1:
			var t: float = float(step) / float(steps + 1)
			result.append(_catmull_rom(p0, p1, p2, p3, t))
	return result


## Returns a Catmull-Rom curve from the first to the last of [param corners], with
## [param steps] extra points between each pair.
static func smooth_open(corners: PackedVector2Array, steps: int) -> PackedVector2Array:
	var last: int = corners.size() - 1
	if last < 2 or steps <= 0:
		return corners
	var result: PackedVector2Array = []
	for index: int in last:
		var p0: Vector2 = corners[maxi(index - 1, 0)]
		var p3: Vector2 = corners[mini(index + 2, last)]
		for step: int in steps + 1:
			var t: float = float(step) / float(steps + 1)
			result.append(_catmull_rom(p0, corners[index], corners[index + 1], p3, t))
	result.append(corners[last])
	return result


static func _catmull_rom(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2: float = t * t
	var t3: float = t2 * t
	return (
		0.5
		* (
			2.0 * p1
			+ (p2 - p0) * t
			+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
			+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3
		)
	)
