@tool
class_name MotionSet
extends Resource
## All the procedural animation for a character: shared speeds plus an ordered stack of
## [MotionLayer]s. Save it as its own file to reuse one movement style on many characters.

## Speed, in character pixels per second, at which the walk is fully on.
@export_range(1.0, 1000.0, 1.0, "suffix:px/s") var walk_speed: float = 100.0:
	set(value):
		walk_speed = value
		emit_changed()

## Speed, in character pixels per second, at which the run is fully on.
@export_range(1.0, 2000.0, 1.0, "suffix:px/s") var run_speed: float = 220.0:
	set(value):
		run_speed = value
		emit_changed()

## Horizontal speed, in character pixels per second, needed before the character turns around.
@export_range(0.0, 100.0, 0.5, "suffix:px/s") var turn_threshold: float = 5.0:
	set(value):
		turn_threshold = value
		emit_changed()

## Time to turn around. At 0 the character faces the other way at once. Above 0 the body swings
## around in depth, see [TurnView].
@export_range(0.0, 0.6, 0.01, "suffix:s") var turn_time: float = 0.0:
	set(value):
		turn_time = value
		emit_changed()

## Bones that turn ahead of the body, along with everything on them.
@export var turn_leaders: Array[StringName] = [&"head"]:
	set(value):
		turn_leaders = value
		emit_changed()

## How quickly walk and run blend in and out. Higher is snappier.
@export_range(0.5, 30.0, 0.1) var speed_smoothing: float = 8.0:
	set(value):
		speed_smoothing = value
		emit_changed()

## How quickly the air poses blend in after leaving the ground and out after landing.
@export_range(0.5, 60.0, 0.1) var air_smoothing: float = 11.0:
	set(value):
		air_smoothing = value
		emit_changed()

## The behaviors, applied top to bottom. Put IK layers after the layers that set targets.
@export var layers: Array[MotionLayer] = []:
	set(value):
		ChangeRelay.relink(self, layers, value)
		layers = value
		emit_changed()

## Clips every character with this set can play, such as rolling and climbing.
@export var actions: Array[ActionClip] = []:
	set(value):
		ChangeRelay.relink(self, actions, value)
		actions = value
		emit_changed()

## Stance and attacks of a character without a weapon.
@export var bare_hands: WeaponStyle:
	set(value):
		ChangeRelay.relink(self, [bare_hands], [value])
		bare_hands = value
		emit_changed()
