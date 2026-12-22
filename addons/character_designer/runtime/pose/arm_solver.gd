class_name ArmSolver
extends RefCounted
## Bends an arm so its hand reaches a point.
##
## Arms are named by their forearm bone; the forearm's parent is the upper arm. An arm's
## place is described by its angle from straight down toward the front, in radians, and its
## reach, where 1 is a straight arm.

## Where on the forearm the palm is, compared to the forearm's tip.
const PALM: float = 1.2
## Furthest an arm swings down and back.
const FURTHEST_BACK: float = deg_to_rad(-120.0)
## How soon the elbow of a helping arm is fully on the low side as the arm leaves the
## vertical.
const LOW_SHARPNESS: float = 2.5
## A hand nearer to its shoulder than this, in character pixels, hides how the arm folds.
const CLOSE: float = 10.0
## Seconds an elbow takes to turn over.
const TURN_TIME: float = 0.2


## One arm in rig space.
class Arm:
	extends RefCounted
	var upper: StringName
	var fore: StringName
	var shoulder: Vector2
	var elbow: Vector2
	var hand: Vector2
	## The hand in the forearm's own space.
	var palm: Vector2
	var upper_length: float
	var fore_length: float

	func length() -> float:
		return upper_length + fore_length

	## Returns the arm's angle (x) and reach (y). The angle starts at [constant FURTHEST_BACK],
	## so that blending between two angles raises an arm in front of the body, never behind it.
	func polar() -> Vector2:
		var to_hand: Vector2 = hand - shoulder
		var angle: float = wrapf(atan2(to_hand.x, to_hand.y), FURTHEST_BACK, FURTHEST_BACK + TAU)
		return Vector2(angle, to_hand.length() / length())

	## Returns the point at [param angle] and [param reach].
	func point_at(angle: float, reach: float) -> Vector2:
		return shoulder + Vector2(sin(angle), cos(angle)) * reach * length()


## Returns the arm of [param forearm] as it is in [param pose], or null if the rig has no
## such arm. The hand is at [param grip] on the forearm, or at the palm if that is zero.
static func read(
	context: MotionContext, pose: Pose, forearm: StringName, grip: Vector2 = Vector2.ZERO
) -> Arm:
	var fore: BoneDefinition = context.rig.find_bone(forearm)
	if fore == null or fore.is_root():
		return null
	var bones: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		context.bones_parent_first, pose
	)
	var arm: Arm = Arm.new()
	arm.fore = forearm
	arm.upper = fore.parent_name
	arm.palm = grip if grip != Vector2.ZERO else fore.tip * PALM
	arm.shoulder = bones[arm.upper].origin
	arm.elbow = bones[forearm].origin
	arm.hand = bones[forearm] * arm.palm
	arm.upper_length = fore.rest_position.length()
	arm.fore_length = arm.palm.length()
	return arm


## Moves the hand of [param arm] to [param target]. The elbow bends the way elbows do.
static func reach(context: MotionContext, pose: Pose, arm: Arm, target: Vector2) -> void:
	var to_target: Vector2 = target - arm.shoulder
	var longest: float = arm.length() * 0.995
	if to_target.length() > longest:
		to_target = to_target.normalized() * longest
	var angle: float = atan2(to_target.x, to_target.y)
	var elbow_side: Vector2 = Vector2(-cos(angle), sin(angle))
	var elbow: Vector2 = TwoBoneIK.solve_joint(
		arm.shoulder, arm.shoulder + to_target, arm.upper_length, arm.fore_length, elbow_side
	)
	var fore: BoneDefinition = context.rig.find_bone(arm.fore)
	RigKinematics.aim_bone(
		context.bones_parent_first,
		pose,
		arm.upper,
		fore.rest_position,
		elbow - arm.shoulder,
		PI,
		1.0
	)
	RigKinematics.aim_bone(
		context.bones_parent_first,
		pose,
		arm.fore,
		arm.palm,
		arm.shoulder + to_target - elbow,
		PI,
		1.0
	)


## Moves the elbow of the arm of [param forearm] smoothly from where it was last frame. It
## hangs low while the arm helps hold something ([param helping]) and else bends the usual
## way. The hand stays where it is.
##
## With the hand in one place, a real elbow can still swing around the line from shoulder to
## hand. Seen from the side it moves between the two ways of bending through a pose where it
## points at the viewer and the arm looks shorter. This keeps the elbow from jumping from
## one side to the other when a hand passes close to the shoulder.
static func settle_elbow(
	context: MotionContext, pose: Pose, forearm: StringName, helping: bool
) -> void:
	var arm: Arm = read(context, pose, forearm)
	if arm == null:
		return
	var to_hand: Vector2 = arm.hand - arm.shoulder
	if to_hand.length() < 0.01:
		to_hand = Vector2(0.0, 0.01)
	var along: Vector2 = to_hand.normalized()
	var distance: float = to_hand.length()
	var upper_square: float = arm.upper_length * arm.upper_length
	var uneven: float = upper_square - arm.fore_length * arm.fore_length
	# Close to the shoulder the exact spot would shoot from one end of the arm to the other.
	var middle: float = distance / 2.0 + uneven / (2.0 * maxf(distance, CLOSE))
	var bend: Vector2 = Vector2(-along.y, along.x)
	bend *= sqrt(maxf(upper_square - middle * middle, 0.0))
	# 1 is the way elbows bend by themselves, -1 the other way and 0 toward the viewer.
	var wanted: float = 1.0
	if helping:
		wanted = clampf(along.x * LOW_SHARPNESS, -1.0, 1.0)
	var side: float = wanted
	if context.elbows.has(forearm) and bend.length() > 0.01:
		var before: Vector2 = context.elbows[forearm]
		side = clampf(before.dot(bend) / bend.length_squared(), -1.0, 1.0)
		side = move_toward(side, wanted, 2.0 * context.delta / TURN_TIME)
	var elbow: Vector2 = arm.shoulder + along * middle + bend * side
	context.elbows[forearm] = elbow - arm.shoulder
	if side >= 1.0 and distance > CLOSE:
		return

	var rest_elbow: Vector2 = context.rig.find_bone(forearm).rest_position
	RigKinematics.aim_bone(
		context.bones_parent_first, pose, arm.upper, rest_elbow, elbow - arm.shoulder, PI, 1.0
	)
	var seen_length: float = elbow.distance_to(arm.shoulder)
	pose.add_offset(forearm, rest_elbow * (seen_length / arm.upper_length - 1.0))
	RigKinematics.aim_bone(
		context.bones_parent_first, pose, forearm, arm.palm, arm.hand - elbow, PI, 1.0
	)
	pose.multiply_scale(forearm, Vector2(1.0, arm.hand.distance_to(elbow) / arm.fore_length))
