@tool
class_name ActionKey
extends Resource
## One moment of an [ActionClip]: where the body, arms, weapon and feet are at a given time.
##
## The clip draws a smooth path through its keys, so a key is a pose the body passes through,
## not a stop. Two keys that are almost the same make a pause.
##
## Distances are in hundredths of a leg length, so one clip fits short and tall characters.
## x is forward and y is down. Angles are in degrees.

## Seconds from the start of the clip.
@export_range(0.0, 20.0, 0.001, "suffix:s") var time: float = 0.0:
	set(value):
		time = value
		emit_changed()

@export_group("Body")
## Where the hips move from their standing place.
@export var hips: Vector2 = Vector2.ZERO:
	set(value):
		hips = value
		emit_changed()

## Lean of the torso. Positive is forward.
@export var torso: float = 0.0:
	set(value):
		torso = value
		emit_changed()

## Tilt of the head compared to level. Positive looks down.
@export var head: float = 0.0:
	set(value):
		head = value
		emit_changed()

## Turn of the chest from -1 to 1. Positive brings the near shoulder forward.
@export_range(-1.0, 1.0, 0.01) var chest_turn: float = 0.0:
	set(value):
		chest_turn = value
		emit_changed()

## Turn of the pelvis from -1 to 1. Positive brings the near hip forward.
@export_range(-1.0, 1.0, 0.01) var hips_turn: float = 0.0:
	set(value):
		hips_turn = value
		emit_changed()

## Turn of the whole body around its middle, as in a roll. 360 is once around, forward.
@export var spin: float = 0.0:
	set(value):
		spin = value
		emit_changed()

@export_group("Arms")
## Near hand: x is the angle of the arm from straight down, toward the front, and y how far
## the hand is from the shoulder, where 100 is a straight arm. 90 is straight ahead, 180 up.
@export var near_arm: Vector2 = Vector2(10, 95):
	set(value):
		near_arm = value
		emit_changed()

## Far hand, in the same way. Not used while it holds the weapon.
@export var far_arm: Vector2 = Vector2(10, 95):
	set(value):
		far_arm = value
		emit_changed()

## Where the near hand holds on to something, from the ground at the start of the clip.
## Used instead of [member near_arm] when the clip has [member ActionClip.handholds].
@export var near_handhold: Vector2 = Vector2.ZERO:
	set(value):
		near_handhold = value
		emit_changed()

## The same for the far hand.
@export var far_handhold: Vector2 = Vector2.ZERO:
	set(value):
		far_handhold = value
		emit_changed()

@export_group("Weapon")
## Way the weapon points, from straight down toward the front. 90 is straight ahead, 180 up.
@export var weapon_angle: float = 60.0:
	set(value):
		weapon_angle = value
		emit_changed()

## Turn of the weapon around its own length. 180 brings the edge to the other side.
@export var weapon_roll: float = 0.0:
	set(value):
		weapon_roll = value
		emit_changed()

## How far the weapon points toward or away from the viewer. It looks shorter, up to 90.
@export_range(-85.0, 85.0, 0.5) var weapon_tilt: float = 0.0:
	set(value):
		weapon_tilt = value
		emit_changed()

## How far the weapon slides through the near hand, toward its tip.
@export var weapon_slide: float = 0.0:
	set(value):
		weapon_slide = value
		emit_changed()

## How much the far hand holds the weapon, from 0 (not) to 1.
@export_range(0.0, 1.0, 0.01) var far_hand_on_weapon: float = 0.0:
	set(value):
		far_hand_on_weapon = value
		emit_changed()

## Where the far hand holds the weapon, measured from the near hand toward the tip.
@export var far_grip: float = 0.0:
	set(value):
		far_grip = value
		emit_changed()

@export_group("Shield")
## Tilt of the shield. 0 is upright and positive tips its top forward. Used when the clip has
## [member ActionClip.moves_shield].
@export var shield_angle: float = 0.0:
	set(value):
		shield_angle = value
		emit_changed()

## How much of the shield's front is seen, from 0 to 90 (all of it).
@export_range(0.0, 90.0, 0.5) var shield_turn: float = 45.0:
	set(value):
		shield_turn = value
		emit_changed()

@export_group("Feet")
## Near foot, from where it stands. Negative y lifts it.
@export var near_foot: Vector2 = Vector2.ZERO:
	set(value):
		near_foot = value
		emit_changed()

## How far the near toes point down.
@export var near_foot_pitch: float = 0.0:
	set(value):
		near_foot_pitch = value
		emit_changed()

## Far foot, from where it stands. Negative y lifts it.
@export var far_foot: Vector2 = Vector2.ZERO:
	set(value):
		far_foot = value
		emit_changed()

## How far the far toes point down.
@export var far_foot_pitch: float = 0.0:
	set(value):
		far_foot_pitch = value
		emit_changed()

@export_group("Travel")
## How far the whole character has moved since the start. Feet and handholds stay where
## they are on the ground while the character moves past them.
@export var travel: Vector2 = Vector2.ZERO:
	set(value):
		travel = value
		emit_changed()
