class_name Pose
extends RefCounted
## Changes to the rest pose, built fresh every frame by the motion layers.
##
## Rotations and offsets are added on top of each bone's rest values. Foot targets
## tell [LegIKLayer] where feet should go.


## A point a foot should reach: a spot on the ground plus how high it is lifted.
class FootTarget:
	extends RefCounted
	## Ground point in rig space.
	var ground_point: Vector2
	## Height above the ground, in character pixels.
	var lift: float
	## Turn of the foot away from the ground. Positive points the toes down.
	var pitch: float

	func _init(point: Vector2, height: float, toe_down: float) -> void:
		ground_point = point
		lift = height
		pitch = toe_down


var rotations: Dictionary[StringName, float] = {}
var offsets: Dictionary[StringName, Vector2] = {}
var scales: Dictionary[StringName, Vector2] = {}
var foot_targets: Dictionary[StringName, FootTarget] = {}
## Scale of the whole body around the feet, for squash and stretch. Layers multiply into it.
var body_scale: Vector2 = Vector2.ONE


## Clears every change so the pose equals the rest pose.
func reset() -> void:
	rotations.clear()
	offsets.clear()
	scales.clear()
	foot_targets.clear()
	body_scale = Vector2.ONE


func add_rotation(bone: StringName, amount: float) -> void:
	rotations[bone] = rotations.get(bone, 0.0) + amount


func add_offset(bone: StringName, amount: Vector2) -> void:
	offsets[bone] = offsets.get(bone, Vector2.ZERO) + amount


## Multiplies the bone's scale. Child bones and parts are scaled with it.
func multiply_scale(bone: StringName, amount: Vector2) -> void:
	scales[bone] = scales.get(bone, Vector2.ONE) * amount


func get_scale(bone: StringName) -> Vector2:
	return scales.get(bone, Vector2.ONE)


func get_rotation(bone: StringName) -> float:
	return rotations.get(bone, 0.0)


func get_offset(bone: StringName) -> Vector2:
	return offsets.get(bone, Vector2.ZERO)


func set_foot_target(
	foot: StringName, ground_point: Vector2, lift: float, pitch: float = 0.0
) -> void:
	foot_targets[foot] = FootTarget.new(ground_point, lift, pitch)
