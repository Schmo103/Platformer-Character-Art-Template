@tool
class_name ActionLayer
extends MotionLayer
## Puts the [ActionClip] the character is playing on the body, over what the other layers do.
##
## Put it after the layers that walk, lean and swing the arms, and before [LegIKLayer],
## which bends the legs to the feet this layer places.

## How far a full turn of the pelvis carries each hip joint, in leg lengths.
const HIPS_SHIFT: float = 0.12
## Heights, in hundredths of a leg length, between which a lifted foot lets go of the stance
## and is placed from the body, so a kick reaches as far whatever weapon is held.
const LIFTED: Vector2 = Vector2(8.0, 36.0)

## How far the hips are lowered, in hundredths of a leg length, while a body that follows a
## slope goes from upright to all the way along it.
const LEANS_ON_SLOPE: Vector2 = Vector2(6.0, 45.0)
## How quickly the body takes on a new slope.
const SLOPE_SPEED: float = 16.0
## Height of the shoulders, from which a blow is aimed, in leg lengths.
const AIM_HEIGHT: float = 1.45
## Height of a foot, in hundredths of a leg length, at which a kick is fully aimed.
const KICK_HEIGHT: float = 90.0
## Share of the aim that is in a blow when it starts. The rest comes in until the strike.
const WOUND_UP_AIM: float = 0.25
## How long a guard takes to turn to the aim, in seconds.
const GUARD_AIM_TIME: float = 0.3
## Reach of an arm that guards straight up or down, so that it covers the head or the feet.
const STEEP_GUARD_REACH: float = 0.85
## Furthest an aimed arm turns down and back, and up and back, from straight down.
const AIMED_ARM_RANGE: Vector2 = Vector2(deg_to_rad(-75.0), deg_to_rad(200.0))


class State:
	extends RefCounted
	## The slope the body is on, a little behind the real one so that it never jolts.
	var slope: float = 0.0
	## For how many seconds the clip that is playing, or the ones before it, did not strike.
	var guard_time: float = 0.0
	## Follows the aim, so that a jerk of the mouse does not jerk the arms.
	var aim: SecondOrderFloat = SecondOrderFloat.new(4.0, 1.0, 0.0)


## Bone that carries the body.
@export var hips_bone: StringName = &"hips":
	set(value):
		hips_bone = value
		emit_changed()
## Bone of the torso.
@export var spine_bone: StringName = &"spine":
	set(value):
		spine_bone = value
		emit_changed()
## Bone of the head.
@export var head_bone: StringName = &"head":
	set(value):
		head_bone = value
		emit_changed()
## Forearm of the near arm, which holds the weapon.
@export var near_forearm: StringName = &"forearm_front":
	set(value):
		near_forearm = value
		emit_changed()
## Forearm of the far arm.
@export var far_forearm: StringName = &"forearm_back":
	set(value):
		far_forearm = value
		emit_changed()
## Foot of the near leg.
@export var near_foot: StringName = &"foot_front":
	set(value):
		near_foot = value
		emit_changed()
## Foot of the far leg.
@export var far_foot: StringName = &"foot_back":
	set(value):
		far_foot = value
		emit_changed()
## Bone the weapon is on. A child of the near forearm, placed in the palm.
@export var item_bone: StringName = &"held_item":
	set(value):
		item_bone = value
		emit_changed()

@export_group("Aim")
## Furthest a blow or a guard is turned up toward the look target.
@export_range(0.0, 90.0, 0.5, "radians_as_degrees") var max_aim_up: float = deg_to_rad(90.0):
	set(value):
		max_aim_up = value
		emit_changed()
## Furthest a blow or a guard is turned down in the air.
@export_range(0.0, 90.0, 0.5, "radians_as_degrees") var max_aim_down: float = deg_to_rad(90.0):
	set(value):
		max_aim_down = value
		emit_changed()
## Furthest a blow or a guard is turned down while standing, where the ground is in the way.
@export_range(0.0, 90.0, 0.5, "radians_as_degrees")
var max_aim_down_standing: float = deg_to_rad(45.0):
	set(value):
		max_aim_down_standing = value
		emit_changed()
## Furthest the torso bends along, however steep the aim is.
@export_range(0.0, 45.0, 0.5, "radians_as_degrees") var max_aim_bend: float = deg_to_rad(9.0):
	set(value):
		max_aim_bend = value
		emit_changed()
## Share of the aim the torso bends along with.
@export_range(0.0, 1.0, 0.01) var aim_torso: float = 0.2:
	set(value):
		aim_torso = value
		emit_changed()


func create_state() -> RefCounted:
	return State.new()


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var player: ActionPlayer = context.action
	var memory: State = state as State
	var slope: float = context.ground.slope_underfoot() if context.ground != null else 0.0
	memory.slope = lerp_angle(memory.slope, slope, 1.0 - exp(-SLOPE_SPEED * context.delta))
	var is_guarding: bool = player.clip != null and not player.clip.strikes()
	memory.guard_time = memory.guard_time + context.delta if is_guarding else 0.0
	var aim: float = _find_aim(context, memory.guard_time)
	aim = memory.aim.update(context.delta, aim)
	if player.clip == null:
		return
	pose.aim_turn = aim if player.clip.aim_share() > 0.0 else 0.0
	var leg_aim: float = pose.aim_turn if player.clip.aims_leg else 0.0
	pose.aim_turn -= leg_aim
	var amount: float = player.weight * weight
	if amount <= 0.0:
		return
	var legs: float = _legs_amount(player.clip, context) * amount
	_move_body(pose, context, amount, legs)
	if legs > 0.0:
		_move_foot(pose, context, near_foot, ActionFrame.NEAR_FOOT_X, legs, leg_aim)
		_move_foot(pose, context, far_foot, ActionFrame.FAR_FOOT_X, legs, leg_aim)
	_move_arm(pose, context, far_forearm, ActionFrame.FAR_ARM_ANGLE, amount)
	if player.clip.keeps_hold:
		if pose.held != null:
			# The far hand lets go of a long weapon if the clip needs it.
			var grip: float = player.frame.at(ActionFrame.FAR_HAND_ON_WEAPON)
			pose.held.far_hand *= lerpf(1.0, grip, amount)
	else:
		_move_arm(pose, context, near_forearm, ActionFrame.NEAR_ARM_ANGLE, amount)
		_move_weapon(pose, context, amount)
	if player.clip.follows_slope:
		var lowered: float = player.frame.at(ActionFrame.HIPS_X + 1)
		var low: float = smoothstep(LEANS_ON_SLOPE.x, LEANS_ON_SLOPE.y, lowered)
		pose.ground_tilt = memory.slope * low * amount * (1.0 - context.air_amount)
	pose.far_arm_in_front = player.clip.far_arm_in_front and amount > 0.5
	pose.spin = deg_to_rad(player.frame.at(ActionFrame.SPIN))
	if amount < 1.0:
		# Fading out of a full roll must not unwind it.
		pose.spin = wrapf(pose.spin, -PI, PI) * amount


## Returns how far the clip that is playing should be turned up or down right now. [param guard_time] is for how many seconds
## a guard has been up.
func _find_aim(context: MotionContext, guard_time: float) -> float:
	var eye: Vector2 = Vector2(0.0, -AIM_HEIGHT * context.leg_length)
	var lowest: float = lerpf(max_aim_down_standing, max_aim_down, context.air_amount)
	var aim: float = clampf(context.angle_to_target(eye), -max_aim_up, lowest)
	var clip: ActionClip = context.action.clip
	if clip == null:
		return 0.0
	if clip.strikes():
		var ready: float = smoothstep(0.0, clip.strike_from, context.action.time)
		aim *= lerpf(WOUND_UP_AIM, 1.0, ready)
	else:
		aim *= smoothstep(0.0, GUARD_AIM_TIME, guard_time)
	return aim * clip.aim_share()


func _legs_amount(clip: ActionClip, context: MotionContext) -> float:
	match clip.legs:
		ActionClip.Legs.ALWAYS:
			# Legs let go of a floor that is no longer there, as when sliding off a ledge.
			var is_led: bool = clip.leaves_ground() or clip.works_in_air
			return 1.0 if is_led else 1.0 - context.air_amount
		ActionClip.Legs.STANDING:
			return (1.0 - context.move_amount) * (1.0 - context.air_amount)
	return 0.0


func _move_body(pose: Pose, context: MotionContext, amount: float, legs: float) -> void:
	var frame: ActionFrame = context.action.frame
	var unit: float = context.leg_length / 100.0
	var hips: Vector2 = frame.pair(ActionFrame.HIPS_X) * unit
	pose.offsets[hips_bone] = pose.get_offset(hips_bone).lerp(hips, legs)

	# Keep the torso level in its own right, whatever the layers before did.
	var torso: float = deg_to_rad(frame.at(ActionFrame.TORSO))
	var bent: float = torso + clampf(pose.aim_turn * aim_torso, -max_aim_bend, max_aim_bend)
	pose.rotations[spine_bone] = lerpf(pose.get_rotation(spine_bone), bent, amount)
	var head: float = deg_to_rad(frame.at(ActionFrame.HEAD)) - torso
	pose.rotations[head_bone] = lerpf(pose.get_rotation(head_bone), head, amount)

	var chest: float = frame.at(ActionFrame.CHEST_TURN)
	var pelvis: float = frame.at(ActionFrame.HIPS_TURN) * HIPS_SHIFT * context.leg_length
	for forearm: StringName in [near_forearm, far_forearm]:
		var joint: StringName = _parent_of(context, forearm)
		var shift: float = WeaponHoldLayer.shoulder_shift(context, joint, chest)
		_shift(pose, context, forearm, shift, amount)
		chest = -chest
	var near_shin: BoneDefinition = context.rig.find_bone(_parent_of(context, near_foot))
	var far_shin: BoneDefinition = context.rig.find_bone(_parent_of(context, far_foot))
	if near_shin != null and far_shin != null:
		_shift(pose, context, near_shin.name, pelvis, legs)
		_shift(pose, context, far_shin.name, -pelvis, legs)
	var rest_hips: BoneDefinition = context.rig.find_bone(hips_bone)
	if rest_hips != null:
		# Around the belly, which is the middle of a tucked body.
		pose.spin_center = (
			rest_hips.rest_position + pose.get_offset(hips_bone) + Vector2(0.0, -16.0 * unit)
		)


## Carries the joint that [param lower_bone]'s parent turns on sideways by [param shift].
func _shift(
	pose: Pose, context: MotionContext, lower_bone: StringName, shift: float, amount: float
) -> void:
	var joint: StringName = _parent_of(context, lower_bone)
	if not joint.is_empty():
		pose.offsets[joint] = pose.get_offset(joint).lerp(Vector2(shift, 0.0), amount)


func _parent_of(context: MotionContext, bone_name: StringName) -> StringName:
	var bone: BoneDefinition = context.rig.find_bone(bone_name)
	return bone.parent_name if bone != null else &""


func _move_foot(
	pose: Pose, context: MotionContext, foot: StringName, channel: int, amount: float, aim: float
) -> void:
	if not pose.foot_targets.has(foot) or not pose.standing_feet.has(foot):
		return
	var place: Vector2 = context.action.frame.pair(channel) - context.action.moved
	var lifted: float = smoothstep(LIFTED.x, LIFTED.y, -place.y)
	var pitch: float = deg_to_rad(context.action.frame.at(channel + 2))
	if aim != 0.0:
		# A kick is aimed around the hip, a leg length above the ground, the more the higher the
		# foot is.
		var hip: Vector2 = Vector2(0.0, -100.0)
		var turn: float = aim * smoothstep(0.0, KICK_HEIGHT, -place.y)
		place = hip + (place - hip).rotated(turn)
		pitch += turn
	place *= context.leg_length / 100.0
	var target: Pose.FootTarget = pose.foot_targets[foot]
	var stance: Vector2 = pose.standing_feet[foot]
	stance = stance.lerp(pose.rest_feet.get(foot, stance), lifted)
	var spot: Vector2 = stance + Vector2(place.x, 0.0)
	target.ground_point = target.ground_point.lerp(spot, amount)
	target.lift = lerpf(target.lift, -place.y, amount)
	target.pitch = lerpf(target.pitch, pitch, amount)


func _move_arm(
	pose: Pose, context: MotionContext, forearm: StringName, channel: int, amount: float
) -> void:
	var item: BoneDefinition = context.rig.find_bone(item_bone)
	var grip: Vector2 = Vector2.ZERO
	if forearm == near_forearm and item != null:
		grip = item.rest_position
	var arm: ArmSolver.Arm = ArmSolver.read(context, pose, forearm, grip)
	if arm == null:
		return
	var frame: ActionFrame = context.action.frame
	var now: Vector2 = arm.polar()
	var target: Vector2 = Vector2.ZERO
	if context.action.clip.handholds:
		var hold: int = ActionFrame.NEAR_HANDHOLD_X
		if channel == ActionFrame.FAR_ARM_ANGLE:
			hold = ActionFrame.FAR_HANDHOLD_X
		var place: Vector2 = frame.pair(hold) - context.action.moved
		place *= context.leg_length / 100.0
		if amount >= 1.0:
			ArmSolver.reach(context, pose, arm, place)
			return
		arm.hand = place
		target = arm.polar()
	else:
		target = frame.pair(channel)
		target = Vector2(deg_to_rad(target.x), clampf(target.y / 100.0, 0.25, 1.0))
		target = _aim_arm(target, pose.aim_turn, context, forearm == far_forearm)
	now = now.lerp(target, amount)
	ArmSolver.reach(context, pose, arm, arm.point_at(now.x, now.y))


## Turns the place of a hand, as angle and reach, by [param turn]. An arm that carries a shield
## keeps it up in front while the other one strikes.
func _aim_arm(place: Vector2, turn: float, context: MotionContext, is_far: bool) -> Vector2:
	var clip: ActionClip = context.action.clip
	if turn == 0.0 or (is_far and context.shield != null and not clip.moves_shield):
		return place
	var lowest: float = minf(place.x, AIMED_ARM_RANGE.x)
	var highest: float = maxf(place.x, AIMED_ARM_RANGE.y)
	var reach: float = place.y
	if not clip.strikes():
		reach = lerpf(reach, maxf(reach, STEEP_GUARD_REACH), sin(turn) * sin(turn))
	return Vector2(clampf(place.x - turn, lowest, highest), reach)


func _move_weapon(pose: Pose, context: MotionContext, amount: float) -> void:
	if context.rig.find_bone(item_bone) == null:
		return
	var frame: ActionFrame = context.action.frame
	var unit: float = context.leg_length / 100.0
	if pose.held == null:
		pose.held = Pose.HeldPose.new()
	var held: Pose.HeldPose = pose.held
	var angle: float = deg_to_rad(frame.at(ActionFrame.WEAPON_ANGLE))
	if context.action.is_leaving():
		# Going back to the stance must not unwind the turns the weapon has made.
		held.angle += roundf((angle - held.angle) / TAU) * TAU
	angle -= pose.aim_turn
	held.angle = lerpf(held.angle, angle, amount)
	held.roll = lerpf(held.roll, deg_to_rad(frame.at(ActionFrame.WEAPON_ROLL)), amount)
	held.tilt = lerpf(held.tilt, deg_to_rad(frame.at(ActionFrame.WEAPON_TILT)), amount)
	held.slide = lerpf(held.slide, frame.at(ActionFrame.WEAPON_SLIDE) * unit, amount)
	held.far_hand = lerpf(held.far_hand, frame.at(ActionFrame.FAR_HAND_ON_WEAPON), amount)
	held.far_grip = lerpf(held.far_grip, frame.at(ActionFrame.FAR_GRIP) * unit, amount)
	held.stowed = amount if context.action.clip.stows_weapon else 0.0
	held.firmness = amount
