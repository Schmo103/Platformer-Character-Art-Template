class_name TurnView
extends RefCounted
## Shows a character partway through turning around, seen as a body rotating in depth.
##
## Joints, limbs and held items swing around the body's middle, the way they would on a
## real body seen from the side: the near arm crosses the chest and a sword points toward
## the viewer for a moment. The shapes drawn on the bones keep nearly their full width, so
## the character never looks like a sheet of paper being flipped.

## Width kept by the shapes, seen exactly halfway through the turn.
const SIDE_WIDTH: float = 0.82
## Length kept by a bone that points straight at the viewer.
const SHORTEST: float = 0.45


## One bone as seen during the turn.
class View:
	extends RefCounted
	## Where the bone is drawn, in rig space.
	var transform: Transform2D
	## How far the bone has turned: 1 faces the way the rig faces, -1 the other way.
	var turn: float = 1.0
	## The way across the bone, in its own space.
	var across: Vector2 = Vector2.RIGHT

	## Returns how much a shape's width is kept.
	func width() -> float:
		return lerpf(SIDE_WIDTH, 1.0, absf(turn))

	## Returns how far, in the bone's space, a shape centered on [param center] moves
	## around the bone. A ponytail behind the head crosses to its other side.
	func shift_of(center: Vector2) -> Vector2:
		return across * center.dot(across) * (absf(turn) / width() - 1.0)


var views: Dictionary[StringName, View] = {}


## Works out how [param bones] (parents first) look in [param pose]. [param body_turn] is
## the turn of the whole body. The bones in [param leading], and everything on them, have
## [param lead_turn] instead.
func look(
	bones: Array[BoneDefinition],
	pose: Pose,
	body_turn: float,
	lead_turn: float,
	leading: Array[StringName]
) -> void:
	views.clear()
	var posed: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(bones, pose)
	for bone: BoneDefinition in bones:
		var view: View = View.new()
		var parent: View = views.get(bone.parent_name)
		var origin: Vector2 = posed[bone.name].origin
		view.turn = body_turn
		if parent != null:
			view.turn = parent.turn
			var from_parent: Vector2 = origin - posed[bone.parent_name].origin
			origin = parent.transform.origin + from_parent * Vector2(parent.turn, 1.0)
		else:
			origin.x *= body_turn
		if leading.has(bone.name):
			view.turn = lead_turn
		_place(view, bone, posed[bone.name], origin)
		views[bone.name] = view


func _place(view: View, bone: BoneDefinition, posed: Transform2D, origin: Vector2) -> void:
	var along: Vector2 = bone.tip.normalized() if bone.tip.length() > 0.001 else Vector2.DOWN
	view.across = along.orthogonal()
	var side: float = 1.0 if view.turn >= 0.0 else -1.0
	var seen: Vector2 = posed.basis_xform(along) * Vector2(view.turn, 1.0)
	var direction: Vector2 = seen.normalized() if seen.length() > 0.001 else Vector2(side, 0.0)
	var length: float = maxf(seen.length(), SHORTEST)
	var to_bone: Transform2D = Transform2D(along, view.across, Vector2.ZERO).affine_inverse()
	var drawn: Transform2D = Transform2D(
		direction * length, direction.orthogonal() * side * view.width(), origin
	)
	view.transform = drawn * to_bone


## Moves [param nodes], one for each bone, to where the bones are seen.
func apply_to(
	nodes: Dictionary[StringName, Node2D], bones: Array[BoneDefinition], pose: Pose
) -> void:
	for bone: BoneDefinition in bones:
		var local: Transform2D = views[bone.name].transform
		if not bone.is_root():
			local = views[bone.parent_name].transform.affine_inverse() * local
		nodes[bone.name].transform = local.scaled_local(pose.get_scale(bone.name))


## Returns the middle of [param points].
static func center_of(points: PackedVector2Array) -> Vector2:
	if points.is_empty():
		return Vector2.ZERO
	var lowest: Vector2 = points[0]
	var highest: Vector2 = points[0]
	for point: Vector2 in points:
		lowest = lowest.min(point)
		highest = highest.max(point)
	return (lowest + highest) / 2.0
