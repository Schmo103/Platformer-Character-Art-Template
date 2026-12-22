@tool
class_name IdleBreathLayer
extends MotionLayer
## Standing still like a living body: slow breathing, and weight drifting from one leg to
## the other. Fades out while moving.
##
## The drift never repeats exactly. The spine leans back over the feet as the hips drift,
## the head stays level a moment later, and the arms hang and follow last.

## Share of a breath spent breathing in. Breathing out takes longer.
const INHALE_SHARE: float = 0.4
## How much later each part follows the hips, in seconds.
const HEAD_DELAY: float = 0.25
const ARM_DELAY: float = 0.55


class State:
	extends RefCounted
	var time: float = 0.0


@export_group("Bones")
## Bone that rises with each breath.
@export var chest_bone: StringName = &"spine":
	set(value):
		chest_bone = value
		emit_changed()

## Bone that nods with each breath.
@export var head_bone: StringName = &"head":
	set(value):
		head_bone = value
		emit_changed()

## Bone that drifts as the weight shifts.
@export var hips_bone: StringName = &"hips":
	set(value):
		hips_bone = value
		emit_changed()

## Upper arm bones, whose shoulders rise with each breath.
@export var upper_arms: Array[StringName] = [&"upper_arm_front", &"upper_arm_back"]:
	set(value):
		upper_arms = value
		emit_changed()

@export_group("Breathing")
## Breaths per minute.
@export_range(4.0, 60.0, 0.5) var breaths_per_minute: float = 15.0:
	set(value):
		breaths_per_minute = value
		emit_changed()

## How far the chest rises, in character pixels.
@export_range(0.0, 4.0, 0.05, "suffix:px") var chest_rise: float = 0.7:
	set(value):
		chest_rise = value
		emit_changed()

## How far the shoulders rise on top of the chest, in character pixels.
@export_range(0.0, 4.0, 0.05, "suffix:px") var shoulder_rise: float = 0.5:
	set(value):
		shoulder_rise = value
		emit_changed()

## How far the head tips back on each breath.
@export_range(0.0, 10.0, 0.1, "radians_as_degrees") var head_nod: float = deg_to_rad(1.5):
	set(value):
		head_nod = value
		emit_changed()

@export_group("Weight shift")
## How far the hips drift forward and back, in character pixels.
@export_range(0.0, 10.0, 0.1, "suffix:px") var sway: float = 1.8:
	set(value):
		sway = value
		emit_changed()

## Seconds one drift there and back takes, about.
@export_range(1.0, 20.0, 0.1, "suffix:s") var sway_time: float = 5.5:
	set(value):
		sway_time = value
		emit_changed()

@export_group("Moving")
## How much of the breathing is kept while walking or running, from 0 to 1.
@export_range(0.0, 1.0, 0.01) var keep_while_moving: float = 0.3:
	set(value):
		keep_while_moving = value
		emit_changed()


func create_state() -> RefCounted:
	return State.new()


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var memory: State = state as State
	memory.time += context.delta
	_breathe(pose, memory.time, weight * lerpf(1.0, keep_while_moving, context.move_amount))
	var still: float = weight * (1.0 - context.move_amount) * (1.0 - context.air_amount)
	_shift_weight(pose, memory.time, still)


func _breathe(pose: Pose, time: float, strength: float) -> void:
	var breath: float = _breath(time) * strength
	pose.add_offset(chest_bone, Vector2(0.0, -chest_rise * breath))
	pose.add_rotation(head_bone, -head_nod * breath)
	for arm: StringName in upper_arms:
		pose.add_offset(arm, Vector2(0.0, -shoulder_rise * breath))


## Returns how full the lungs are, from 0 to 1.
func _breath(time: float) -> float:
	var phase: float = fposmod(time * breaths_per_minute / 60.0, 1.0)
	if phase < INHALE_SHARE:
		return smoothstep(0.0, 1.0, phase / INHALE_SHARE)
	return 1.0 - smoothstep(0.0, 1.0, (phase - INHALE_SHARE) / (1.0 - INHALE_SHARE))


func _shift_weight(pose: Pose, time: float, strength: float) -> void:
	var hips: float = _drift(time) * strength
	# Shifting onto one leg also lets the hips sink a little.
	pose.add_offset(hips_bone, Vector2(hips * sway, absf(hips) * sway * 0.25))
	var lean: float = deg_to_rad(sway)
	pose.add_rotation(chest_bone, -hips * lean)
	pose.add_rotation(head_bone, _drift(time - HEAD_DELAY) * strength * lean * 0.8)
	for index: int in upper_arms.size():
		var hang: float = _drift(time - ARM_DELAY - 0.2 * float(index)) * strength
		pose.add_rotation(upper_arms[index], hang * lean * 1.4)


## Returns a slow wandering value of about -1 to 1. Two waves that never line up keep it
## from looking like a loop.
func _drift(time: float) -> float:
	var turn: float = time / sway_time * TAU
	return sin(turn) * 0.7 + sin(turn * 0.618 + 1.3) * 0.3
