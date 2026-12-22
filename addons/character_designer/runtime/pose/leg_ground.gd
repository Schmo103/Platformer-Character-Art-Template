class_name LegGround
extends RefCounted
## Bends one leg out of the ground, for bodies that kneel, roll or lie down.
##
## The ankle is lifted straight up as far as it was in the ground, and the knee bends the way
## a knee does to let it. That changes little by little while the body moves, so the leg
## never flips from one side of the hip to the other. What it adds to the pose is also held
## to a top speed, for the moments when a knee hits the ground.

## Fastest this turns a bone away from the pose, in radians per second.
const FASTEST_TURN: float = deg_to_rad(1000.0)
## Closest the ankle comes to the hip joint, in leg lengths.
const FOLDED_LEG: float = 0.36
## Tries of raising a knee, each of this angle.
const KNEE_STEPS: int = 14
const KNEE_STEP: float = deg_to_rad(6.0)
## Tries of raising an ankle until the toes are out of the ground.
const TOE_STEPS: int = 3
## How quickly the ankle comes up for the toes.
const LIFT_SPEED: float = 22.0

## Thigh, shin and foot.
var _bones: Array[StringName] = []
var _thigh: StringName
var _shin: StringName
var _foot: StringName
var _toes: Vector2
## Room below the knee, the ankle and the toes.
var _knee_room: float = 0.0
var _ankle_room: float = 0.0
var _toe_room: float = 0.0
## How far each bone was turned away from the pose last frame.
var _turns: Vector3 = Vector3.ZERO
## How far the ankle is up on its toes.
var _lift: float = 0.0


## [param rooms] is how high the knee, ankle and toes stay above the ground.
func _init(bones: Array[StringName], toes: Vector2, rooms: Vector3) -> void:
	_bones = bones
	_thigh = bones[0]
	_shin = bones[1]
	_foot = bones[2]
	_toes = toes
	_knee_room = rooms.x
	_ankle_room = rooms.y
	_toe_room = rooms.z


## Moves the leg in [param pose] out of the ground in [param profile].
func clear(pose: Pose, context: MotionContext, profile: GroundProfile) -> void:
	var bones: Dictionary[StringName, Transform2D] = RigKinematics.limb_transforms(
		context.rig, pose, _bones
	)
	var lift: float = 0.0
	var turns: Vector3 = _turns_out(bones, profile, lift)
	# Legs that are leaving the ground in a jump are tucked up anyway.
	for step: int in 0 if context.action.is_airborne() else TOE_STEPS:
		# On a kneeling leg the foot can't lie flat, so its ankle stays up on the toes.
		var depth: float = _toe_depth(bones, turns, profile)
		if depth <= 0.0:
			break
		lift += depth
		turns = _turns_out(bones, profile, lift)
	# A toe that suddenly points down lifts its leg gently.
	_lift = lerpf(_lift, lift, 1.0 - exp(-LIFT_SPEED * context.delta))
	if _lift != lift:
		turns = _turns_out(bones, profile, _lift)
	_turn_toward(context, turns)
	# While the turns catch up with the pose, the knee still bends no further than it can.
	var pose_bend: float = bones[_shin].get_rotation() - bones[_thigh].get_rotation()
	var bend: float = wrapf(pose_bend + _turns.y - _turns.x, -PI, PI)
	_turns.y += LegJoints.within(LegJoints.KNEE, bend) - bend
	pose.add_rotation(_thigh, _turns.x)
	pose.add_rotation(_shin, _turns.y - _turns.x)
	pose.add_rotation(_foot, _turns.z - _turns.y)


## Returns how far the thigh, shin and foot have to turn for the leg to be out of the ground,
## with the ankle [param lift] higher than a foot that stands on it.
func _turns_out(
	bones: Dictionary[StringName, Transform2D], profile: GroundProfile, lift: float
) -> Vector3:
	var hip: Vector2 = bones[_thigh].origin
	var knee: Vector2 = bones[_shin].origin
	var ankle: Vector2 = bones[_foot].origin
	var upper: float = hip.distance_to(knee)
	var lower: float = knee.distance_to(ankle)

	var new_ankle: Vector2 = ankle
	var lowest: float = profile.height_at(ankle.x) - _ankle_room - lift + BodyGround.TOLERANCE
	new_ankle.y = minf(ankle.y, lowest)
	var reach: Vector2 = new_ankle - hip
	var shortest: float = (upper + lower) * FOLDED_LEG
	if reach.length() < shortest and new_ankle != ankle:
		# No closer to the hip: along the ground instead, to the side the foot is on.
		var across: float = sqrt(maxf(shortest * shortest - reach.y * reach.y, 0.0))
		reach.x = across if ankle.x >= hip.x else -across
	var new_knee: Vector2 = knee
	if new_ankle != ankle:
		new_knee = _knee_for(hip, reach, upper, lower)
	new_knee = _raise_knee(hip, new_knee, profile)
	var shin: Vector2 = hip + reach - new_knee

	var thigh_turn: float = (knee - hip).angle_to(new_knee - hip)
	var shin_turn: float = (ankle - knee).angle_to(shin)
	var bend: float = wrapf(
		bones[_shin].get_rotation() + shin_turn - bones[_thigh].get_rotation() - thigh_turn, -PI, PI
	)
	shin_turn += LegJoints.within(LegJoints.KNEE, bend) - bend
	return Vector3(thigh_turn, shin_turn, _foot_turn(bones, shin_turn, new_knee, profile))


## Returns how deep the toes are in the ground once the leg has made its [param turns].
func _toe_depth(
	bones: Dictionary[StringName, Transform2D], turns: Vector3, profile: GroundProfile
) -> float:
	var knee: Vector2 = bones[_shin].origin - bones[_thigh].origin
	var ankle: Vector2 = bones[_foot].origin - bones[_shin].origin
	var toes: Vector2 = Vector2.from_angle(bones[_foot].get_rotation() + turns.z) * _toes.length()
	var spot: Vector2 = bones[_thigh].origin + knee.rotated(turns.x) + ankle.rotated(turns.y)
	return _depth(spot + toes, _toe_room, profile)


func _knee_for(hip: Vector2, reach: Vector2, upper: float, lower: float) -> Vector2:
	return TwoBoneIK.solve_joint(hip, hip + reach, upper, lower, Vector2(reach.y, -reach.x))


## Turns the thigh up, over the side the knee is on, until the knee is out of the ground.
func _raise_knee(hip: Vector2, knee: Vector2, profile: GroundProfile) -> Vector2:
	var thigh: Vector2 = knee - hip
	var side: float = -1.0 if thigh.x >= 0.0 else 1.0
	var depth: float = _depth(hip + thigh, _knee_room, profile)
	for step: int in KNEE_STEPS:
		if depth <= 0.0:
			break
		var turned: Vector2 = thigh.rotated(side * KNEE_STEP)
		var next: float = _depth(hip + turned, _knee_room, profile)
		if next <= 0.0:
			# Stop where it touches, not at a whole step.
			turned = thigh.rotated(side * KNEE_STEP * depth / maxf(depth - next, 0.01))
		thigh = turned
		depth = next
	return hip + thigh


## Returns how far the foot turns to follow the leg and keep its toes out of the ground.
func _foot_turn(
	bones: Dictionary[StringName, Transform2D],
	shin_turn: float,
	knee: Vector2,
	profile: GroundProfile
) -> float:
	var shin: float = bones[_shin].get_rotation() + shin_turn
	var foot: float = bones[_foot].get_rotation()
	var ankle: Vector2 = knee + (bones[_foot].origin - bones[_shin].origin).rotated(shin_turn)
	var length: float = _toes.length()
	var drop: float = profile.height_at(ankle.x) - _toe_room - ankle.y + BodyGround.TOLERANCE
	var wanted: float = foot
	var toes: Vector2 = Vector2.from_angle(foot) * length
	if drop < length and toes.y > drop:
		# Level with the ground, on the side the toes already point to.
		var level: float = asin(clampf(drop / length, -1.0, 1.0))
		wanted = level if toes.x >= 0.0 else PI - level
	var ankle_bend: float = LegJoints.within(LegJoints.ANKLE, angle_difference(shin, wanted))
	return wrapf(shin + ankle_bend - foot, -PI, PI)


func _depth(spot: Vector2, room: float, profile: GroundProfile) -> float:
	return spot.y + room - profile.height_at(spot.x) - BodyGround.TOLERANCE


## Brings the turns of the thigh, shin and foot closer to [param turns], each as seen on
## screen.
func _turn_toward(context: MotionContext, turns: Vector3) -> void:
	var most: float = FASTEST_TURN * context.delta
	for index: int in 3:
		var change: float = angle_difference(_turns[index], turns[index])
		_turns[index] = wrapf(_turns[index] + clampf(change, -most, most), -PI, PI)
