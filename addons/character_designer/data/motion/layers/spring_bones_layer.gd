@tool
class_name SpringBonesLayer
extends MotionLayer
## Makes bones lag behind and wobble as the body moves: hair tufts, ears, antennae, bellies.
## Each bone's tip chases where it should be with a spring.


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

## If a tip ends up this far, in world pixels, from where it should be (after a teleport),
## it snaps back instead of swinging.
@export_range(10.0, 2000.0, 1.0, "suffix:px") var snap_distance: float = 300.0:
	set(value):
		snap_distance = value
		emit_changed()


func create_state() -> RefCounted:
	return State.new()


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var memory: State = state as State
	var world_to_rig: Transform2D = context.rig_to_world.affine_inverse()
	for bone_name: StringName in bones:
		var bone: BoneDefinition = context.rig.find_bone(bone_name)
		if bone == null:
			continue
		var transform: Transform2D = (
			RigKinematics.global_transforms(context.bones_parent_first, pose)[bone_name]
		)
		var tip_world: Vector2 = context.rig_to_world * (transform * bone.tip)
		var spring: SecondOrderVector2 = memory.springs.get(bone_name)
		if spring == null:
			spring = SecondOrderVector2.new(frequency, damping, response, tip_world)
			memory.springs[bone_name] = spring
		spring.configure(frequency, damping, response)
		if spring.value.distance_to(tip_world) > snap_distance:
			spring.reset(tip_world)
		var simulated: Vector2 = world_to_rig * spring.update(context.delta, tip_world)
		RigKinematics.aim_bone(
			context.bones_parent_first,
			pose,
			bone_name,
			bone.tip,
			simulated - transform.origin,
			max_swing,
			weight
		)
