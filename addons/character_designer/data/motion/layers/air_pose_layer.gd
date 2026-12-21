@tool
class_name AirPoseLayer
extends MotionLayer
## Blends the body toward a rising pose on the way up and a falling pose on the way down.
##
## The rise and fall blend is held when the character lands, so the pose fades out with
## the air blend instead of vanishing the instant vertical speed drops to zero. It follows
## the speed softly, so hitting a ceiling or jumping again in the air does not jerk.


class State:
	extends RefCounted
	## From -1 (rising at full speed) to 1 (falling at full speed).
	var direction: SecondOrderFloat


## Pose while moving up.
@export var rise_pose: KeyPose:
	set(value):
		ChangeRelay.relink(self, [rise_pose], [value])
		rise_pose = value
		emit_changed()

## Pose while moving down.
@export var fall_pose: KeyPose:
	set(value):
		ChangeRelay.relink(self, [fall_pose], [value])
		fall_pose = value
		emit_changed()

## Vertical speed, in character pixels per second, at which the rise or fall pose is fully on.
@export_range(1.0, 2000.0, 1.0, "suffix:px/s") var full_pose_speed: float = 200.0:
	set(value):
		full_pose_speed = value
		emit_changed()

## How quickly the body changes between the rise and fall poses. Higher is snappier.
@export_range(0.5, 60.0, 0.1) var smoothing: float = 14.0:
	set(value):
		smoothing = value
		emit_changed()

## How the speed maps to the blend. Left is the top of a jump, right is full speed.
@export var blend_curve: Curve:
	set(value):
		blend_curve = value
		emit_changed()


func create_state() -> RefCounted:
	return State.new()


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var memory: State = state as State
	if not context.input.on_floor:
		var vertical: float = context.rig_velocity.y
		var blend: float = clampf(absf(vertical) / full_pose_speed, 0.0, 1.0)
		if blend_curve != null:
			blend = blend_curve.sample_baked(blend)
		var target: float = blend * signf(vertical)
		if memory.direction == null:
			memory.direction = SecondOrderFloat.new(smoothing / PI, 1.0, 0.0, target)
		memory.direction.configure(smoothing / PI, 1.0, 0.0)
		memory.direction.update(context.delta, target)
	var amount: float = context.air_amount * weight
	if amount <= 0.001 or memory.direction == null:
		return
	if rise_pose != null:
		rise_pose.apply_to(pose, clampf(-memory.direction.value, 0.0, 1.0) * amount)
	if fall_pose != null:
		fall_pose.apply_to(pose, clampf(memory.direction.value, 0.0, 1.0) * amount)
