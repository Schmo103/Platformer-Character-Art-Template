@tool
class_name HoverLayer
extends MotionLayer
## Keeps things afloat beside the character: they bob up and down, circle a little, and drift
## after it when it moves off. For runes, wisps, orbs and small companions.


class State:
	extends RefCounted
	var phase: float = 0.0
	var followers: Dictionary[StringName, SecondOrderVector2] = {}


## Bones that float. Hang them on the root bone, so that they don't roll along with the body.
@export var bones: Array[StringName] = []:
	set(value):
		bones = value
		emit_changed()

## How far they move sideways and up and down.
@export var drift: Vector2 = Vector2(1.0, 2.5):
	set(value):
		drift = value
		emit_changed()

## Rounds per second.
@export_range(0.0, 4.0, 0.01) var pace: float = 0.35:
	set(value):
		pace = value
		emit_changed()

## How far they tilt to each side.
@export_range(0.0, 90.0, 0.5, "radians_as_degrees") var tilt: float = deg_to_rad(6.0):
	set(value):
		tilt = value
		emit_changed()

## How quickly they catch up with the character, in cycles per second.
@export_range(0.1, 8.0, 0.05) var follow_speed: float = 1.5:
	set(value):
		follow_speed = value
		emit_changed()

## How far they may fall behind, in character pixels.
@export_range(0.0, 200.0, 0.5, "suffix:px") var longest_lag: float = 16.0:
	set(value):
		longest_lag = value
		emit_changed()


func create_state() -> RefCounted:
	return State.new()


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var memory: State = state as State
	memory.phase = fposmod(memory.phase + pace * context.delta, 1.0)
	var transforms: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		context.bones_parent_first, pose
	)
	for index: int in bones.size():
		var bone: BoneDefinition = context.rig.find_bone(bones[index])
		if bone == null:
			continue
		# The golden ratio spreads any number of bones evenly over the round.
		var angle: float = (memory.phase + index * 0.618) * TAU
		var home: Vector2 = context.rig_to_world * transforms[bone.name].origin
		var follower: SecondOrderVector2 = memory.followers.get(bone.name)
		if follower == null:
			follower = SecondOrderVector2.new(follow_speed, 0.75, 0.0, home)
			memory.followers[bone.name] = follower
		follower.configure(follow_speed * (1.0 - 0.12 * (index % 3)), 0.75, 0.0)
		var behind: Vector2 = follower.update(context.delta, home) - home
		var lag: Vector2 = _limited(context.rig_to_world.affine_inverse().basis_xform(behind))
		var parent: Transform2D = transforms.get(bone.parent_name, Transform2D.IDENTITY)
		var float_by: Vector2 = Vector2(cos(angle), sin(angle)) * drift
		pose.add_offset(bone.name, parent.affine_inverse().basis_xform(lag + float_by) * weight)
		pose.add_rotation(bone.name, sin(angle + 1.0) * tilt * weight)
		pose.afloat.append(bone.name)


## Shortens [param lag] to at most [member longest_lag], slowing down as it gets there.
func _limited(lag: Vector2) -> Vector2:
	if longest_lag < 0.001 or lag.is_zero_approx():
		return Vector2.ZERO
	return lag.normalized() * longest_lag * tanh(lag.length() / longest_lag)
