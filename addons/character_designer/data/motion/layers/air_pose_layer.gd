@tool
class_name AirPoseLayer
extends MotionLayer
## Blends the body from a rising pose, through a pose at the top of the jump, to a falling pose.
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

## Pose at the top of the jump, between rising and falling.
@export var top_pose: KeyPose:
	set(value):
		ChangeRelay.relink(self, [top_pose], [value])
		top_pose = value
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

## How much further apart the feet are in a running leap than in a jump on the spot.
## 1 is the same.
@export_range(1.0, 3.0, 0.01) var leap_spread: float = 2.2:
	set(value):
		leap_spread = value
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
	var spread: float = lerpf(1.0, leap_spread, context.run_amount)
	var direction: float = clampf(memory.direction.value, -1.0, 1.0)
	if rise_pose != null:
		rise_pose.apply_to(pose, maxf(-direction, 0.0) * amount, spread)
	if top_pose != null:
		top_pose.apply_to(pose, (1.0 - absf(direction)) * amount, spread)
	if fall_pose != null:
		fall_pose.apply_to(pose, maxf(direction, 0.0) * amount, spread)
