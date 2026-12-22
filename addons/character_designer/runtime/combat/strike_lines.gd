class_name StrikeLines
extends RefCounted
## Finds what a clip hits with on a posed character, see
## [method ProceduralCharacter2D.get_striking_lines].

## Width of the weight of a flail, in character pixels.
const BALL_WIDTH: float = 16.0


## Returns the lines [param clip] hits with, each from the grip to the tip in world space.
static func find(
	clip: ActionClip, arms: ActionLayer, shield: ShieldLayer, character: ProceduralCharacter2D
) -> Array[PackedVector2Array]:
	if clip.moves_shield:
		return _across_shield(shield, character)
	match clip.strikes_with:
		ActionClip.Striker.NEAR_HAND:
			return _along_bone(arms.near_forearm, character)
		ActionClip.Striker.FAR_HAND:
			return _along_bone(arms.far_forearm, character)
		ActionClip.Striker.NEAR_FOOT:
			return _along_shin(arms.near_foot, character)
		ActionClip.Striker.FAR_FOOT:
			return _along_shin(arms.far_foot, character)
	return _along_weapon(arms.item_bone, character)


static func _along_weapon(
	bone_name: StringName, character: ProceduralCharacter2D
) -> Array[PackedVector2Array]:
	var held: Pose.HeldPose = character.get_pose().held
	var node: Node2D = character.get_bone(bone_name)
	if node != null and held != null and held.striking_end != Vector2.INF:
		# Only the weight on the chain hits, not the haft.
		var rig: Node2D = character.get_rig_root()
		var hand: Vector2 = rig.to_local(node.global_position)
		var inner: Vector2 = held.striking_end.move_toward(hand, BALL_WIDTH)
		return [_line(rig.to_global(inner), rig.to_global(held.striking_end))]
	var lines: Array[PackedVector2Array] = _along_bone(bone_name, character)
	var weapon: WeaponStyle = character.definition.weapon
	if not lines.is_empty() and weapon != null and weapon.double_ended:
		var tip: Vector2 = character.definition.rig.find_bone(bone_name).tip
		lines.append(_line(node.global_position, node.to_global(-tip)))
	return lines


static func _along_bone(
	bone_name: StringName, character: ProceduralCharacter2D
) -> Array[PackedVector2Array]:
	var node: Node2D = character.get_bone(bone_name)
	if node == null:
		return []
	var tip: Vector2 = character.definition.rig.find_bone(bone_name).tip
	return [_line(node.global_position, node.to_global(tip))]


## Returns the line from the knee to the toes.
static func _along_shin(
	foot: StringName, character: ProceduralCharacter2D
) -> Array[PackedVector2Array]:
	var lines: Array[PackedVector2Array] = _along_bone(foot, character)
	var bone: BoneDefinition = character.definition.rig.find_bone(foot)
	if not lines.is_empty() and not bone.is_root():
		lines[0][0] = character.get_bone(bone.parent_name).global_position
	return lines


## Returns the line from the lower to the upper rim of the shield.
static func _across_shield(
	shield: ShieldLayer, character: ProceduralCharacter2D
) -> Array[PackedVector2Array]:
	if shield == null or character.get_bone(shield.shield_bone) == null:
		return []
	var node: Node2D = character.get_bone(shield.shield_bone)
	var tip: Vector2 = character.definition.rig.find_bone(shield.shield_bone).tip
	return [_line(node.to_global(-tip), node.to_global(tip))]


static func _line(from: Vector2, to: Vector2) -> PackedVector2Array:
	return PackedVector2Array([from, to])
