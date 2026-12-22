@tool
class_name LookAtLayer
extends MotionLayer
## Tilts the head up or down toward a look target, or toward where the character is heading.
## The torso helps a little. Set [member MotionInput.look_target] and
## [member MotionInput.has_look_target] to aim it.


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

## Furthest the character looks up along its path.
@export_range(0.0, 90.0, 0.5, "radians_as_degrees") var max_up: float = deg_to_rad(30.0):
	set(value):
		max_up = value
		emit_changed()

## Furthest the character looks down along its path.
@export_range(0.0, 90.0, 0.5, "radians_as_degrees") var max_down: float = deg_to_rad(15.0):
	set(value):
		max_down = value
		emit_changed()

## Furthest the head and torso follow a look target up or down.
@export_range(0.0, 60.0, 0.5, "radians_as_degrees") var max_follow: float = deg_to_rad(14.0):
	set(value):
		max_follow = value
		emit_changed()

## Share of the way to the look target the character turns, before [member max_follow] slows
## it down.
@export_range(0.0, 1.0, 0.01) var follow_share: float = 0.5:
	set(value):
		follow_share = value
		emit_changed()

## With no look target, how many seconds ahead along its path the character looks.
@export_range(0.0, 2.0, 0.01, "suffix:s") var look_ahead_time: float = 0.03:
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
	var angle: float = 0.0
	if context.input.has_look_target:
		var head: Transform2D = RigKinematics.bone_transform(
			context.bones_parent_first, pose, head_bone
		)
		angle = _follow(context, head.origin)
	else:
		angle = atan2(context.rig_velocity.y * look_ahead_time, 100.0)
		angle = clampf(angle, -max_up, max_down)
	var look: float = memory.spring.update(context.delta, angle) * weight
	pose.add_rotation(spine_bone, look * spine_share)
	pose.add_rotation(head_bone, look * (1.0 - spine_share))


## Returns the turn toward the look target. It grows ever slower toward [member max_follow], so
## that the head never stops dead while the target moves on.
func _follow(context: MotionContext, eye: Vector2) -> float:
	if max_follow <= 0.0:
		return 0.0
	var wanted: float = context.angle_to_target(eye) * follow_share
	var turn: float = tanh(wanted / max_follow) * max_follow
	var clip: ActionClip = context.action.clip
	return turn if clip == null or clip.lets_look() else turn * (1.0 - context.action.weight)
