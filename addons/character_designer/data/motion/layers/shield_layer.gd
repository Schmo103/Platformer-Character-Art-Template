@tool
class_name ShieldLayer
extends MotionLayer
## Carries the shield on the far arm the way the character's [ShieldStyle] says, and lets the
## [ActionClip]s move it.
##
## Put it after [HeldItemLayer]. The shield has its own bone, a child of the far forearm. It
## is turned by itself, not with the forearm, because a wrist keeps a shield upright.

## Share of its width a shield keeps when it is turned away the most.
const THINNEST: float = 0.3
## Way a forearm points, from straight down, for a shield that is moved by the arm alone to be
## upright, and how much of the arm's movement tips the shield.
const LEVEL_FOREARM: float = deg_to_rad(80.0)
const ARM_TIP: float = 0.5
## Reach below which an elbow would fold flat.
const SHORTEST_REACH: float = 0.3

## Forearm that carries the shield.
@export var forearm: StringName = &"forearm_back":
	set(value):
		forearm = value
		emit_changed()

## Bone the shield is drawn on. A child of the forearm. Its tip is the lower end of the shield.
@export var shield_bone: StringName = &"shield":
	set(value):
		shield_bone = value
		emit_changed()

## Bone the shield is on when it is put away.
@export var back_bone: StringName = &"spine":
	set(value):
		back_bone = value
		emit_changed()


func apply(pose: Pose, context: MotionContext, _state: RefCounted) -> void:
	var style: ShieldStyle = context.shield
	if style == null or style.idle == null or context.rig.find_bone(shield_bone) == null:
		return
	var arm: ArmSolver.Arm = ArmSolver.read(context, pose, forearm)
	if arm == null:
		return
	var holds: Array[ShieldHold] = style.get_holds()
	var shares: PackedFloat32Array = WeaponHoldLayer.get_shares(context)
	var rest: Vector2 = ArmSolver.read(context, null, forearm).polar()
	var now: Vector2 = arm.polar()
	var target: Vector2 = Vector2.ZERO
	var shield: Pose.ShieldPose = Pose.ShieldPose.new()
	for index: int in holds.size():
		var hold: Vector2 = Vector2(deg_to_rad(holds[index].arm.x), holds[index].arm.y / 100.0)
		target += (hold + (now - rest) * holds[index].arm_swing) * shares[index]
		shield.angle += deg_to_rad(holds[index].angle) * shares[index]
		shield.turn += deg_to_rad(holds[index].turn) * shares[index]
	target.y = clampf(target.y, SHORTEST_REACH, 1.0)

	var freedom: float = _freedom(context, style)
	var is_stowed: bool = context.action.clip != null and context.action.clip.frees_hands()
	if not is_stowed:
		target = target.lerp(now, freedom)
		ArmSolver.reach(context, pose, arm, arm.point_at(target.x, target.y))
		ArmSolver.settle_elbow(context, pose, forearm, false)
	_follow_clip(shield, pose, context, freedom)
	shield.stowed = context.action.weight if is_stowed else 0.0
	pose.far_arm_in_front = pose.far_arm_in_front or (freedom < 0.5 and target.x > 0.0)
	pose.shield = shield


## Returns how far the arm is left to the clip that is playing, from 0 to 1.
func _freedom(context: MotionContext, style: ShieldStyle) -> float:
	var clip: ActionClip = context.action.clip
	if clip == null:
		return 0.0
	var is_fight: bool = clip.kind in [ActionClip.Kind.ATTACK, ActionClip.Kind.DEFENSE]
	if is_fight and not clip.moves_shield:
		return context.action.weight * (1.0 - style.steadiness)
	return context.action.weight


## Turns [param shield] the way the clip says, or along with the arm if it says nothing.
func _follow_clip(
	shield: Pose.ShieldPose, pose: Pose, context: MotionContext, freedom: float
) -> void:
	var clip: ActionClip = context.action.clip
	if clip == null:
		return
	if clip.moves_shield:
		var frame: ActionFrame = context.action.frame
		var angle: float = deg_to_rad(frame.at(ActionFrame.SHIELD_ANGLE)) + pose.aim_turn
		var turn: float = deg_to_rad(frame.at(ActionFrame.SHIELD_TURN))
		shield.angle = lerpf(shield.angle, angle, freedom)
		shield.turn = lerpf(shield.turn, turn, freedom)
		shield.covers_body = freedom > 0.5
		return
	var arm: Transform2D = RigKinematics.bone_transform(context.rig, pose, forearm)
	var way: Vector2 = arm.basis_xform(context.rig.find_bone(forearm).tip)
	var raised: float = wrapf(atan2(way.x, way.y) - LEVEL_FOREARM, -PI, PI)
	shield.angle -= raised * ARM_TIP * freedom


func finish(pose: Pose, context: MotionContext, _state: RefCounted) -> void:
	var shield: Pose.ShieldPose = pose.shield
	if shield == null:
		return
	var bone: BoneDefinition = context.rig.find_bone(shield_bone)
	var place: Transform2D = RigKinematics.bone_transform(context.rig, pose, shield_bone)
	var angle: float = shield.angle + pose.spin + pose.ground_tilt
	var spot: Vector2 = place.origin
	if shield.stowed > 0.0 and context.rig.find_bone(back_bone) != null:
		var back: Transform2D = RigKinematics.bone_transform(context.rig, pose, back_bone)
		var on_back: Vector2 = context.shield.stowed_place * context.leg_length / 100.0
		spot = spot.lerp(back * on_back, shield.stowed)
		angle = lerp_angle(angle, back.get_rotation(), shield.stowed)
	var width: float = maxf(sin(shield.turn), THINNEST)
	spot.y -= _depth_in_ground(context, spot, angle, bone.tip, width)
	pose.add_rotation(shield_bone, angle_difference(place.get_rotation(), angle))
	var arm: Transform2D = RigKinematics.bone_transform(context.rig, pose, forearm)
	pose.add_offset(shield_bone, arm.basis_xform_inv(spot - place.origin))
	pose.multiply_scale(shield_bone, Vector2(width, 1.0))


## Returns how deep a shield at [param spot] would be in the ground.
func _depth_in_ground(
	context: MotionContext, spot: Vector2, angle: float, tip: Vector2, width: float
) -> float:
	if context.ground == null or not context.ground.has_ground():
		return 0.0
	var size: Vector2 = Vector2(sin(angle) * width, cos(angle)) * tip.length()
	return maxf(spot.y + size.length() - context.ground.height_at(spot.x), 0.0)
