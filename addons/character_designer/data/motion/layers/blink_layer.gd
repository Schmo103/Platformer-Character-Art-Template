@tool
class_name BlinkLayer
extends MotionLayer
## Blinks at random intervals by squashing eye bones flat for a moment.


class State:
	extends RefCounted
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var wait: float = 1.0
	var blink_time: float = -1.0


## Bones that close. Attach each eye's shape to its own bone.
@export var eye_bones: Array[StringName] = [&"eye"]:
	set(value):
		eye_bones = value
		emit_changed()

## Shortest time between blinks.
@export_range(0.1, 20.0, 0.1, "suffix:s") var min_interval: float = 1.5:
	set(value):
		min_interval = value
		emit_changed()

## Longest time between blinks.
@export_range(0.1, 30.0, 0.1, "suffix:s") var max_interval: float = 5.0:
	set(value):
		max_interval = value
		emit_changed()

## How long one blink takes.
@export_range(0.02, 1.0, 0.01, "suffix:s") var blink_duration: float = 0.14:
	set(value):
		blink_duration = value
		emit_changed()

## Chance, from 0 to 1, that a blink is quickly followed by a second one.
@export_range(0.0, 1.0, 0.01) var double_blink_chance: float = 0.2:
	set(value):
		double_blink_chance = value
		emit_changed()

## Height of a closed eye compared to an open one.
@export_range(0.0, 1.0, 0.01) var closed_height: float = 0.1:
	set(value):
		closed_height = value
		emit_changed()


func create_state() -> RefCounted:
	var memory: State = State.new()
	memory.rng.randomize()
	memory.wait = memory.rng.randf_range(min_interval, max_interval)
	return memory


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var memory: State = state as State
	if memory.blink_time < 0.0:
		memory.wait -= context.delta
		if memory.wait <= 0.0:
			memory.blink_time = 0.0
		return
	memory.blink_time += context.delta
	var progress: float = memory.blink_time / blink_duration
	if progress >= 1.0:
		memory.blink_time = -1.0
		var double: bool = memory.rng.randf() < double_blink_chance
		memory.wait = (
			blink_duration if double else memory.rng.randf_range(min_interval, max_interval)
		)
		return
	var closed: float = sin(progress * PI) * weight
	for eye: StringName in eye_bones:
		pose.multiply_scale(eye, Vector2(1.0, lerpf(1.0, closed_height, closed)))
