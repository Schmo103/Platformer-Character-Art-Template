@tool
class_name ChainPhysicsLayer
extends MotionLayer
## Swings a chain of bones like a rope under gravity: capes, scarves, tails, long hair.


class State:
	extends RefCounted
	var chain: VerletChain = VerletChain.new()


## Bones of the chain, from the attached end outward. Each must be the parent of the next.
@export var chain: Array[StringName] = []:
	set(value):
		chain = value
		emit_changed()

## Pull of gravity, in character pixels per second squared.
@export_range(0.0, 5000.0, 1.0, "suffix:px/s²") var gravity: float = 900.0:
	set(value):
		gravity = value
		emit_changed()

## Share of speed lost per 1/60 of a second, from 0 (swings forever) to 1 (no swing).
@export_range(0.0, 1.0, 0.005) var drag: float = 0.1:
	set(value):
		drag = value
		emit_changed()

## How strongly the chain keeps its drawn shape, from 0 (limp) to 1 (rigid).
@export_range(0.0, 1.0, 0.005) var stiffness: float = 0.02:
	set(value):
		stiffness = value
		emit_changed()

## Largest bend at each joint away from the drawn shape.
@export_range(0.0, 180.0, 0.5, "radians_as_degrees") var max_bend: float = deg_to_rad(80.0):
	set(value):
		max_bend = value
		emit_changed()

## If the chain's root moves this far in one frame, in world pixels, the chain snaps into place.
@export_range(10.0, 2000.0, 1.0, "suffix:px") var snap_distance: float = 300.0:
	set(value):
		snap_distance = value
		emit_changed()


func create_state() -> RefCounted:
	return State.new()


func apply(pose: Pose, context: MotionContext, state: RefCounted) -> void:
	var memory: State = state as State
	var shape: PackedVector2Array = _shape_in_world(pose, context)
	if shape.size() < 2:
		return
	var rope: VerletChain = memory.chain
	if rope.points.size() != shape.size() or rope.points[0].distance_to(shape[0]) > snap_distance:
		rope.reset(shape)
	if context.just_turned:
		rope.mirror(shape[0], context.input.velocity.x * context.delta)
	var world_gravity: Vector2 = Vector2.DOWN * context.to_world_length(gravity)
	rope.step(context.delta, shape[0], shape, world_gravity, drag, stiffness)

	var world_to_rig: Transform2D = context.rig_to_world.affine_inverse()
	for index: int in chain.size():
		var next_point: Vector2 = _next_joint(context.rig, index)
		var transform: Transform2D = (
			RigKinematics.global_transforms(context.bones_parent_first, pose)[chain[index]]
		)
		var target: Vector2 = world_to_rig * rope.points[index + 1]
		var drawn: Vector2 = transform.basis_xform(next_point)
		var bend: float = drawn.angle_to(target - transform.origin)
		if absf(bend) > max_bend:
			# Stop the rope itself at the limit too. If it swung on past it, the bone would
			# later snap from one limit to the other.
			target = transform.origin + drawn.rotated(clampf(bend, -max_bend, max_bend))
			rope.hold(
				index + 1, context.rig_to_world * target, context.input.velocity * context.delta
			)
		RigKinematics.aim_bone(
			context.bones_parent_first,
			pose,
			chain[index],
			next_point,
			target - transform.origin,
			max_bend,
			weight
		)


## Returns the chain's joints and end point in world space as the pose currently draws them.
func _shape_in_world(pose: Pose, context: MotionContext) -> PackedVector2Array:
	var transforms: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		context.bones_parent_first, pose
	)
	var points: PackedVector2Array = []
	for index: int in chain.size():
		if not transforms.has(chain[index]):
			return PackedVector2Array()
		points.append(context.rig_to_world * transforms[chain[index]].origin)
	var last: Transform2D = transforms[chain[chain.size() - 1]]
	points.append(context.rig_to_world * (last * _next_joint(context.rig, chain.size() - 1)))
	return points


## Returns where the joint after chain bone [param index] sits, in that bone's own space.
func _next_joint(rig: RigDefinition, index: int) -> Vector2:
	if index + 1 < chain.size():
		return rig.find_bone(chain[index + 1]).rest_position
	return rig.find_bone(chain[index]).tip
