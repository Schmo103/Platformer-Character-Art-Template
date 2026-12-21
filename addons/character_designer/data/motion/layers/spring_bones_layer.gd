@tool
class_name SpringBonesLayer
extends MotionLayer
## Makes bones lag behind and wobble as the body moves: hair tufts, ears, antennae, bellies.
## Each bone's tip chases where it should be with a spring, and trails behind as the
## character moves through the air.


class State:
	extends RefCounted
	var springs: Dictionary[StringName, SecondOrderVector2] = {}


## Bones to make springy. List parents before children.
@export var bones: Array[StringName] = []:
	set(value):
		bones = value
		emit_changed()

## How fast the tips catch up, in cycles per second.
@export_range(0.1, 12.0, 0.05) var frequency: float = 3.0:
	set(value):
		frequency = value
		emit_changed()

## Below 1 wobbles, 1 settles smoothly, above 1 is sluggish.
@export_range(0.0, 2.0, 0.01) var damping: float = 0.35:
	set(value):
		damping = value
		emit_changed()

## Above 1 overshoots, below 0 lags at first.
@export_range(-2.0, 3.0, 0.05) var response: float = 0.0:
	set(value):
		response = value
		emit_changed()

## Largest swing away from the animated pose.
@export_range(0.0, 180.0, 0.5, "radians_as_degrees") var max_swing: float = deg_to_rad(50.0):
	set(value):
		max_swing = value
		emit_changed()


func create_state() -> RefCounted:
	return State.new()


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var memory: State = state as State
	# How far a spring like this falls behind something moving at a steady speed.
	var trail: Vector2 = -context.rig_velocity * damping / (PI * maxf(frequency, 0.001))
	for bone_name: StringName in bones:
		var bone: BoneDefinition = context.rig.find_bone(bone_name)
		if bone == null:
			continue
		var transform: Transform2D = (
			RigKinematics.global_transforms(context.bones_parent_first, pose)[bone_name]
		)
		var tip: Vector2 = transform * bone.tip
		var spring: SecondOrderVector2 = memory.springs.get(bone_name)
		if spring == null:
			spring = SecondOrderVector2.new(frequency, damping, response, tip)
			memory.springs[bone_name] = spring
		spring.configure(frequency, damping, response)
		var lag: Vector2 = spring.update(context.delta, tip + trail) - tip
		lag = _within_swing(lag, bone.tip.length())
		RigKinematics.aim_bone(
			context.bones_parent_first,
			pose,
			bone_name,
			bone.tip,
			tip + lag - transform.origin,
			PI,
			weight
		)


## Shortens [param lag] so a bone of [param length] swings at most [member max_swing],
## slowing down as it gets there. Limiting the lag instead of the angle keeps a tip from
## falling behind past its own bone's root, where it would whip around to the other side.
func _within_swing(lag: Vector2, length: float) -> Vector2:
	var longest: float = length * sin(minf(max_swing, deg_to_rad(80.0)))
	if longest < 0.001:
		return Vector2.ZERO
	return lag.normalized() * longest * tanh(lag.length() / longest)
