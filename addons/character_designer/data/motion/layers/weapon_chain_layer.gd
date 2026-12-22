@tool
class_name WeaponChainLayer
extends MotionLayer
## Swings a chain with a weight on it from the end of the held weapon, as on a flail.
##
## Nothing here is animated: the hand swings the haft and the weight follows by its own
## momentum. Characters whose rig does not have the bones of the chain are left alone.


class State:
	extends RefCounted
	var chain: WeightedChain = WeightedChain.new()


## Bone of the weapon. The chain hangs from the spot on it where its first bone is in the rest
## pose.
@export var item_bone: StringName = &"held_item":
	set(value):
		item_bone = value
		emit_changed()

## Bones of the chain, from the weapon outward and the weight last. The first is a child of the
## hand's bone, each of the others of the one before.
@export var chain: Array[StringName] = []:
	set(value):
		chain = value
		emit_changed()

## Pull of gravity, in character pixels per second squared.
@export_range(0.0, 5000.0, 1.0, "suffix:px/s²") var gravity: float = 900.0:
	set(value):
		gravity = value
		emit_changed()

## Share of speed lost per 1/60 of a second.
@export_range(0.0, 1.0, 0.005) var drag: float = 0.035:
	set(value):
		drag = value
		emit_changed()

## How many times heavier the weight is than a link.
@export_range(1.0, 50.0, 0.5) var end_weight: float = 12.0:
	set(value):
		end_weight = value
		emit_changed()

## If the weapon moves this far in one frame, in world pixels, the chain starts fresh there.
@export_range(10.0, 2000.0, 1.0, "suffix:px") var snap_distance: float = 300.0:
	set(value):
		snap_distance = value
		emit_changed()


func create_state() -> RefCounted:
	return State.new()


## Returns whether [param rig] has every bone of the chain.
func fits(rig: RigDefinition) -> bool:
	for bone_name: StringName in chain:
		if rig.find_bone(bone_name) == null:
			return false
	return not chain.is_empty() and rig.find_bone(item_bone) != null


func finish(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	if not fits(context.rig):
		return
	var rope: WeightedChain = (state as State).chain
	var bones: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		context.bones_parent_first, pose
	)
	var hook: Vector2 = _find_hook(context.rig) * pose.get_scale(item_bone)
	var end: Vector2 = bones[item_bone] * hook
	var root: Vector2 = context.rig_to_world * end
	if rope.points.is_empty() or rope.points[0].distance_to(root) > snap_distance:
		rope.reset(root, _link_lengths(context))
	if context.just_turned:
		rope.mirror(root, context.input.velocity.x * context.delta)
	rope.end_weight = end_weight
	var weight_bone: BoneDefinition = context.rig.find_bone(chain[-1])
	rope.step(
		context.delta,
		root,
		Vector2.DOWN * context.to_world_length(gravity),
		drag,
		context.to_world_length(weight_bone.tip.length() * 0.5),
		_floor_at.bind(context)
	)
	_place_bones(pose, context, rope, end)


## Returns the spot on the weapon, in its own space, where the chain is fixed.
func _find_hook(rig: RigDefinition) -> Vector2:
	var item: BoneDefinition = rig.find_bone(item_bone)
	var on_hand: Transform2D = Transform2D(item.rest_rotation, item.rest_position)
	return on_hand.affine_inverse() * rig.find_bone(chain[0]).rest_position


## Returns the length of each link in world pixels: from joint to joint, and from the last
## joint to the middle of the weight.
func _link_lengths(context: MotionContext) -> PackedFloat32Array:
	var lengths: PackedFloat32Array = []
	for index: int in range(1, chain.size()):
		var bone: BoneDefinition = context.rig.find_bone(chain[index])
		lengths.append(context.to_world_length(bone.rest_position.length()))
	var weight_bone: BoneDefinition = context.rig.find_bone(chain[-1])
	lengths.append(context.to_world_length(weight_bone.tip.length() * 0.5))
	return lengths


func _floor_at(spot: Vector2, context: MotionContext) -> float:
	if context.ground == null or not context.ground.has_ground():
		return INF
	return context.ground.world_height_at(spot)


## Lays the bones along [param rope], whose held end is at [param end].
func _place_bones(pose: Pose, context: MotionContext, rope: WeightedChain, end: Vector2) -> void:
	var to_rig: Transform2D = context.rig_to_world.affine_inverse()
	var bones: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		context.bones_parent_first, pose
	)
	var first: BoneDefinition = context.rig.find_bone(chain[0])
	var hand: Transform2D = bones[first.parent_name]
	pose.add_offset(first.name, hand.basis_xform_inv(end - bones[first.name].origin))
	var turned: float = hand.get_rotation()
	for index: int in chain.size():
		var bone: BoneDefinition = context.rig.find_bone(chain[index])
		var next: Vector2 = bone.tip
		if index + 1 < chain.size():
			next = context.rig.find_bone(chain[index + 1]).rest_position
		var way: Vector2 = to_rig.basis_xform(rope.points[index + 1] - rope.points[index])
		# Where the bone points in rig space, less what the bones before it have turned.
		var angle: float = next.angle_to(way)
		pose.rotations[bone.name] = angle - turned - bone.rest_rotation
		turned = angle
	if pose.held != null:
		pose.held.striking_end = to_rig * rope.points[-1]
