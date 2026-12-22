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


## A body turned this far lies on the ground instead of standing on it.
const TIPPED_OVER: float = deg_to_rad(50.0)

var rotations: Dictionary[StringName, float] = {}
var offsets: Dictionary[StringName, Vector2] = {}
var scales: Dictionary[StringName, Vector2] = {}
var foot_targets: Dictionary[StringName, FootTarget] = {}
## Where each foot is placed when standing still, in rig space.
var standing_feet: Dictionary[StringName, Vector2] = {}
## How the weapon is held, or null when no layer decides that.
var held: HeldPose
## Draw the far arm in front of the body and the weapon.
var far_arm_in_front: bool = false
## Turn of the finished pose around [member spin_center], as in a roll. In radians.
var spin: float = 0.0
## Point the body spins around, in rig space.
var spin_center: Vector2 = Vector2.ZERO
## Points of the body that may touch the ground while it rolls or lies down, as bone names
## and how thick the body is there, in character pixels. Empty for a body in the air.
var ground_contacts: Dictionary[StringName, float] = {}
## The same for bones of which only the joint counts, such as the shoulder of an arm that may
## hang below the body.
var ground_joints: Dictionary[StringName, float] = {}
## Scale of the whole body around the feet, for squash and stretch. Layers multiply into it.
var body_scale: Vector2 = Vector2.ONE


## Clears every change so the pose equals the rest pose.
func reset() -> void:
	rotations.clear()
	offsets.clear()
	scales.clear()
	foot_targets.clear()
	standing_feet.clear()
	held = null
	far_arm_in_front = false
	spin = 0.0
	ground_contacts.clear()
	ground_joints.clear()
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


## Turns the whole pose by [member spin]. Call it after every layer has run.
func apply_spin(bones: Array[BoneDefinition]) -> void:
	if is_zero_approx(spin):
		return
	for bone: BoneDefinition in bones:
		if bone.is_root():
			var origin: Vector2 = bone.rest_position + get_offset(bone.name)
			var turned: Vector2 = (origin - spin_center).rotated(spin) + spin_center
			add_offset(bone.name, turned - origin)
			add_rotation(bone.name, spin)
	_rest_on_ground(bones)


## Moves a turned body up or down so that its lowest point touches the ground, at rig y 0,
## whatever its size and pose.
func _rest_on_ground(bones: Array[BoneDefinition]) -> void:
	if ground_contacts.is_empty():
		return
	var lowest: float = -INF
	var transforms: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		bones, self
	)
	for bone: BoneDefinition in bones:
		if ground_contacts.has(bone.name):
			var place: Transform2D = transforms[bone.name]
			var deepest: float = maxf(place.origin.y, (place * bone.tip).y)
			lowest = maxf(lowest, deepest + ground_contacts[bone.name])
		if ground_joints.has(bone.name):
			lowest = maxf(lowest, transforms[bone.name].origin.y + ground_joints[bone.name])
	# An upright body stands on its feet, so this comes in as the body tips over.
	var tipped: float = smoothstep(0.0, TIPPED_OVER, absf(wrapf(spin, -PI, PI)))
	for bone: BoneDefinition in bones:
		if bone.is_root():
			add_offset(bone.name, Vector2(0.0, -lowest * tipped))


func set_foot_target(
	foot: StringName, ground_point: Vector2, lift: float, pitch: float = 0.0
) -> void:
	foot_targets[foot] = FootTarget.new(ground_point, lift, pitch)
