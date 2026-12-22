@tool
class_name GaitStyle
extends Resource
## One way of moving on foot, such as a walk or a run, drawn as joint curves you can edit.
##
## The curves describe what a body really does over one cycle, in the way gait laboratories
## record it. Every curve runs from 0 to 1. For the legs and arms that is one full cycle
## (two steps), starting when that side's foot touches the ground. For the body it is one
## step, starting when either foot touches the ground.
##
## Distances are measured in leg lengths, so one style fits short and tall characters.

@export_group("Stride")
## Distance covered by one full cycle (two steps), in leg lengths.
@export_range(0.1, 8.0, 0.01) var stride: float = 1.6:
	set(value):
		stride = value
		emit_changed()
## Share of the cycle each foot spends on the ground. Below a half there is a moment in
## every step with both feet in the air.
@export_range(0.1, 0.8, 0.01) var ground_share: float = 0.6:
	set(value):
		ground_share = value
		emit_changed()

@export_group("Legs")
## Angle of the thigh from straight down, in degrees. Positive is forward.
@export var thigh: Curve:
	set(value):
		ChangeRelay.relink(self, [thigh], [value])
		thigh = value
		emit_changed()
## Bend of the knee, in degrees. 0 is a straight leg.
@export var knee: Curve:
	set(value):
		ChangeRelay.relink(self, [knee], [value])
		knee = value
		emit_changed()
## Angle of the foot to the ground, in degrees. Positive points the toes down.
@export var foot: Curve:
	set(value):
		ChangeRelay.relink(self, [foot], [value])
		foot = value
		emit_changed()

@export_group("Arms")
## Angle of the upper arm from straight down, in degrees. Positive is forward. Each arm
## swings with the opposite leg.
@export var shoulder: Curve:
	set(value):
		ChangeRelay.relink(self, [shoulder], [value])
		shoulder = value
		emit_changed()
## Bend of the elbow, in degrees. 0 is a straight arm.
@export var elbow: Curve:
	set(value):
		ChangeRelay.relink(self, [elbow], [value])
		elbow = value
		emit_changed()

@export_group("Body")
## Height of the hips compared to standing, in hundredths of a leg length. Negative is lower.
@export var hips_height: Curve:
	set(value):
		ChangeRelay.relink(self, [hips_height], [value])
		hips_height = value
		emit_changed()
## Lean of the torso, in degrees. Positive is forward.
@export var torso: Curve:
	set(value):
		ChangeRelay.relink(self, [torso], [value])
		torso = value
		emit_changed()
## How far each hip joint is carried forward and back as the pelvis turns, in hundredths of
## a leg length.
@export_range(0.0, 20.0, 0.1) var pelvis_twist: float = 3.0:
	set(value):
		pelvis_twist = value
		emit_changed()
## How far each shoulder is carried the other way as the chest turns, in hundredths of a
## leg length.
@export_range(0.0, 20.0, 0.1) var chest_twist: float = 4.0:
	set(value):
		chest_twist = value
		emit_changed()


## Returns the value of [param curve] at [param phase], which wraps around. 0 without a curve.
static func read(curve: Curve, phase: float) -> float:
	return curve.sample(fposmod(phase, 1.0)) if curve != null else 0.0
