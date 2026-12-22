@tool
class_name WeaponHoldLayer
extends MotionLayer
## Holds the character's weapon the way its [WeaponStyle] says: ready while standing, and
## carried so that it does not get in the way while walking, running or jumping.
##
## Put it after the layers that swing the arms and before [ActionLayer].

## Reach below which an elbow would fold flat.
const SHORTEST_REACH: float = 0.3
## Share of the walk or run speed from which its hold is fully on.
const FULL_HOLD: float = 0.55
## How far a full turn of the chest carries a shoulder over the chest, in leg lengths.
const CHEST_SHIFT: float = 0.2
## Share of that for the other shoulder, which goes back. The chest is already seen almost
## as wide as it is, so a shoulder that goes further out comes off the body.
const CHEST_WIDENING: float = 0.2

## Forearm of the hand that holds the weapon.
@export var near_forearm: StringName = &"forearm_front":
	set(value):
		near_forearm = value
		emit_changed()

## Bone the weapon is on. A child of the forearm, placed in the palm.
@export var item_bone: StringName = &"held_item":
	set(value):
		item_bone = value
		emit_changed()

## Forearm of the other hand.
@export var far_forearm: StringName = &"forearm_back":
	set(value):
		far_forearm = value
		emit_changed()

## Bone that leans.
@export var spine_bone: StringName = &"spine":
	set(value):
		spine_bone = value
		emit_changed()

## Bone that stays level while the torso leans.
@export var head_bone: StringName = &"head":
	set(value):
		head_bone = value
		emit_changed()

## Bone that sinks when crouching.
@export var hips_bone: StringName = &"hips":
	set(value):
		hips_bone = value
		emit_changed()


func apply(pose: Pose, context: MotionContext, _state: RefCounted) -> void:
	var style: WeaponStyle = context.weapon
	if style == null or style.idle == null or weight <= 0.0:
		return
	var walk: WeaponHold = style.walk if style.walk != null else style.idle
	var run: WeaponHold = style.run if style.run != null else walk
	var air: WeaponHold = style.air if style.air != null else run
	var holds: Array[WeaponHold] = [style.idle, walk, run, air]
	var shares: PackedFloat32Array = get_shares(context)
	_stand(pose, context, holds, shares)
	_hold(pose, context, holds, shares)


## Returns how much each hold counts right now: standing, walking, running and in the air.
static func get_shares(context: MotionContext) -> PackedFloat32Array:
	var ground: float = 1.0 - context.air_amount
	# A slow walk is still a walk: a weapon carried halfway between two holds would be in the
	# way of the face.
	var move: float = smoothstep(0.05, FULL_HOLD, context.move_amount)
	var run: float = smoothstep(0.1, FULL_HOLD, context.run_amount) * move
	return PackedFloat32Array(
		[(1.0 - move) * ground, (move - run) * ground, run * ground, context.air_amount]
	)


func _mix(holds: Array[WeaponHold], shares: PackedFloat32Array, field: StringName) -> float:
	var sum: float = 0.0
	for index: int in holds.size():
		if shares[index] != 0.0:
			sum += float(holds[index].get(field)) * shares[index]
	return sum


## Puts the body in the stance.
func _stand(
	pose: Pose, context: MotionContext, holds: Array[WeaponHold], shares: PackedFloat32Array
) -> void:
	var unit: float = context.leg_length / 100.0
	var standing: float = shares[0] * weight
	pose.add_offset(hips_bone, Vector2(0.0, holds[0].crouch * unit * standing))
	for foot: StringName in pose.standing_feet:
		var side: float = signf(pose.standing_feet[foot].x)
		var apart: Vector2 = Vector2(side * holds[0].stance * 0.5 * unit, 0.0)
		pose.standing_feet[foot] += apart * weight
		if pose.foot_targets.has(foot):
			pose.foot_targets[foot].ground_point += apart * standing
	var lean: float = deg_to_rad(_mix(holds, shares, &"torso")) * weight
	pose.add_rotation(spine_bone, lean)
	pose.add_rotation(head_bone, -lean)
	var turn: float = _mix(holds, shares, &"chest_turn")
	for forearm: StringName in [near_forearm, far_forearm]:
		var bone: BoneDefinition = context.rig.find_bone(forearm)
		if bone != null:
			var shift: float = shoulder_shift(context, bone.parent_name, turn)
			pose.add_offset(bone.parent_name, Vector2(shift * weight, 0.0))
			turn = -turn


## Returns how far the shoulder of [param upper_arm] moves toward the front when the chest
## turns it that way by [param turn], from -1 to 1. In character pixels.
static func shoulder_shift(context: MotionContext, upper_arm: StringName, turn: float) -> float:
	var shift: float = turn * CHEST_SHIFT * context.leg_length
	var bone: BoneDefinition = context.rig.find_bone(upper_arm)
	if bone != null and signf(bone.rest_position.x) == signf(turn):
		shift *= CHEST_WIDENING
	return shift


func _hold(
	pose: Pose, context: MotionContext, holds: Array[WeaponHold], shares: PackedFloat32Array
) -> void:
	var item: BoneDefinition = context.rig.find_bone(item_bone)
	var grip: Vector2 = item.rest_position if item != null else Vector2.ZERO
	var arm: ArmSolver.Arm = ArmSolver.read(context, pose, near_forearm, grip)
	if arm == null:
		return
	var rest: Vector2 = ArmSolver.read(context, null, near_forearm, grip).polar()
	var now: Vector2 = arm.polar()
	var target: Vector2 = Vector2.ZERO
	for index: int in holds.size():
		var hold: Vector2 = Vector2(deg_to_rad(holds[index].arm.x), holds[index].arm.y / 100.0)
		target += (hold + (now - rest) * holds[index].arm_swing) * shares[index]
	target.y = clampf(target.y, SHORTEST_REACH, 1.0)
	target = now.lerp(target, weight)
	ArmSolver.reach(context, pose, arm, arm.point_at(target.x, target.y))

	var held: Pose.HeldPose = Pose.HeldPose.new()
	var unit: float = context.leg_length / 100.0
	held.angle = deg_to_rad(_mix(holds, shares, &"weapon_angle"))
	held.roll = deg_to_rad(_mix(holds, shares, &"weapon_roll"))
	held.slide = _mix(holds, shares, &"weapon_slide") * unit
	held.far_hand = _mix(holds, shares, &"far_hand_on_weapon") * weight
	held.far_grip = _mix(holds, shares, &"far_grip") * unit
	# The weapon keeps some of the swing of the arm that carries it.
	held.angle += (now.x - rest.x) * _mix(holds, shares, &"arm_swing") * 0.6
	pose.held = held
