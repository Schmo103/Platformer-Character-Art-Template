@tool
class_name GaitCycleLayer
extends MotionLayer
## Walk and run: sets foot targets, bounces the hips and swings the arms.
##
## The cycle advances by distance travelled, not time, so feet never slide on the ground.
## Feet are only given targets here; put a [LegIKLayer] after this layer to move the legs.


class State:
	extends RefCounted
	var phase: float = 0.0
	var rest_feet: Dictionary[StringName, Vector2] = {}


@export_group("Bones")
## Bone that bounces with each step.
@export var hips_bone: StringName = &"hips":
	set(value):
		hips_bone = value
		emit_changed()
## Foot bones. The first starts the cycle; the others follow evenly spaced in time.
@export var feet: Array[StringName] = [&"foot_back", &"foot_front"]:
	set(value):
		feet = value
		emit_changed()
## Upper arm bones, swung opposite to the foot at the same index.
@export var upper_arms: Array[StringName] = [&"upper_arm_front", &"upper_arm_back"]:
	set(value):
		upper_arms = value
		emit_changed()
## Forearm bones, bent at the elbow while moving.
@export var forearms: Array[StringName] = [&"forearm_front", &"forearm_back"]:
	set(value):
		forearms = value
		emit_changed()

@export_group("Walk")
## Distance covered by one full cycle (two steps) at walking speed.
@export_range(4.0, 400.0, 1.0, "suffix:px") var walk_stride: float = 56.0:
	set(value):
		walk_stride = value
		emit_changed()
## How high a foot lifts while walking.
@export_range(0.0, 40.0, 0.5, "suffix:px") var walk_step_height: float = 5.0:
	set(value):
		walk_step_height = value
		emit_changed()
## How far the hips bob up and down while walking.
@export_range(0.0, 10.0, 0.1, "suffix:px") var walk_bounce: float = 1.5:
	set(value):
		walk_bounce = value
		emit_changed()
## Arm swing while walking.
@export_range(0.0, 90.0, 0.5, "radians_as_degrees") var walk_arm_swing: float = deg_to_rad(22.0):
	set(value):
		walk_arm_swing = value
		emit_changed()
## Elbow bend while walking.
@export_range(0.0, 150.0, 0.5, "radians_as_degrees") var walk_elbow_bend: float = deg_to_rad(15.0):
	set(value):
		walk_elbow_bend = value
		emit_changed()

@export_group("Run")
## Distance covered by one full cycle (two steps) at running speed.
@export_range(4.0, 600.0, 1.0, "suffix:px") var run_stride: float = 100.0:
	set(value):
		run_stride = value
		emit_changed()
## How high a foot lifts while running.
@export_range(0.0, 60.0, 0.5, "suffix:px") var run_step_height: float = 11.0:
	set(value):
		run_step_height = value
		emit_changed()
## How far the hips bob up and down while running.
@export_range(0.0, 20.0, 0.1, "suffix:px") var run_bounce: float = 3.0:
	set(value):
		run_bounce = value
		emit_changed()
## How far the hips sink while running, for a lower, more athletic stance.
@export_range(0.0, 20.0, 0.1, "suffix:px") var run_crouch: float = 3.0:
	set(value):
		run_crouch = value
		emit_changed()
## Arm swing while running.
@export_range(0.0, 120.0, 0.5, "radians_as_degrees") var run_arm_swing: float = deg_to_rad(50.0):
	set(value):
		run_arm_swing = value
		emit_changed()
## Elbow bend while running.
@export_range(0.0, 150.0, 0.5, "radians_as_degrees") var run_elbow_bend: float = deg_to_rad(80.0):
	set(value):
		run_elbow_bend = value
		emit_changed()


func create_state() -> RefCounted:
	return State.new()


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var memory: State = state as State
	if memory.rest_feet.is_empty():
		_store_rest_feet(memory, context)
	var run: float = context.run_amount
	var move: float = context.move_amount * weight
	var stride: float = lerpf(walk_stride, run_stride, run)
	memory.phase = fposmod(memory.phase + context.ground_distance() / stride, 1.0)

	var step_height: float = lerpf(walk_step_height, run_step_height, run)
	for index: int in feet.size():
		var foot: StringName = feet[index]
		if not memory.rest_feet.has(foot):
			continue
		var foot_phase: float = fposmod(memory.phase + float(index) / float(feet.size()), 1.0)
		var step: Vector2 = _foot_step(foot_phase, stride, step_height)
		pose.set_foot_target(
			foot, memory.rest_feet[foot] + Vector2(step.x * move, 0.0), step.y * move
		)

	var bounce: float = lerpf(walk_bounce, run_bounce, run)
	var bob: float = 0.5 - 0.5 * cos(memory.phase * TAU * 2.0)
	pose.add_offset(hips_bone, Vector2(0.0, (bounce * bob + run_crouch * run) * move))

	var swing: float = lerpf(walk_arm_swing, run_arm_swing, run) * move
	var bend: float = lerpf(walk_elbow_bend, run_elbow_bend, run) * move
	for index: int in upper_arms.size():
		var arm_phase: float = memory.phase + float(index) / float(maxi(upper_arms.size(), 1))
		pose.add_rotation(upper_arms[index], -cos(arm_phase * TAU) * swing)
	for forearm: StringName in forearms:
		pose.add_rotation(forearm, -bend)


## Returns the foot's forward offset (x) and lift (y) at [param foot_phase].
## The first half of the cycle is stance (foot planted, sliding back relative to the body),
## the second half is swing (foot lifted and carried forward).
func _foot_step(foot_phase: float, stride: float, step_height: float) -> Vector2:
	var reach: float = stride * 0.25
	if foot_phase < 0.5:
		return Vector2(lerpf(reach, -reach, foot_phase * 2.0), 0.0)
	var swing: float = (foot_phase - 0.5) * 2.0
	return Vector2(lerpf(-reach, reach, smoothstep(0.0, 1.0, swing)), sin(swing * PI) * step_height)


func _store_rest_feet(memory: State, context: MotionContext) -> void:
	var rest: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		context.bones_parent_first, null
	)
	for foot: StringName in feet:
		if rest.has(foot):
			memory.rest_feet[foot] = rest[foot].origin
