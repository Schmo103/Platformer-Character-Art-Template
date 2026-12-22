@tool
class_name BodyLeanLayer
extends MotionLayer
## Leans the body into its speed and acceleration with a springy follow-through.
## The head turns back partly so the character keeps looking ahead.

## Speed, in character pixels per second, above which the lean no longer grows with it.
const FULL_LEAN_SPEED: float = 60.0


class State:
	extends RefCounted
	## Follows the lean in world space, so it carries on through a turn.
	var spring: SecondOrderFloat
	var previous_speed: float = 0.0


## Bone that leans.
@export var spine_bone: StringName = &"spine":
	set(value):
		spine_bone = value
		emit_changed()

## Bone that counters the lean.
@export var head_bone: StringName = &"head":
	set(value):
		head_bone = value
		emit_changed()

## Lean at full run speed.
@export_range(0.0, 45.0, 0.5, "radians_as_degrees") var speed_lean: float = deg_to_rad(13.0):
	set(value):
		speed_lean = value
		emit_changed()

## Extra lean per 100 character pixels per second squared of acceleration.
@export_range(0.0, 20.0, 0.1, "radians_as_degrees") var acceleration_lean: float = deg_to_rad(1.5):
	set(value):
		acceleration_lean = value
		emit_changed()

## Largest lean allowed either way.
@export_range(0.0, 60.0, 0.5, "radians_as_degrees") var max_lean: float = deg_to_rad(24.0):
	set(value):
		max_lean = value
		emit_changed()

## Share of the lean the head turns back, from 0 to 1.
@export_range(0.0, 1.0, 0.01) var head_counter: float = 0.75:
	set(value):
		head_counter = value
		emit_changed()

@export_group("Spring")
## How fast the lean follows, in cycles per second.
@export_range(0.1, 10.0, 0.05) var frequency: float = 2.5:
	set(value):
		frequency = value
		emit_changed()
## Below 1 wobbles, 1 settles smoothly, above 1 is sluggish.
@export_range(0.0, 2.0, 0.01) var damping: float = 0.7:
	set(value):
		damping = value
		emit_changed()
## Above 1 overshoots when starting, below 0 anticipates.
@export_range(-2.0, 3.0, 0.05) var response: float = 0.0:
	set(value):
		response = value
		emit_changed()


func create_state() -> RefCounted:
	var memory: State = State.new()
	memory.spring = SecondOrderFloat.new(frequency, damping, response)
	return memory


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var memory: State = state as State
	memory.spring.configure(frequency, damping, response)
	# Use the real speed in the air too: switching to zero while airborne made the lean
	# jerk on take-off and landing.
	var speed: float = context.rig_velocity.x * context.facing
	var direction: float = clampf(speed / FULL_LEAN_SPEED, -1.0, 1.0)
	var acceleration: float = 0.0
	if context.delta > 0.0:
		acceleration = (speed - memory.previous_speed) / context.delta
	memory.previous_speed = speed
	var target: float = (
		context.run_amount * speed_lean * direction
		+ context.move_amount * speed_lean * 0.3 * direction
		+ acceleration / 100.0 * acceleration_lean * (1.0 - context.air_amount)
	)
	target = clampf(target, -max_lean, max_lean)
	var lean: float = memory.spring.update(context.delta, target) * context.facing * weight
	pose.add_rotation(spine_bone, lean)
	pose.add_rotation(head_bone, -lean * head_counter)
