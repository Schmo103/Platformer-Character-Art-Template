class_name VerletChain
extends RefCounted
## A rope of points that swings under gravity, keeps its segment lengths and is pinned
## at its first point. Used for capes, scarves and tails.

## Current point positions, first one pinned.
var points: PackedVector2Array = []
var _previous: PackedVector2Array = []
var _lengths: PackedFloat32Array = []


## Places the chain at [param positions] at rest and records the segment lengths.
func reset(positions: PackedVector2Array) -> void:
	points = positions.duplicate()
	_previous = positions.duplicate()
	_lengths.resize(maxi(positions.size() - 1, 0))
	for index: int in _lengths.size():
		_lengths[index] = positions[index].distance_to(positions[index + 1])


## Mirrors the chain left to right and moves its pinned end to [param root], for a
## character that turned around. The chain keeps its shape and moves on by [param step_x]
## a frame, along with the character.
func mirror(root: Vector2, step_x: float) -> void:
	var old_root: Vector2 = points[0]
	for index: int in points.size():
		points[index] = root + (points[index] - old_root) * Vector2(-1.0, 1.0)
		_previous[index] = points[index] - Vector2(step_x, 0.0)


## Puts the point at [param index] at [param position], moving on by [param step] a frame.
func hold(index: int, position: Vector2, step: Vector2) -> void:
	points[index] = position
	_previous[index] = position - step


## Advances the chain by [param delta] seconds.
## [param root] is where the first point is pinned. [param shape] holds the positions the
## chain would have with no physics; [param stiffness] (0 to 1) is the share of the way
## points are pulled toward them per 1/60 of a second.
## [param drag] (0 to 1) is the share of speed lost per 1/60 of a second.
func step(
	delta: float,
	root: Vector2,
	shape: PackedVector2Array,
	gravity: Vector2,
	drag: float,
	stiffness: float
) -> void:
	if points.is_empty():
		return
	points[0] = root
	_previous[0] = root
	var frames: float = delta * 60.0
	var pull: float = 1.0 - pow(1.0 - clampf(stiffness, 0.0, 1.0), frames)
	var keep: float = pow(1.0 - clampf(drag, 0.0, 1.0), frames)
	for index: int in range(1, points.size()):
		var velocity: Vector2 = (points[index] - _previous[index]) * keep
		_previous[index] = points[index]
		var moved: Vector2 = points[index] + velocity + gravity * delta * delta
		points[index] = moved.lerp(shape[index], pull) if index < shape.size() else moved
	for index: int in range(1, points.size()):
		var from_parent: Vector2 = points[index] - points[index - 1]
		var direction: Vector2 = (
			from_parent.normalized() if from_parent.length() > 0.0001 else Vector2.DOWN
		)
		points[index] = points[index - 1] + direction * _lengths[index - 1]
