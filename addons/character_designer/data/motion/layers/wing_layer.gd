@tool
class_name WingLayer
extends MotionLayer
## Folds a wing on the ground, opens it in the air and beats it while the character rises.
##
## The wing is drawn wide open. Every bone has an entry in [member folded], [member lifted]
## and [member lowered]: how far it turns from that drawing when the wing is folded, and at the
## top and the bottom of a beat. Use one layer per wing.

## Speed upward, in character pixels per second, at which the wing beats with full strength.
const FULL_EFFORT_SPEED: float = 160.0
## Share of the strength that is left while gliding down.
const GLIDE_EFFORT: float = 0.18
## Strength of the calm beat while the character holds its fall back, see
## [member MotionInput.is_gliding].
const HOVER_EFFORT: float = 0.5
## Breaths per second and how far they open the folded wing.
const BREATH_PACE: float = 0.3
const BREATH_OPENING: float = 0.035
## How far each bone is behind the one before it, as a share of a beat.
const BONE_DELAY: float = 0.1


class State:
	extends RefCounted
	var open: SecondOrderFloat = SecondOrderFloat.new(1.0, 0.7, 0.0)
	var effort: SecondOrderFloat = SecondOrderFloat.new(1.0, 1.0, 0.0)
	var glide: SecondOrderFloat = SecondOrderFloat.new(1.5, 1.0, 0.0)
	var phase: float = 0.0


## Bones of the wing, from the shoulder outward.
@export var chain: Array[StringName] = []:
	set(value):
		chain = value
		emit_changed()

## Turn of each bone, in degrees, with the wing folded on the back.
@export var folded: PackedFloat32Array = []:
	set(value):
		folded = value
		emit_changed()

## Turn of each bone, in degrees, at the top of a beat.
@export var lifted: PackedFloat32Array = []:
	set(value):
		lifted = value
		emit_changed()

## Turn of each bone, in degrees, at the bottom of a beat.
@export var lowered: PackedFloat32Array = []:
	set(value):
		lowered = value
		emit_changed()

## Beats per second while rising. Falling, the wing glides and only trembles.
@export_range(0.0, 8.0, 0.05) var beats: float = 2.6:
	set(value):
		beats = value
		emit_changed()

## Beats per second while the character holds its fall back.
@export_range(0.0, 8.0, 0.05) var glide_beats: float = 1.0:
	set(value):
		glide_beats = value
		emit_changed()

## How quickly the wing opens and folds. Higher is snappier.
@export_range(0.2, 8.0, 0.05) var opening_speed: float = 2.2:
	set(value):
		opening_speed = value
		emit_changed()

## How far the wing opens at a full run, from 0 (stays folded) to 1.
@export_range(0.0, 1.0, 0.01) var open_running: float = 0.16:
	set(value):
		open_running = value
		emit_changed()

## Where in the beat the wing starts, as a share of one beat. Give the far wing a little, so
## that the two are not in step like a machine.
@export_range(0.0, 1.0, 0.01) var offset: float = 0.0:
	set(value):
		offset = value
		emit_changed()


func create_state() -> RefCounted:
	return State.new()


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var memory: State = state as State
	memory.open.configure(opening_speed, 0.7, 0.0)
	var wanted: float = maxf(context.air_amount, context.run_amount * open_running)
	var open: float = clampf(memory.open.update(context.delta, wanted), 0.0, 1.15)
	var rising: float = clampf(-context.rig_velocity.y / FULL_EFFORT_SPEED, GLIDE_EFFORT, 1.0)
	var is_gliding: bool = context.input.is_gliding
	var glide: float = clampf(
		memory.glide.update(context.delta, 1.0 if is_gliding else 0.0), 0.0, 1.0
	)
	if is_gliding:
		rising = HOVER_EFFORT
	var effort: float = clampf(memory.effort.update(context.delta, rising), 0.0, 1.0)
	var in_air: float = clampf(context.air_amount, 0.0, 1.0)
	var flying: float = lerpf(lerpf(beats * 0.5, beats, effort), glide_beats, glide)
	var pace: float = lerpf(BREATH_PACE, flying, in_air)
	memory.phase = fposmod(memory.phase + pace * context.delta, 1.0)
	for index: int in chain.size():
		var beat: float = sin((memory.phase + offset - BONE_DELAY * index) * TAU)
		var spread: float = open + (1.0 - in_air) * BREATH_OPENING * beat
		var stroke: float = _turn_at(lifted if beat > 0.0 else lowered, index) * absf(beat)
		var turn: float = _turn_at(folded, index) * (1.0 - spread) + stroke * effort * in_air
		pose.add_rotation(chain[index], turn * weight)


func _turn_at(turns: PackedFloat32Array, index: int) -> float:
	return deg_to_rad(turns[index]) if index < turns.size() else 0.0
