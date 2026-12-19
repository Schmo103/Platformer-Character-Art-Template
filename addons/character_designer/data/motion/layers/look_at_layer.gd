@tool
class_name LookAtLayer
extends MotionLayer
## Tilts the head up or down toward a look target, or toward where the character is heading.
## Set [member MotionInput.look_target] and [member MotionInput.has_look_target] to aim it.


class State:
	extends RefCounted
	var spring: SecondOrderFloat


## Bone that looks.
@export var head_bone: StringName = &"head":
	set(value):
		head_bone = value
		emit_changed()

## Bone that helps turn, taking a share of the angle.
@export var spine_bone: StringName = &"spine":
	set(value):
		spine_bone = value
		emit_changed()

## Share of the turn done by the spine, from 0 to 1.
@export_range(0.0, 1.0, 0.01) var spine_share: float = 0.25:
	set(value):
		spine_share = value
		emit_changed()

## Furthest the character looks up.
@export_range(0.0, 90.0, 0.5, "radians_as_degrees") var max_up: float = deg_to_rad(30.0):
	set(value):
		max_up = value
		emit_changed()

## Furthest the character looks down.
@export_range(0.0, 90.0, 0.5, "radians_as_degrees") var max_down: float = deg_to_rad(15.0):
	set(value):
		max_down = value
		emit_changed()

## With no look target, how many seconds ahead along its path the character looks.
@export_range(0.0, 2.0, 0.01, "suffix:s") var look_ahead_time: float = 0.15:
	set(value):
		look_ahead_time = value
		emit_changed()

## How fast the head turns, in cycles per second.
@export_range(0.1, 12.0, 0.05) var frequency: float = 2.5:
	set(value):
		frequency = value
		emit_changed()

## Below 1 wobbles, 1 settles smoothly, above 1 is sluggish.
@export_range(0.0, 2.0, 0.01) var damping: float = 0.9:
	set(value):
		damping = value
		emit_changed()


func create_state() -> RefCounted:
	var memory: State = State.new()
	memory.spring = SecondOrderFloat.new(frequency, damping, 0.0)
	return memory


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var memory: State = state as State
	memory.spring.configure(frequency, damping, 0.0)
	var direction: Vector2 = Vector2(100.0, context.rig_velocity.y * look_ahead_time)
	if context.input.has_look_target:
		var head: Transform2D = (
			RigKinematics.global_transforms(context.bones_parent_first, pose)[head_bone]
		)
		var target: Vector2 = context.rig_to_world.affine_inverse() * context.input.look_target
		direction = target - head.origin
	var angle: float = clampf(atan2(direction.y, absf(direction.x)), -max_up, max_down)
	var look: float = memory.spring.update(context.delta, angle) * weight
	pose.add_rotation(spine_bone, look * spine_share)
	pose.add_rotation(head_bone, look * (1.0 - spine_share))
