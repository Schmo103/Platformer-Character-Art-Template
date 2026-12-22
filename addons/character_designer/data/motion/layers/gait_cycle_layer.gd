@tool
class_name GaitCycleLayer
extends MotionLayer
## Walk and run: moves the legs, hips, torso and arms through a [GaitStyle].
##
## The cycle advances by distance travelled, not time, and a foot on the ground moves
## exactly with the ground, so feet never slide. In between, each foot follows the path that
## the style's thigh and knee curves give it.
## Feet are only given targets here; put a [LegIKLayer] after this layer to move the legs.

## A foot that takes this little part in the gait stands still.
const STANDS_STILL: float = 0.00001
## Where in its cycle the leading foot is held while in the air: just before it lands.
const LANDING_PHASE: float = 0.96
## Below this speed, in character pixels per second, the character is coming to a stop.
const STOP_SPEED: float = 12.0
## Shortest steps taken while setting off or stopping, compared to full ones.
const SHORTEST_STEP: float = 0.35
## How quickly a foot joins or leaves the cycle.
const FOOT_BLEND: float = 24.0
## How much later than the torso the head nods, in steps.
const HEAD_DELAY: float = 0.12


## One leg's measurements, read from the rig.
class Leg:
	extends RefCounted
	var thigh_bone: StringName
	var thigh_length: float
	var shin_length: float
	var toe_length: float
	## Ankle in rig space when standing.
	var rest_foot: Vector2
	## How far the hip joint is ahead of the ankle when standing.
	var hip_ahead: float
	## Height of the hip joint above the ankle when standing.
	var hip_height: float
	## How much of the cycle the foot follows right now, from 0 to 1.
	var amount: float = 0.0


class State:
	extends RefCounted
	## Cycles travelled so far.
	var travel: float = 0.0
	var legs: Dictionary[StringName, Leg] = {}
	var leg_length: float = 1.0
	## While stopping, the foot that steps into place first.
	var first_to_stop: StringName = &""


@export_group("Bones")
## Bone that rises and sinks with each step.
@export var hips_bone: StringName = &"hips":
	set(value):
		hips_bone = value
		emit_changed()
## Bone that leans with each step.
@export var spine_bone: StringName = &"spine":
	set(value):
		spine_bone = value
		emit_changed()
## Bone that stays level while the torso leans.
@export var head_bone: StringName = &"head":
	set(value):
		head_bone = value
		emit_changed()
## Foot bones. The first starts the cycle; the others follow evenly spaced in time.
@export var feet: Array[StringName] = [&"foot_back", &"foot_front"]:
	set(value):
		feet = value
		emit_changed()
## Upper arm bones. Each swings along with the foot at the same index, so list the arm of
## the other side.
@export var upper_arms: Array[StringName] = [&"upper_arm_front", &"upper_arm_back"]:
	set(value):
		upper_arms = value
		emit_changed()
## Forearm bones, in the same order as the upper arms.
@export var forearms: Array[StringName] = [&"forearm_front", &"forearm_back"]:
	set(value):
		forearms = value
		emit_changed()

@export_group("Styles")
## How the character walks.
@export var walk: GaitStyle = preload("../../../presets/gaits/walk.tres"):
	set(value):
		ChangeRelay.relink(self, [walk], [value])
		walk = value
		emit_changed()
## How the character runs.
@export var run: GaitStyle = preload("../../../presets/gaits/run.tres"):
	set(value):
		ChangeRelay.relink(self, [run], [value])
		run = value
		emit_changed()

@export_group("Personality")
## Longer or shorter steps than the styles have.
@export_range(0.3, 3.0, 0.01) var stride_scale: float = 1.0:
	set(value):
		stride_scale = value
		emit_changed()
## How high the feet are picked up compared to the styles.
@export_range(0.0, 2.0, 0.01) var lift_scale: float = 1.0:
	set(value):
		lift_scale = value
		emit_changed()
## How much the hips rise and sink compared to the styles.
@export_range(0.0, 3.0, 0.01) var bounce_scale: float = 1.0:
	set(value):
		bounce_scale = value
		emit_changed()
## How much the arms swing compared to the styles.
@export_range(0.0, 2.0, 0.01) var arm_scale: float = 1.0:
	set(value):
		arm_scale = value
		emit_changed()
## How much the torso leans and turns with each step compared to the styles.
@export_range(0.0, 3.0, 0.01) var torso_scale: float = 1.0:
	set(value):
		torso_scale = value
		emit_changed()
## How much one step differs from the next. 0 repeats every step exactly, like a machine.
@export_range(0.0, 0.5, 0.01) var variation: float = 0.1:
	set(value):
		variation = value
		emit_changed()

@export_group("Jumping")
## The foot that is in front in the air pose. It lands first and the cycle goes on from there.
@export var leading_foot: StringName = &"foot_front":
	set(value):
		leading_foot = value
		emit_changed()

@export_group("Standing")
## How far apart the feet are placed when standing still, more than in the rest pose.
@export_range(-10.0, 30.0, 0.5, "suffix:px") var stand_spread: float = 0.0:
	set(value):
		stand_spread = value
		emit_changed()
## How far the hips sink when standing still, so the knees are not locked.
@export_range(0.0, 10.0, 0.1, "suffix:px") var stand_ease: float = 0.0:
	set(value):
		stand_ease = value
		emit_changed()


func create_state() -> RefCounted:
	return State.new()


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	if walk == null or run == null:
		return
	var memory: State = state as State
	if memory.legs.is_empty():
		_measure_legs(memory, context)
	var running: float = context.run_amount
	var stride: float = lerpf(walk.stride, run.stride, running) * stride_scale * memory.leg_length
	var step_size: float = maxf(context.move_amount, SHORTEST_STEP)
	memory.travel += context.ground_distance() / maxf(stride * step_size, 0.001)

	if context.air_amount > 0.95 and leading_foot in feet:
		# The body shows the air pose now, so the cycle can wait unseen for the landing.
		memory.travel = floorf(memory.travel) + LANDING_PHASE
		memory.travel -= float(feet.find(leading_foot)) / float(feet.size())

	# The legs and arms leave the cycle in the air and pick it up again on landing.
	var grounded: float = weight * (1.0 - context.air_amount)
	var move: float = context.move_amount * grounded
	_choose_first_to_stop(memory, context)
	for index: int in feet.size():
		if memory.legs.has(feet[index]):
			var phase: float = memory.travel + float(index) / float(feet.size())
			_move_leg(pose, context, memory, feet[index], phase, stride)
	_move_body(pose, memory, running, move)
	pose.add_offset(hips_bone, Vector2(0.0, stand_ease * (1.0 - context.move_amount) * grounded))
	# The rig flips halfway through a turn. Arms drawn in to the body then do not jump across.
	var facing: float = clampf(context.body_turn, 0.0, 1.0)
	for index: int in upper_arms.size():
		var phase: float = memory.travel + float(index) / float(upper_arms.size())
		_move_arm(pose, memory, index, phase, running, move * facing)


## Sets the target of one foot and carries its hip joint along with the pelvis.
func _move_leg(
	pose: Pose, context: MotionContext, memory: State, foot: StringName, phase: float, stride: float
) -> void:
	var leg: Leg = memory.legs[foot]
	var amount: float = _foot_amount(memory, context, foot)
	leg.amount = lerpf(leg.amount, amount, 1.0 - exp(-FOOT_BLEND * context.delta))
	var move: float = leg.amount * weight * (1.0 - context.air_amount)
	var twist: float = lerpf(walk.pelvis_twist, run.pelvis_twist, context.run_amount) / 100.0
	var hip_shift: float = cos(phase * TAU) * twist * torso_scale * memory.leg_length
	pose.add_offset(leg.thigh_bone, Vector2(hip_shift * move, 0.0))

	var step: Vector3 = Vector3.ZERO
	if move > STANDS_STILL:
		step = _foot_step(leg, phase, context.run_amount, stride, twist * torso_scale)
	var place: float = 1.0 if leg.rest_foot.x >= 0.0 else -1.0
	var stand: float = place * stand_spread * 0.5 * (1.0 - move)
	var standing: float = place * stand_spread * 0.5
	pose.rest_feet[foot] = leg.rest_foot
	pose.standing_feet[foot] = leg.rest_foot + Vector2(standing, 0.0)
	pose.set_foot_target(
		foot, leg.rest_foot + Vector2(step.x * move + stand, 0.0), step.y * move, step.z * move
	)


## Returns where a foot is at [param phase] of its cycle: x is how far ahead of its standing
## place, y how high its toes and heel are lifted, and z how far the toes point down.
func _foot_step(leg: Leg, phase: float, running: float, stride: float, twist: float) -> Vector3:
	phase = fposmod(phase, 1.0)
	var planted: float = lerpf(walk.ground_share, run.ground_share, running)
	var angle: float = _foot_angle(phase, planted, running)
	if phase < planted:
		return Vector3(_planted_x(leg, phase, planted, running, stride, twist), 0.0, angle)
	# In the air the foot goes where the thigh and knee take it, plus whatever is needed to
	# leave and meet the ground exactly where it is planted.
	var swing: float = (phase - planted) / (1.0 - planted)
	var spot: Vector2 = _swing_spot(leg, phase, planted, running, twist)
	var leaving: Vector2 = _swing_spot(leg, planted, planted, running, twist)
	var meeting: Vector2 = _swing_spot(leg, 1.0, planted, running, twist)
	var toe_off: Vector2 = Vector2(
		_planted_x(leg, planted, planted, running, stride, twist),
		_heel_rise(leg, _foot_angle(planted, planted, running))
	)
	var fix: Vector2 = (toe_off - leaving).lerp(
		Vector2(0.0, -meeting.y), smoothstep(0.0, 1.0, swing)
	)
	spot += fix
	var lift: float = maxf(spot.y - _heel_rise(leg, angle), 0.0)
	return Vector3(spot.x, lift * lift_scale, angle)


## Returns how far ahead of its standing place a foot on the ground is. It moves back with
## the ground, and rolls forward over its toes as the heel comes up.
func _planted_x(
	leg: Leg, phase: float, planted: float, running: float, stride: float, twist: float
) -> float:
	var roll: float = 1.0 - cos(maxf(_foot_angle(phase, planted, running), 0.0))
	return _swing_spot(leg, 0.0, planted, running, twist).x - phase * stride + leg.toe_length * roll


## Returns where the thigh and knee curves put the ankle: x ahead of its standing place and
## y above the ground.
func _swing_spot(leg: Leg, phase: float, planted: float, running: float, twist: float) -> Vector2:
	var thigh: float = deg_to_rad(_read_leg(walk.thigh, run.thigh, phase, planted, running))
	var shin: float = thigh - deg_to_rad(_read_leg(walk.knee, run.knee, phase, planted, running))
	var ahead: float = sin(thigh) * leg.thigh_length + sin(shin) * leg.shin_length
	var below: float = cos(thigh) * leg.thigh_length + cos(shin) * leg.shin_length
	var length: float = leg.thigh_length + leg.shin_length
	var hips: float = _hips_height(phase * float(feet.size()), running) * length
	return Vector2(
		ahead + leg.hip_ahead + cos(phase * TAU) * twist * length, leg.hip_height + hips - below
	)


func _foot_angle(phase: float, planted: float, running: float) -> float:
	return deg_to_rad(_read_leg(walk.foot, run.foot, phase, planted, running))


## Returns how high the ankle is when the toes touch the ground at [param angle].
func _heel_rise(leg: Leg, angle: float) -> float:
	return leg.toe_length * maxf(sin(angle), 0.0)


## Blends two leg curves. Each is read at its own matching moment, so that a walk's push-off
## blends with a run's push-off although they come at different times.
func _read_leg(
	walking: Curve, running: Curve, phase: float, planted: float, amount: float
) -> float:
	return _mix(
		walking,
		running,
		_matching_phase(phase, planted, walk.ground_share),
		_matching_phase(phase, planted, run.ground_share),
		amount
	)


## Blends [param walking] at one phase with [param running] at another. Most of the time the
## character does only one of the two.
func _mix(
	walking: Curve, running: Curve, walk_phase: float, run_phase: float, amount: float
) -> float:
	if amount <= 0.0:
		return GaitStyle.read(walking, walk_phase)
	if amount >= 1.0:
		return GaitStyle.read(running, run_phase)
	return lerpf(GaitStyle.read(walking, walk_phase), GaitStyle.read(running, run_phase), amount)


func _matching_phase(phase: float, planted: float, ground_share: float) -> float:
	if phase <= planted:
		return phase / planted * ground_share
	return ground_share + (phase - planted) / (1.0 - planted) * (1.0 - ground_share)


## Returns the height of the hips compared to standing, in leg lengths.
func _hips_height(step_phase: float, running: float) -> float:
	var height: float = _mix(walk.hips_height, run.hips_height, step_phase, step_phase, running)
	return height * bounce_scale / 100.0


func _move_body(pose: Pose, memory: State, running: float, move: float) -> void:
	var step_phase: float = memory.travel * float(maxi(feet.size(), 1))
	var height: float = _hips_height(step_phase, running) * memory.leg_length
	pose.add_offset(hips_bone, Vector2(0.0, -height * move))
	var change: float = torso_scale * move * _vary(memory.travel, 1.3)
	pose.add_rotation(spine_bone, _torso_lean(step_phase, running) * change)
	pose.add_rotation(head_bone, -_torso_lean(step_phase - HEAD_DELAY, running) * change * 0.8)


func _torso_lean(step_phase: float, running: float) -> float:
	return deg_to_rad(_mix(walk.torso, run.torso, step_phase, step_phase, running))


func _move_arm(
	pose: Pose, memory: State, index: int, phase: float, running: float, move: float
) -> void:
	var swing: float = _mix(walk.shoulder, run.shoulder, phase, phase, running)
	swing *= arm_scale * _vary(memory.travel, float(index) * 2.1)
	pose.add_rotation(upper_arms[index], -deg_to_rad(swing) * move)
	var twist: float = lerpf(walk.chest_twist, run.chest_twist, running) / 100.0
	var carried: float = cos((phase + 0.03) * TAU) * twist * torso_scale * memory.leg_length
	pose.add_offset(upper_arms[index], Vector2(carried * move, 0.0))
	if index < forearms.size():
		var bend: float = _mix(walk.elbow, run.elbow, phase, phase, running)
		pose.add_rotation(forearms[index], -deg_to_rad(bend) * move)


## Returns a slowly wandering scale around 1 that never lines up with the steps.
func _vary(travel: float, offset: float) -> float:
	return 1.0 + variation * 0.5 * (sin(travel * 2.17 + offset) + sin(travel * 3.71 + offset * 1.7))


## A stopping character puts one foot down after the other instead of sliding both.
func _choose_first_to_stop(memory: State, context: MotionContext) -> void:
	if not context.input.on_floor or absf(context.rig_velocity.x) > STOP_SPEED:
		memory.first_to_stop = &""
	elif memory.first_to_stop.is_empty():
		var planted: float = lerpf(walk.ground_share, run.ground_share, context.run_amount)
		for index: int in feet.size():
			var phase: float = fposmod(memory.travel + float(index) / float(feet.size()), 1.0)
			if phase >= planted or memory.first_to_stop.is_empty():
				memory.first_to_stop = feet[index]


func _foot_amount(memory: State, context: MotionContext, foot: StringName) -> float:
	if memory.first_to_stop.is_empty():
		return context.move_amount
	if foot == memory.first_to_stop:
		return clampf(context.move_amount * 2.0 - 1.0, 0.0, 1.0)
	return clampf(context.move_amount * 2.0, 0.0, 1.0)


func _measure_legs(memory: State, context: MotionContext) -> void:
	var rest: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		context.bones_parent_first, null
	)
	for foot: StringName in feet:
		var foot_bone: BoneDefinition = context.rig.find_bone(foot)
		if foot_bone == null or foot_bone.is_root():
			continue
		var shin_bone: BoneDefinition = context.rig.find_bone(foot_bone.parent_name)
		if shin_bone == null or shin_bone.is_root():
			continue
		var leg: Leg = Leg.new()
		leg.thigh_bone = shin_bone.parent_name
		leg.thigh_length = shin_bone.rest_position.length()
		leg.shin_length = foot_bone.rest_position.length()
		leg.toe_length = foot_bone.tip.length()
		leg.rest_foot = rest[foot].origin
		var hip: Vector2 = rest[leg.thigh_bone].origin
		leg.hip_ahead = hip.x - leg.rest_foot.x
		leg.hip_height = leg.rest_foot.y - hip.y
		memory.leg_length = leg.thigh_length + leg.shin_length
		memory.legs[foot] = leg
