@tool
class_name SquashStretchLayer
extends MotionLayer
## Stretches the body with vertical speed in the air and squashes it on landing,
## then springs back. The hips dip on landing so the knees bend to absorb the hit.


class State:
	extends RefCounted
	var spring: SecondOrderFloat


@export_group("Stretch")
## Largest stretch in the air. 0.1 means 10 percent taller.
@export_range(0.0, 0.5, 0.005) var max_stretch: float = 0.03:
	set(value):
		max_stretch = value
		emit_changed()
## Vertical speed, in character pixels per second, that gives the largest stretch.
@export_range(1.0, 2000.0, 1.0, "suffix:px/s") var stretch_speed: float = 300.0:
	set(value):
		stretch_speed = value
		emit_changed()

@export_group("Landing")
## Largest squash on landing. 0.2 means 20 percent shorter.
@export_range(0.0, 0.6, 0.005) var max_squash: float = 0.06:
	set(value):
		max_squash = value
		emit_changed()
## Landing speed, in character pixels per second, that gives the largest squash.
@export_range(1.0, 2000.0, 1.0, "suffix:px/s") var squash_speed: float = 350.0:
	set(value):
		squash_speed = value
		emit_changed()
## How far the hips dip at the largest squash, in character pixels.
@export_range(0.0, 30.0, 0.5, "suffix:px") var landing_dip: float = 9.0:
	set(value):
		landing_dip = value
		emit_changed()
## How far the torso folds forward at the largest squash.
@export_range(0.0, 45.0, 0.5, "radians_as_degrees") var landing_fold: float = deg_to_rad(12.0):
	set(value):
		landing_fold = value
		emit_changed()
## Bone that folds forward on landing.
@export var spine_bone: StringName = &"spine":
	set(value):
		spine_bone = value
		emit_changed()
## Bone that stays level while the torso folds.
@export var head_bone: StringName = &"head":
	set(value):
		head_bone = value
		emit_changed()
## Bone that dips on landing.
@export var hips_bone: StringName = &"hips":
	set(value):
		hips_bone = value
		emit_changed()
## How much the body widens as it squashes, from 0 (not at all) to 1 (keeps its area).
@export_range(0.0, 1.0, 0.01) var keep_volume: float = 0.7:
	set(value):
		keep_volume = value
		emit_changed()

@export_group("Spring")
## How fast the body springs back, in cycles per second.
@export_range(0.1, 12.0, 0.05) var frequency: float = 2.6:
	set(value):
		frequency = value
		emit_changed()
## Below 1 wobbles, 1 settles smoothly, above 1 is sluggish.
@export_range(0.0, 2.0, 0.01) var damping: float = 0.65:
	set(value):
		damping = value
		emit_changed()


func create_state() -> RefCounted:
	var memory: State = State.new()
	memory.spring = SecondOrderFloat.new(frequency, damping, 0.0)
	return memory


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var memory: State = state as State
	memory.spring.configure(frequency, damping, 0.0)
	if context.input.just_landed:
		var impact: float = context.to_rig_speed(context.input.impact_speed)
		var squash: float = max_squash * clampf(impact / squash_speed, 0.0, 1.0)
		memory.spring.kick(-squash * _kick_per_squash())
	var target: float = 0.0
	if not context.input.on_floor:
		target = max_stretch * clampf(absf(context.rig_velocity.y) / stretch_speed, 0.0, 1.0)
	var amount: float = memory.spring.update(context.delta, target) * weight
	var height: float = maxf(1.0 + amount, 0.1)
	pose.body_scale *= Vector2(lerpf(1.0, 1.0 / height, keep_volume), height)
	if amount < 0.0 and max_squash > 0.0:
		var impact_share: float = -amount / max_squash
		pose.add_offset(hips_bone, Vector2(0.0, landing_dip * impact_share))
		pose.add_rotation(spine_bone, landing_fold * impact_share)
		pose.add_rotation(head_bone, -landing_fold * impact_share * 0.6)


## Spring speed that makes the spring swing out to a squash of exactly 1 from rest.
## Landing kicks the spring instead of jumping it straight to the squash, so the body
## squashes over a few frames rather than snapping in one.
func _kick_per_squash() -> float:
	var omega: float = TAU * maxf(frequency, 0.001)
	if damping >= 1.0:
		return omega * exp(1.0)
	var ringing: float = sqrt(1.0 - damping * damping)
	return omega * exp(damping / ringing * atan2(ringing, damping))
