@tool
class_name AirPoseLayer
extends MotionLayer
## Blends the body toward a rising pose on the way up and a falling pose on the way down.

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

## How the speed maps to the blend. Left is the top of a jump, right is full speed.
@export var blend_curve: Curve:
	set(value):
		blend_curve = value
		emit_changed()


func apply(pose: Pose, context: MotionContext, _state: RefCounted) -> void:
	var amount: float = context.air_amount * weight
	if amount <= 0.001:
		return
	var vertical: float = context.rig_velocity.y
	var blend: float = clampf(absf(vertical) / full_pose_speed, 0.0, 1.0)
	if blend_curve != null:
		blend = blend_curve.sample_baked(blend)
	var rising: float = blend if vertical < 0.0 else 0.0
	var falling: float = blend if vertical >= 0.0 else 0.0
	if rise_pose != null:
		rise_pose.apply_to(pose, rising * amount)
	if fall_pose != null:
		fall_pose.apply_to(pose, falling * amount)
