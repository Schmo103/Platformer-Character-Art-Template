@tool
class_name SwayLayer
extends MotionLayer
## Sends a slow wave down a chain of bones, so that a tail or a tentacle looks alive even when
## its owner stands still. Put it before a [ChainPhysicsLayer] for the same bones: that one
## then swings around the waving shape.


class State:
	extends RefCounted
	var phase: float = 0.0


## Bones of the chain, from the attached end outward.
@export var chain: Array[StringName] = []:
	set(value):
		chain = value
		emit_changed()

## How far the last bone turns to each side. Bones closer to the body turn less.
@export_range(0.0, 90.0, 0.5, "radians_as_degrees") var swing: float = deg_to_rad(12.0):
	set(value):
		swing = value
		emit_changed()

## Waves per second while standing.
@export_range(0.0, 5.0, 0.01) var pace: float = 0.35:
	set(value):
		pace = value
		emit_changed()

## How many times faster it goes at full run.
@export_range(1.0, 10.0, 0.1) var running_pace: float = 3.0:
	set(value):
		running_pace = value
		emit_changed()

## How far each bone is behind the one before it, as a share of a wave.
@export_range(0.0, 0.5, 0.01) var delay: float = 0.14:
	set(value):
		delay = value
		emit_changed()


func create_state() -> RefCounted:
	return State.new()


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var memory: State = state as State
	var speed: float = pace * lerpf(1.0, running_pace, context.run_amount)
	memory.phase = fposmod(memory.phase + speed * context.delta, 1.0)
	for index: int in chain.size():
		var share: float = float(index + 1) / chain.size()
		var wave: float = sin((memory.phase - delay * index) * TAU)
		pose.add_rotation(chain[index], wave * swing * share * weight)
