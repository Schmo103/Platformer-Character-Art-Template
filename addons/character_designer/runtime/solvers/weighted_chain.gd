class_name WeightedChain
extends RefCounted
## A chain with a heavy end, such as the ball of a flail.
##
## Unlike [VerletChain], the end pulls on the links as much as they pull on it. It keeps its
## speed, so it swings out, overtakes the hand and wraps around it like a real weight.

## Steps per 1/60 of a second. The chain is swung so fast that one step a frame would stretch it.
const SUBSTEPS: int = 10
## Rounds of pulling the links back to their length in each step.
const ROUNDS: int = 4
## Share of its sideways speed a point loses in a step while it touches the ground.
const FRICTION: float = 0.12

## The joints of the chain, the held end first and the middle of the weight last.
var points: PackedVector2Array = []
## How many times heavier the end is than a link.
var end_weight: float = 12.0

var _previous: PackedVector2Array = []
var _lengths: PackedFloat32Array = []


## Hangs a chain with links of [param lengths] straight down from [param root].
func reset(root: Vector2, lengths: PackedFloat32Array) -> void:
	_lengths = lengths.duplicate()
	points = [root]
	for length: float in _lengths:
		points.append(points[-1] + Vector2(0.0, length))
	_previous = points.duplicate()


## Mirrors the chain for a character that turned around, with its held end at [param root].
## It moves on by [param step_x] a frame, along with the character.
func mirror(root: Vector2, step_x: float) -> void:
	var old_root: Vector2 = points[0]
	for index: int in points.size():
		points[index] = root + (points[index] - old_root) * Vector2(-1.0, 1.0)
		_previous[index] = points[index] - Vector2(step_x / SUBSTEPS, 0.0)


## Moves on by [param delta] seconds, while the held end goes to [param root].
## [param drag] is the share of speed lost in 1/60 of a second. [param floor_at] is called with
## a point and returns the height of the ground there; the end stays [param radius] above it.
func step(
	delta: float, root: Vector2, gravity: Vector2, drag: float, radius: float, floor_at: Callable
) -> void:
	if points.size() < 2 or delta <= 0.0:
		return
	var from: Vector2 = points[0]
	var time: float = delta / SUBSTEPS
	var keep: float = pow(1.0 - clampf(drag, 0.0, 1.0), time * 60.0)
	var last: int = points.size() - 1
	for substep: int in SUBSTEPS:
		for index: int in range(1, points.size()):
			var speed: Vector2 = (points[index] - _previous[index]) * keep
			_previous[index] = points[index]
			points[index] += speed + gravity * time * time
		points[0] = from.lerp(root, float(substep + 1) / SUBSTEPS)
		_previous[0] = points[0]
		for round_index: int in ROUNDS:
			_pull_links()
		for index: int in range(1, points.size()):
			_keep_above(index, floor_at.call(points[index]) - (radius if index == last else 0.0))


## Lets the point at [param index] slide over the ground at the height [param lowest].
func _keep_above(index: int, lowest: float) -> void:
	if points[index].y <= lowest:
		return
	points[index].y = lowest
	_previous[index].x = lerpf(_previous[index].x, points[index].x, FRICTION)
	_previous[index].y = lowest


func _pull_links() -> void:
	var last: int = points.size() - 1
	for index: int in _lengths.size():
		var link: Vector2 = points[index + 1] - points[index]
		var length: float = link.length()
		if length < 0.0001:
			continue
		# How easily each end of the link gives way. The hand does not.
		var near: float = 0.0 if index == 0 else 1.0
		var far: float = 1.0 / end_weight if index + 1 == last else 1.0
		var pull: Vector2 = link * ((length - _lengths[index]) / length / (near + far))
		points[index] += pull * near
		points[index + 1] -= pull * far
