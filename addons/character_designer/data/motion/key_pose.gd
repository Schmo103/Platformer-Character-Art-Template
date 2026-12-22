@tool
class_name KeyPose
extends Resource
## A hand-made pose that layers blend toward, such as "rising" or "falling".
## Only the bones and feet listed are changed.

## Extra rotation per bone, in degrees. Positive turns clockwise on screen when facing right.
@export var bone_rotations: Dictionary[StringName, float] = {}:
	set(value):
		bone_rotations = value
		emit_changed()

## Where each foot moves from its normal target, in character pixels. Negative y lifts it.
@export var foot_offsets: Dictionary[StringName, Vector2] = {}:
	set(value):
		foot_offsets = value
		emit_changed()

## How far each foot's toes point down, in degrees. Negative lifts the toes.
@export var foot_pitches: Dictionary[StringName, float] = {}:
	set(value):
		foot_pitches = value
		emit_changed()


## Adds this pose to [param pose], scaled by [param amount] (0 to 1). [param foot_spread]
## places the feet further apart without lifting them higher.
func apply_to(pose: Pose, amount: float, foot_spread: float = 1.0) -> void:
	if amount <= 0.0:
		return
	for bone: StringName in bone_rotations:
		pose.add_rotation(bone, deg_to_rad(bone_rotations[bone]) * amount)
	for foot: StringName in foot_offsets:
		if pose.foot_targets.has(foot):
			var offset: Vector2 = foot_offsets[foot] * amount
			pose.foot_targets[foot].ground_point.x += offset.x * foot_spread
			pose.foot_targets[foot].lift -= offset.y
	for foot: StringName in foot_pitches:
		if pose.foot_targets.has(foot):
			pose.foot_targets[foot].pitch += deg_to_rad(foot_pitches[foot]) * amount
