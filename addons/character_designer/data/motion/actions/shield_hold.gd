@tool
class_name ShieldHold
extends Resource
## How a shield is carried while doing one thing, such as standing or running.
##
## Distances are in hundredths of a leg length. Angles are in degrees.

## Far hand, which is behind the shield: x is the angle of the arm from straight down toward
## the front, y how far the hand is from the shoulder, where 100 is a straight arm.
@export var arm: Vector2 = Vector2(50, 70):
	set(value):
		arm = value
		emit_changed()

## How much of its natural swing the arm keeps, from 0 (held still) to 1.
@export_range(0.0, 1.0, 0.01) var arm_swing: float = 0.2:
	set(value):
		arm_swing = value
		emit_changed()

## Tilt of the shield. 0 is upright and positive tips its top forward.
@export_range(-180.0, 180.0, 0.5) var angle: float = 0.0:
	set(value):
		angle = value
		emit_changed()

## How much of its front is seen: 90 all of it, and less as it turns toward the opponent.
@export_range(0.0, 90.0, 0.5) var turn: float = 55.0:
	set(value):
		turn = value
		emit_changed()
