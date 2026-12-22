@tool
class_name HeldItemLayer
extends MotionLayer
## Points an item held in the hand, such as a sword, axe, staff or lantern.
##
## The item hangs from its own bone, a child of the hand's bone placed at the grip. It keeps
## its own carry angle, turning only partly with the arm, instead of pointing wherever the
## forearm points. Its weight shows when the body starts, stops, jumps or lands: the tip is
## thrown the other way and springs back. Its tip is kept off the ground.
##
## When a [WeaponHoldLayer] or [ActionLayer] says how the weapon is held, that is followed
## instead of the carry angles here, and the far hand is put on the weapon if it helps hold it.
##
## Angles are measured from straight down, positive toward the way the character faces.

## Most turning speed one frame can add, in radians per second.
const MAX_THROW: float = 4.0
## Share of its width an item keeps when seen edge-on.
const THINNEST: float = 0.18


class State:
	extends RefCounted
	## Follows the carry angle.
	var swing: SecondOrderFloat
	## The body's speed last frame, facing right, to find how hard it is being moved.
	var previous_velocity: Vector2 = Vector2.ZERO
	## Rest rotation of the hand's bone in rig space, to measure how far the arm swings.
	var rest_hand_rotation: float = 0.0


## The item's bone. Its tip is the item's far end, such as a sword's point.
@export var bone: StringName = &"held_item":
	set(value):
		bone = value
		emit_changed()

## Carry angle when standing.
@export_range(-180.0, 180.0, 0.5, "radians_as_degrees") var idle_angle: float = deg_to_rad(60.0):
	set(value):
		idle_angle = value
		emit_changed()

## Carry angle when walking.
@export_range(-180.0, 180.0, 0.5, "radians_as_degrees") var walk_angle: float = deg_to_rad(36.0):
	set(value):
		walk_angle = value
		emit_changed()

## Carry angle when running. Above 90 the tip points up, below 0 it trails behind.
@export_range(-180.0, 180.0, 0.5, "radians_as_degrees") var run_angle: float = deg_to_rad(108.0):
	set(value):
		run_angle = value
		emit_changed()

## Carry angle in the air.
@export_range(-180.0, 180.0, 0.5, "radians_as_degrees") var air_angle: float = deg_to_rad(115.0):
	set(value):
		air_angle = value
		emit_changed()

## How much less the holding arm swings while running, from 0 (swings like the other arm)
## to 1 (held still). A loaded arm stays close to the body.
@export_range(0.0, 1.0, 0.01) var steady_arm: float = 0.4:
	set(value):
		steady_arm = value
		emit_changed()

## Share of the arm's swing the item turns with, from 0 (keeps its angle like a held
## pendulum) to 1 (fixed to the forearm).
@export_range(0.0, 1.0, 0.01) var follow_arm: float = 0.5:
	set(value):
		follow_arm = value
		emit_changed()

## How strongly starts, stops, jumps and landings throw the tip. 0 feels weightless.
@export_range(0.0, 2.0, 0.01) var weight_feel: float = 0.4:
	set(value):
		weight_feel = value
		emit_changed()

## How fast the tip catches up, in cycles per second.
@export_range(0.1, 12.0, 0.05) var frequency: float = 2.2:
	set(value):
		frequency = value
		emit_changed()

## Below 1 sways back and forth, 1 settles smoothly, above 1 is sluggish.
@export_range(0.0, 2.0, 0.01) var damping: float = 0.55:
	set(value):
		damping = value
		emit_changed()

## Closest the tip may come to the feet's level, in character pixels.
@export_range(0.0, 50.0, 0.5, "suffix:px") var ground_clearance: float = 5.0:
	set(value):
		ground_clearance = value
		emit_changed()

## Bone the item rests on when it is put away.
@export var back_bone: StringName = &"spine":
	set(value):
		back_bone = value
		emit_changed()

## Forearm of the other hand, which helps hold long and heavy weapons.
@export var far_forearm: StringName = &"forearm_back":
	set(value):
		far_forearm = value
		emit_changed()


func create_state() -> RefCounted:
	return State.new()


## Returns the direction, in rig space, of an item at [param angle] from straight down
## toward the front.
static func direction_at(angle: float) -> Vector2:
	return Vector2(sin(angle), cos(angle))


## Returns [param direction] turned away from the ground as little as needed for an item
## of [param length] held at [param grip] to keep its tip at least [param clearance] above
## the feet's level (rig y 0). It turns toward the side the item already leans to.
static func keep_off_ground(
	direction: Vector2, grip: Vector2, length: float, clearance: float
) -> Vector2:
	if length <= 0.0:
		return direction
	var lowest: float = clampf((-clearance - grip.y) / length, -1.0, 1.0)
	if direction.y <= lowest:
		return direction
	var side: float = 1.0 if direction.x >= 0.0 else -1.0
	return Vector2(side * sqrt(1.0 - lowest * lowest), lowest)


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var memory: State = state as State
	var item: BoneDefinition = context.rig.find_bone(bone)
	if item == null or item.tip.length() < 0.001:
		return
	if pose.held != null:
		_follow_hold(pose, context, memory, item)
		return
	_hold_arm_steady(pose, context, item.parent_name)
	var transforms: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		context.bones_parent_first, pose
	)
	var hand: Transform2D = transforms.get(item.parent_name, Transform2D.IDENTITY)
	if memory.swing == null:
		var rest: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
			context.bones_parent_first, null
		)
		memory.rest_hand_rotation = rest.get(item.parent_name, Transform2D.IDENTITY).get_rotation()
	var grip: Vector2 = transforms[bone].origin
	var length: float = item.tip.length()

	var arm_swing: float = angle_difference(memory.rest_hand_rotation, hand.get_rotation())
	# The tip faces down when the angle is 0, so a clockwise swing moves it backward.
	var carry: float = lerpf(idle_angle, walk_angle, context.move_amount)
	carry = lerpf(carry, run_angle, context.run_amount)
	carry = lerpf(carry, air_angle, context.air_amount)
	carry -= arm_swing * follow_arm
	if memory.swing == null:
		memory.swing = SecondOrderFloat.new(frequency, damping, 0.0, carry)
	memory.swing.configure(frequency, damping, 0.0)
	memory.swing.kick(_throw(memory, context, length))
	var angle: float = memory.swing.update(context.delta, carry)
	var direction: Vector2 = keep_off_ground(direction_at(angle), grip, length, ground_clearance)
	RigKinematics.aim_bone(context.bones_parent_first, pose, bone, item.tip, direction, PI, weight)


## Points the item the way [member Pose.held] says, with its weight on top, and puts the far
## hand on it.
func _follow_hold(pose: Pose, context: MotionContext, memory: State, item: BoneDefinition) -> void:
	var held: Pose.HeldPose = pose.held
	var carries_shield: bool = context.shield != null
	if carries_shield:
		held.far_hand = 0.0
	var heft: float = context.weapon.heft if context.weapon != null else 1.0
	if memory.swing == null:
		memory.swing = SecondOrderFloat.new(frequency, damping, 0.0, held.angle)
	# A clip can leave the weapon a whole turn further around.
	memory.swing.value += roundf((held.angle - memory.swing.value) / TAU) * TAU
	memory.swing.configure(frequency * 1.6 / sqrt(heft), lerpf(0.8, damping, weight_feel), 0.0)
	var length: float = item.tip.length()
	memory.swing.kick(_throw(memory, context, length) * (1.0 - held.firmness))
	var swung: float = memory.swing.update(context.delta, held.angle)
	var angle: float = lerpf(swung, held.angle, held.firmness)
	if held.firmness >= 1.0:
		memory.swing = SecondOrderFloat.new(frequency, damping, 0.0, held.angle)

	var bones: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		context.bones_parent_first, pose
	)
	var grip: Vector2 = bones[bone].origin
	if held.stowed > 0.0 and context.weapon != null and bones.has(back_bone):
		var place: Vector2 = context.weapon.stowed_place * context.leg_length / 100.0
		grip = grip.lerp(bones[back_bone] * place, held.stowed)
		var on_back: float = (
			deg_to_rad(context.weapon.stowed_angle) - bones[back_bone].get_rotation()
		)
		angle = lerpf(angle, on_back, held.stowed)
	var clearance: float = lerpf(ground_clearance, 0.0, held.firmness)
	if context.ground != null:
		# The weapon of a clip is kept out of the real ground later on, by [BodyGround].
		clearance = lerpf(ground_clearance, -length, held.firmness)
	var direction: Vector2 = direction_at(angle)
	if context.air_amount < 0.5 and is_zero_approx(pose.spin):
		direction = keep_off_ground(direction, grip, length + held.slide, clearance)
	RigKinematics.aim_bone(context.bones_parent_first, pose, bone, item.tip, direction, PI, weight)
	var hand: Transform2D = bones[item.parent_name]
	var moved: Vector2 = grip - bones[bone].origin + direction * held.slide * (1.0 - held.stowed)
	pose.add_offset(bone, hand.basis_xform_inv(moved))
	pose.multiply_scale(bone, _seen_scale(item, held))

	if held.far_hand > 0.0:
		var arm: ArmSolver.Arm = ArmSolver.read(context, pose, far_forearm)
		if arm != null:
			var far: Vector2 = grip + direction * held.far_grip * cos(held.tilt)
			# A hand on its way to the weapon goes around the shoulder, not through it.
			var from: Vector2 = arm.polar()
			arm.hand = far
			from = from.lerp(arm.polar(), held.far_hand)
			ArmSolver.reach(context, pose, arm, arm.point_at(from.x, from.y))
		pose.far_arm_in_front = pose.far_arm_in_front or held.far_hand > 0.5
	if not carries_shield:
		ArmSolver.settle_elbow(context, pose, far_forearm, held.far_hand > 0.5)


## Returns the scale that shows the item rolled around its length and pointing partly at
## the viewer.
func _seen_scale(item: BoneDefinition, held: Pose.HeldPose) -> Vector2:
	var across: float = cos(held.roll)
	if absf(across) < THINNEST:
		across = THINNEST if across >= 0.0 else -THINNEST
	var along: float = maxf(cos(held.tilt), THINNEST)
	var is_upright: bool = absf(item.tip.y) >= absf(item.tip.x)
	return Vector2(across, along) if is_upright else Vector2(along, across)


## Calms the swing of the arm whose forearm is [param forearm].
func _hold_arm_steady(pose: Pose, context: MotionContext, forearm: StringName) -> void:
	var hand: BoneDefinition = context.rig.find_bone(forearm)
	if hand == null or hand.is_root():
		return
	var calm: float = steady_arm * context.run_amount * (1.0 - context.air_amount) * weight
	pose.add_rotation(hand.parent_name, -pose.get_rotation(hand.parent_name) * calm)


## Returns the turning speed the item gets from the body's change of speed this frame:
## a tip left behind when the body starts, carried on when it stops.
func _throw(memory: State, context: MotionContext, length: float) -> float:
	var velocity: Vector2 = context.rig_velocity * Vector2(context.facing, 1.0)
	var change: Vector2 = velocity - memory.previous_velocity
	memory.previous_velocity = velocity
	change.x *= context.facing
	var turning_way: Vector2 = Vector2(cos(memory.swing.value), -sin(memory.swing.value))
	return clampf(-change.dot(turning_way) / length * weight_feel, -MAX_THROW, MAX_THROW)
