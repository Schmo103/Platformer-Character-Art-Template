@tool
class_name IdleBreathLayer
extends MotionLayer
## Slow breathing: the chest rises and falls and the head nods slightly. Fades out while moving.


class State:
	extends RefCounted
	var time: float = 0.0


## Bone that rises with each breath.
@export var chest_bone: StringName = &"spine":
	set(value):
		chest_bone = value
		emit_changed()

## Bone that nods with each breath.
@export var head_bone: StringName = &"head":
	set(value):
		head_bone = value
		emit_changed()

## Breaths per minute.
@export_range(4.0, 60.0, 0.5) var breaths_per_minute: float = 16.0:
	set(value):
		breaths_per_minute = value
		emit_changed()

## How far the chest rises, in character pixels.
@export_range(0.0, 4.0, 0.05, "suffix:px") var chest_rise: float = 0.8:
	set(value):
		chest_rise = value
		emit_changed()

## How far the head tips back on each breath.
@export_range(0.0, 10.0, 0.1, "radians_as_degrees") var head_nod: float = deg_to_rad(2.0):
	set(value):
		head_nod = value
		emit_changed()

## How much of the breathing is kept while walking or running, from 0 to 1.
@export_range(0.0, 1.0, 0.01) var keep_while_moving: float = 0.3:
	set(value):
		keep_while_moving = value
		emit_changed()


func create_state() -> RefCounted:
	return State.new()


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var memory: State = state as State
	memory.time += context.delta
	var strength: float = weight * lerpf(1.0, keep_while_moving, context.move_amount)
	var breath: float = 0.5 - 0.5 * cos(memory.time * TAU * breaths_per_minute / 60.0)
	pose.add_offset(chest_bone, Vector2(0.0, -chest_rise * breath * strength))
	pose.add_rotation(head_bone, -head_nod * breath * strength)
