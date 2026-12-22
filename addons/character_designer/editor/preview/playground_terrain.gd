@tool
extends Node2D
## Ground for the designer preview: a line of points the character stands and walks on.
## Also draws the backdrop.

const FLAT_GROUND: PackedVector2Array = [Vector2(-2000, 0), Vector2(2000, 0)]
const PLAYGROUND: PackedVector2Array = [
	Vector2(-700, 0),
	Vector2(-260, 0),
	Vector2(-140, -45),
	Vector2(40, -45),
	Vector2(110, 0),
	Vector2(360, 0),
	Vector2(520, -70),
	Vector2(760, -70),
	Vector2(760, 0),
	Vector2(1100, 0),
]
const BACKDROP_COLOR: Color = Color(0.2, 0.21, 0.24)
const GROUND_COLOR: Color = Color(0.15, 0.2, 0.3)
const TICK_COLOR: Color = Color(0.45, 0.55, 0.7, 0.45)
## Distance between the marks on flat ground, and how long they are.
const TICK_GAP: float = 25.0
const TICK_LENGTH: float = 4.0
const LINE_COLOR: Color = Color(0.45, 0.55, 0.7)

## The ground line, left to right.
var points: PackedVector2Array = FLAT_GROUND:
	set(value):
		points = value
		queue_redraw()

## How far the marks on flat ground have rolled by, so that walking in place looks like
## walking.
var rolled: float = 0.0:
	set(value):
		var changed: bool = not is_equal_approx(rolled, value)
		rolled = value
		if changed and points == FLAT_GROUND:
			queue_redraw()


## Returns the leftmost and rightmost x the ground covers.
func get_x_range() -> Vector2:
	return Vector2(points[0].x, points[points.size() - 1].x)


## Returns the ground height at [param x] (the highest point if there is a vertical step).
func height_at(x: float) -> float:
	var best: float = INF
	for index: int in points.size() - 1:
		var a: Vector2 = points[index]
		var b: Vector2 = points[index + 1]
		if x < minf(a.x, b.x) or x > maxf(a.x, b.x):
			continue
		var y: float = (
			a.y if is_equal_approx(a.x, b.x) else lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
		)
		best = minf(best, y)
	return best if best != INF else points[0].y


## Returns the ground normal at [param x].
func normal_at(x: float) -> Vector2:
	for index: int in points.size() - 1:
		var a: Vector2 = points[index]
		var b: Vector2 = points[index + 1]
		if x >= a.x and x <= b.x and not is_equal_approx(a.x, b.x):
			return (b - a).orthogonal().normalized()
	return Vector2.UP


## Ground check in the same form as a physics raycast,
## for [member ProceduralCharacter2D.ground_probe_override].
func probe(from: Vector2, to: Vector2, _mask: int) -> Dictionary:
	var local_from: Vector2 = to_local(from)
	var local_to: Vector2 = to_local(to)
	var best: Dictionary = {}
	var best_distance: float = INF
	for index: int in points.size() - 1:
		var a: Vector2 = points[index]
		var b: Vector2 = points[index + 1]
		var hit: Variant = Geometry2D.segment_intersects_segment(local_from, local_to, a, b)
		if hit == null:
			continue
		var distance: float = local_from.distance_to(hit)
		if distance < best_distance:
			best_distance = distance
			var normal: Vector2 = (b - a).orthogonal().normalized()
			best = {"position": to_global(hit), "normal": normal}
	return best


func _draw() -> void:
	draw_rect(Rect2(-5000, -5000, 10000, 10000), BACKDROP_COLOR)
	var solid: PackedVector2Array = points.duplicate()
	solid.append(Vector2(points[points.size() - 1].x, 600))
	solid.append(Vector2(points[0].x, 600))
	draw_colored_polygon(solid, GROUND_COLOR)
	draw_polyline(points, LINE_COLOR, 1.0, true)
	if points == FLAT_GROUND:
		_draw_ticks()


func _draw_ticks() -> void:
	var ends: Vector2 = get_x_range()
	var ticks: PackedVector2Array = []
	var x: float = ends.x + fposmod(-rolled, TICK_GAP)
	while x < ends.y:
		ticks.append(Vector2(x, 1.0))
		ticks.append(Vector2(x - TICK_LENGTH * 0.6, 1.0 + TICK_LENGTH))
		x += TICK_GAP
	draw_multiline(ticks, TICK_COLOR, 0.7)
