class_name ActionFrame
extends RefCounted
## The body of an [ActionClip] at one moment, as a row of numbers that can be blended.

## What each number is. The names match the properties of [ActionKey].
enum {
	HIPS_X,
	HIPS_Y,
	HIPS_TURN,
	NEAR_FOOT_X,
	NEAR_FOOT_Y,
	NEAR_FOOT_PITCH,
	FAR_FOOT_X,
	FAR_FOOT_Y,
	FAR_FOOT_PITCH,
	TORSO,
	CHEST_TURN,
	HEAD,
	SPIN,
	NEAR_ARM_ANGLE,
	NEAR_ARM_REACH,
	FAR_ARM_ANGLE,
	FAR_ARM_REACH,
	NEAR_HANDHOLD_X,
	NEAR_HANDHOLD_Y,
	FAR_HANDHOLD_X,
	FAR_HANDHOLD_Y,
	FAR_HAND_ON_WEAPON,
	FAR_GRIP,
	WEAPON_SLIDE,
	WEAPON_ANGLE,
	WEAPON_ROLL,
	WEAPON_TILT,
	SHIELD_ANGLE,
	SHIELD_TURN,
	TRAVEL_X,
	TRAVEL_Y,
	COUNT
}

var values: PackedFloat32Array = []


## Returns the numbers of [param key].
static func read_key(key: ActionKey) -> PackedFloat32Array:
	return PackedFloat32Array(
		[
			key.hips.x,
			key.hips.y,
			key.hips_turn,
			key.near_foot.x,
			key.near_foot.y,
			key.near_foot_pitch,
			key.far_foot.x,
			key.far_foot.y,
			key.far_foot_pitch,
			key.torso,
			key.chest_turn,
			key.head,
			key.spin,
			key.near_arm.x,
			key.near_arm.y,
			key.far_arm.x,
			key.far_arm.y,
			key.near_handhold.x,
			key.near_handhold.y,
			key.far_handhold.x,
			key.far_handhold.y,
			key.far_hand_on_weapon,
			key.far_grip,
			key.weapon_slide,
			key.weapon_angle,
			key.weapon_roll,
			key.weapon_tilt,
			key.shield_angle,
			key.shield_turn,
			key.travel.x,
			key.travel.y,
		]
	)


## Returns the number at [param index], one of the names above.
func at(index: int) -> float:
	return values[index]


## Returns the pair of numbers that starts at [param index].
func pair(index: int) -> Vector2:
	return Vector2(values[index], values[index + 1])
