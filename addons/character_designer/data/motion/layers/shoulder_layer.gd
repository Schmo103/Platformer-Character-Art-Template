@tool
class_name ShoulderLayer
extends MotionLayer
## Moves the shoulders along with the arms: forward and back as an arm swings, and up as it
## lifts, the way a shoulder blade slides. Without it arms turn on a fixed pin, like a doll's.
##
## Put it after every layer that turns the arms.

## Upper arm bones whose shoulders move.
@export var upper_arms: Array[StringName] = [&"upper_arm_front", &"upper_arm_back"]:
	set(value):
		upper_arms = value
		emit_changed()

## How far a shoulder slides toward the way its arm points, in character pixels.
@export_range(0.0, 10.0, 0.1, "suffix:px") var slide: float = 1.8:
	set(value):
		slide = value
		emit_changed()

## How far a shoulder rises when its arm is held straight out, in character pixels.
@export_range(0.0, 10.0, 0.1, "suffix:px") var lift: float = 1.6:
	set(value):
		lift = value
		emit_changed()


func apply(pose: Pose, _context: MotionContext, _state: RefCounted) -> void:
	for arm: StringName in upper_arms:
		var angle: float = pose.get_rotation(arm)
		var along: float = -sin(angle) * slide
		var up: float = (1.0 - cos(angle)) * lift
		pose.add_offset(arm, Vector2(along, -up) * weight)
