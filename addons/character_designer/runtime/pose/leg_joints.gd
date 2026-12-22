class_name LegJoints
extends RefCounted
## How far the joints of a leg turn. Everything that bends legs keeps to these, so a leg never
## folds the wrong way, wherever its foot is asked to go. Angles are for a body that faces
## right; for the thigh and knee they are measured from a straight, standing leg.

## Thigh: up to the chest, and back.
const THIGH: Vector2 = Vector2(deg_to_rad(-140.0), deg_to_rad(62.0))
## Knee: straight, and with the heel at the seat.
const KNEE: Vector2 = Vector2(0.0, deg_to_rad(150.0))
## Ankle, from square to the shin: toes up, and toes down.
const ANKLE: Vector2 = Vector2(deg_to_rad(-48.0), deg_to_rad(66.0))


## Returns the angle a joint with [param limits] makes when [param angle] is asked of it. Past
## a limit it stays there, and relaxes the further off the question is, so it never jumps from
## one limit to the other.
static func within(limits: Vector2, angle: float) -> float:
	var middle: float = (limits.x + limits.y) / 2.0
	var each_way: float = (limits.y - limits.x) / 2.0
	var turn: float = wrapf(angle - middle, -PI, PI)
	var past: float = (absf(turn) - each_way) / (PI - each_way)
	if past <= 0.0:
		return middle + turn
	return middle + signf(turn) * each_way * (1.0 - smoothstep(0.0, 1.0, past))
