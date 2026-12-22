class_name SwingTrail
extends Node2D
## The streak a weapon leaves in the air while it strikes. The eye sees a fast blade as a
## blurred arc; without one, a blow of a few frames looks like a blade that teleports.

## Seconds until the streak is gone.
const LIFETIME: float = 0.13
## Points drawn for each frame of movement, so a fast swing is still a smooth arc.
const STEPS: int = 6
## How far up the weapon the streak starts, where 1 is the tip.
const INNER: float = 0.5
## Frames until the streak has its full width.
const TAPER: float = 3.0
const COLOR: Color = Color(0.93, 0.95, 0.97, 0.62)


## Where the weapon was at one moment, in world space.
class Mark:
	extends RefCounted
	var grip: Vector2
	var angle: float
	var length: float
	var age: float
	## Grows from 0 to 1 over the start of the streak, so that it begins in a point.
	var width: float

	func point(share: float) -> Vector2:
		return grip + Vector2.from_angle(angle) * length * share


## The weapon's bone.
var bone: StringName

var _marks: Array[Mark] = []


func _init() -> void:
	top_level = true
	z_index = 1
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## Tells the streak where the weapon is now. It grows while [param striking] is on.
func follow(grip: Vector2, tip: Vector2, striking: bool, delta: float) -> void:
	global_transform = Transform2D.IDENTITY
	for mark: Mark in _marks:
		mark.age += delta
	while not _marks.is_empty() and _marks[0].age > LIFETIME:
		_marks.pop_front()
	if striking:
		_add_marks(grip, tip, delta)
	if visible or not _marks.is_empty():
		queue_redraw()
	visible = not _marks.is_empty()


func _add_marks(grip: Vector2, tip: Vector2, delta: float) -> void:
	var angle: float = (tip - grip).angle()
	var length: float = grip.distance_to(tip)
	var previous: Mark = _marks[-1] if not _marks.is_empty() else null
	if previous == null or previous.age > delta * 1.5:
		_marks.append(_mark(grip, angle, length, 0.0, 0.0))
		return
	for step: int in range(1, STEPS + 1):
		var share: float = float(step) / float(STEPS)
		_marks.append(
			_mark(
				previous.grip.lerp(grip, share),
				lerp_angle(previous.angle, angle, share),
				lerpf(previous.length, length, share),
				delta * (1.0 - share),
				minf(previous.width + share / TAPER, 1.0)
			)
		)


func _mark(grip: Vector2, angle: float, length: float, age: float, width: float) -> Mark:
	var mark: Mark = Mark.new()
	mark.grip = grip
	mark.angle = angle
	mark.length = length
	mark.age = age
	mark.width = width
	return mark


func _draw() -> void:
	for index: int in range(1, _marks.size()):
		var from: Mark = _marks[index - 1]
		var to: Mark = _marks[index]
		var from_life: float = 1.0 - from.age / LIFETIME
		var to_life: float = 1.0 - to.age / LIFETIME
		var corners: PackedVector2Array = [
			from.point(_inner_edge(from_life * from.width)),
			from.point(1.0),
			to.point(1.0),
			to.point(_inner_edge(to_life * to.width))
		]
		if Geometry2D.triangulate_polygon(corners).is_empty():
			continue
		var from_color: Color = Color(COLOR, COLOR.a * maxf(from_life, 0.0))
		var to_color: Color = Color(COLOR, COLOR.a * maxf(to_life, 0.0))
		draw_polygon(corners, [Color(from_color, 0.0), from_color, to_color, Color(to_color, 0.0)])


## The streak narrows toward the tip's path as it fades.
func _inner_edge(life: float) -> float:
	return lerpf(0.94, INNER, clampf(life, 0.0, 1.0))
