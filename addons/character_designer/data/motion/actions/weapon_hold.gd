@tool
class_name WeaponHold
extends Resource
## How a weapon is held while doing one thing, such as standing or running.
##
## Distances are in hundredths of a leg length. Angles are in degrees, from straight down
## toward the front: 90 is straight ahead and 180 straight up.

## Near hand: x is the angle of the arm, y how far the hand is from the shoulder, where 100
## is a straight arm.
@export var arm: Vector2 = Vector2(15, 90):
	set(value):
		arm = value
		emit_changed()

## How much of its natural swing the near arm keeps, from 0 (held still) to 1.
@export_range(0.0, 1.0, 0.01) var arm_swing: float = 0.3:
	set(value):
		arm_swing = value
		emit_changed()

## Way the weapon points.
@export var weapon_angle: float = 60.0:
	set(value):
		weapon_angle = value
		emit_changed()

## Turn of the weapon around its own length. 180 brings the edge to the other side.
@export var weapon_roll: float = 0.0:
	set(value):
		weapon_roll = value
		emit_changed()

## How far the weapon has slid through the near hand, toward its tip.
@export var weapon_slide: float = 0.0:
	set(value):
		weapon_slide = value
		emit_changed()

## How much the far hand holds the weapon too, from 0 (not) to 1.
@export_range(0.0, 1.0, 0.01) var far_hand_on_weapon: float = 0.0:
	set(value):
		far_hand_on_weapon = value
		emit_changed()

## Where the far hand holds it, measured from the near hand toward the tip.
@export var far_grip: float = 0.0:
	set(value):
		far_grip = value
		emit_changed()

## Lean of the torso added by the hold. Positive is forward.
@export var torso: float = 0.0:
	set(value):
		torso = value
		emit_changed()

## Turn of the chest from -1 to 1. Positive brings the near shoulder forward.
@export_range(-1.0, 1.0, 0.01) var chest_turn: float = 0.0:
	set(value):
		chest_turn = value
		emit_changed()

## How much further apart the feet stand. Only used standing still.
@export var stance: float = 0.0:
	set(value):
		stance = value
		emit_changed()

## How far the hips sink. Only used standing still.
@export var crouch: float = 0.0:
	set(value):
		crouch = value
		emit_changed()
