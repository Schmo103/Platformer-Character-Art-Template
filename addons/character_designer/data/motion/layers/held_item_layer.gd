@tool
class_name HeldItemLayer
extends MotionLayer
## Swings an item held in the hand, such as a sword, staff or lantern.
##
## The item hangs from its own bone, a child of the hand's bone placed at the grip. It keeps
## its own carry angle as the arm swings, instead of pointing wherever the forearm points,
## and its tip trails behind with a spring when the body moves, starts, stops, jumps or
## lands, so it reads as a separate object with weight. Its tip is kept off the ground.
##
## Angles are measured from straight down, positive toward the way the character faces.


class State:
	extends RefCounted
	var tip: SecondOrderVector2
	## Rest rotation of the hand's bone in rig space, to measure how far the arm swings.
	var rest_hand_rotation: float = 0.0


## The item's bone. Its tip is the item's far end, such as a sword's point.
@export var bone: StringName = &"held_item":
	set(value):
		bone = value
		emit_changed()

## Carry angle when standing.
@export_range(-180.0, 180.0, 0.5, "radians_as_degrees") var idle_angle: float = deg_to_rad(50.0):
	set(value):
		idle_angle = value
		emit_changed()

## Carry angle when walking.
@export_range(-180.0, 180.0, 0.5, "radians_as_degrees") var walk_angle: float = deg_to_rad(30.0):
	set(value):
		walk_angle = value
		emit_changed()

## Carry angle when running. Negative trails the item behind.
@export_range(-180.0, 180.0, 0.5, "radians_as_degrees") var run_angle: float = deg_to_rad(-55.0):
	set(value):
		run_angle = value
		emit_changed()

## Carry angle in the air.
@export_range(-180.0, 180.0, 0.5, "radians_as_degrees") var air_angle: float = deg_to_rad(-80.0):
	set(value):
		air_angle = value
		emit_changed()

## Share of the arm's swing the item turns with, from 0 (keeps its angle like a held
## pendulum) to 1 (fixed to the forearm).
@export_range(0.0, 1.0, 0.01) var follow_arm: float = 0.3:
	set(value):
		follow_arm = value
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

## If the tip ends up this far, in world pixels, from where it should be (after a
## teleport), it snaps back instead of swinging.
@export_range(10.0, 2000.0, 1.0, "suffix:px") var snap_distance: float = 300.0:
	set(value):
		snap_distance = value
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
	var transforms: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		context.bones_parent_first, pose
	)
	var hand: Transform2D = transforms.get(item.parent_name, Transform2D.IDENTITY)
	if memory.tip == null:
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
	var aim: Vector2 = keep_off_ground(direction_at(carry), grip, length, ground_clearance)
	var target: Vector2 = context.rig_to_world * (grip + aim * length)

	if memory.tip == null:
		memory.tip = SecondOrderVector2.new(frequency, damping, 0.0, target)
	memory.tip.configure(frequency, damping, 0.0)
	if memory.tip.value.distance_to(target) > snap_distance:
		memory.tip.reset(target)
	var swung: Vector2 = (
		context.rig_to_world.affine_inverse() * memory.tip.update(context.delta, target)
	)
	var direction: Vector2 = keep_off_ground(
		(swung - grip).normalized(), grip, length, ground_clearance
	)
	RigKinematics.aim_bone(context.bones_parent_first, pose, bone, item.tip, direction, PI, weight)
