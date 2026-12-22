class_name Pose
extends RefCounted
## Changes to the rest pose, built fresh every frame by the motion layers.
##
## Rotations and offsets are added on top of each bone's rest values. Foot targets
## tell [LegIKLayer] where feet should go.


## A point a foot should reach: a spot on the ground plus how high it is lifted.
class FootTarget:
	extends RefCounted
	## Ground point in rig space.
	var ground_point: Vector2
	## Height above the ground, in character pixels.
	var lift: float
	## Turn of the foot away from the ground. Positive points the toes down.
	var pitch: float

	func _init(point: Vector2, height: float, toe_down: float) -> void:
		ground_point = point
		lift = height
		pitch = toe_down


## How a weapon is held. Set by [WeaponHoldLayer], changed by [ActionLayer] and used by
## [HeldItemLayer].
class HeldPose:
	extends RefCounted
	## Way the weapon points, in radians from straight down toward the front.
	var angle: float = 0.0
	## Turn of the weapon around its own length, in radians.
	var roll: float = 0.0
	## How far it points toward the viewer, in radians.
	var tilt: float = 0.0
	## How far it has slid through the hand toward its tip, in character pixels.
	var slide: float = 0.0
	## How much the far hand holds it, from 0 to 1.
	var far_hand: float = 0.0
	## Where the far hand holds it, from the near hand toward the tip, in character pixels.
	var far_grip: float = 0.0
	## How far it is put away on the back, from 0 (in the hand) to 1.
	var stowed: float = 0.0
	## How exactly the weapon follows the pose, from 0 (it sways with its weight) to 1.
	var firmness: float = 0.0
	## Middle of the weight that swings from the weapon on a chain, in rig space, or
	## [constant Vector2.INF] for a weapon without one. Set by [WeaponChainLayer].
	var striking_end: Vector2 = Vector2.INF


## How a shield is held. Set by [ShieldLayer].
class ShieldPose:
	extends RefCounted
	## Tilt of the shield in radians, positive with its top forward.
	var angle: float = 0.0
	## How much of its front is seen, in radians. A quarter turn is all of it.
	var turn: float = 0.0
	## How far it is put away on the back, from 0 (on the arm) to 1.
	var stowed: float = 0.0
	## Draw it in front of everything, because the character takes cover behind it.
	var covers_body: bool = false


var rotations: Dictionary[StringName, float] = {}
var offsets: Dictionary[StringName, Vector2] = {}
var scales: Dictionary[StringName, Vector2] = {}
var foot_targets: Dictionary[StringName, FootTarget] = {}
## Where each foot is placed when standing still, in rig space.
var standing_feet: Dictionary[StringName, Vector2] = {}
## Where each foot is in the rest pose, in rig space: below its hip, without the wider stance
## of a character that stands still or holds a weapon.
var rest_feet: Dictionary[StringName, Vector2] = {}
## How the weapon is held, or null when no layer decides that.
var held: HeldPose
## How the shield is held, or null without a shield.
var shield: ShieldPose
## How far the arms are turned to aim a blow or a guard, in radians. Positive is down.
var aim_turn: float = 0.0
## Draw the far arm in front of the body and the weapon.
var far_arm_in_front: bool = false
## Bones on a root bone that float beside the body. They stay where they are when it turns over
## or is lifted out of the ground.
var afloat: Array[StringName] = []
## Turn of the finished pose around [member spin_center], as in a roll. In radians.
var spin: float = 0.0
## Point the body spins around, in rig space.
var spin_center: Vector2 = Vector2.ZERO
## Turn of the finished pose around the spot it stands on, to go along a slope. In radians.
## The legs already reach for the ground as it is seen from the turned body.
var ground_tilt: float = 0.0
## Scale of the whole body around the feet, for squash and stretch. Layers multiply into it.
var body_scale: Vector2 = Vector2.ONE


## Clears every change so the pose equals the rest pose.
func reset() -> void:
	rotations.clear()
	offsets.clear()
	scales.clear()
	foot_targets.clear()
	standing_feet.clear()
	rest_feet.clear()
	held = null
	shield = null
	afloat.clear()
	aim_turn = 0.0
	far_arm_in_front = false
	spin = 0.0
	ground_tilt = 0.0
	body_scale = Vector2.ONE


func add_rotation(bone: StringName, amount: float) -> void:
	rotations[bone] = rotations.get(bone, 0.0) + amount


func add_offset(bone: StringName, amount: Vector2) -> void:
	offsets[bone] = offsets.get(bone, Vector2.ZERO) + amount


## Multiplies the bone's scale. Child bones and parts are scaled with it.
func multiply_scale(bone: StringName, amount: Vector2) -> void:
	scales[bone] = scales.get(bone, Vector2.ONE) * amount


func get_scale(bone: StringName) -> Vector2:
	return scales.get(bone, Vector2.ONE)


func get_rotation(bone: StringName) -> float:
	return rotations.get(bone, 0.0)


func get_offset(bone: StringName) -> Vector2:
	return offsets.get(bone, Vector2.ZERO)


## Turns the whole pose by [member spin] and [member ground_tilt]. Call it after every layer
## has run.
func apply_turns(bones: Array[BoneDefinition]) -> void:
	turn_around(bones, spin_center, spin)
	turn_around(bones, Vector2.ZERO, ground_tilt)


## Turns the whole pose around [param center] by [param angle], except for what is afloat.
func turn_around(bones: Array[BoneDefinition], center: Vector2, angle: float) -> void:
	if is_zero_approx(angle):
		return
	var turned: Dictionary[StringName, Transform2D] = {}
	for bone: BoneDefinition in bones:
		if bone.is_root():
			var origin: Vector2 = bone.rest_position + get_offset(bone.name)
			var before: Transform2D = Transform2D(get_rotation(bone.name), origin)
			add_offset(bone.name, (origin - center).rotated(angle) + center - origin)
			add_rotation(bone.name, angle)
			origin = bone.rest_position + get_offset(bone.name)
			# Undoes the turn for a child of this bone.
			turned[bone.name] = (
				Transform2D(get_rotation(bone.name), origin).affine_inverse() * before
			)
		elif bone.name in afloat and turned.has(bone.parent_name):
			var place: Vector2 = bone.rest_position + get_offset(bone.name)
			add_offset(bone.name, turned[bone.parent_name] * place - place)
			add_rotation(bone.name, -angle)


## Moves the whole pose by [param amount], in rig space, except for what is afloat.
func move(bones: Array[BoneDefinition], amount: Vector2) -> void:
	for bone: BoneDefinition in bones:
		if bone.is_root():
			add_offset(bone.name, amount)
		elif bone.name in afloat:
			add_offset(bone.name, -amount.rotated(-get_rotation(bone.parent_name)))


func set_foot_target(
	foot: StringName, ground_point: Vector2, lift: float, pitch: float = 0.0
) -> void:
	foot_targets[foot] = FootTarget.new(ground_point, lift, pitch)
