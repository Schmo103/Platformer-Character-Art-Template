class_name AppendageGround
extends RefCounted
## Keeps tails and wings out of the ground, by turning their bones until what is drawn on them
## lies on it. Knows them by the [member CharacterDefinition.own_layers] that move them.

## How far things may sink in, in character pixels, so that they look heavy.
const SINK: float = 1.0
## Turns that are tried, from none to half a round to either side.
const TRIES: int = 18
const TRY_ANGLE: float = PI / TRIES
## Halvings of the last step, to find the exact turn.
const REFINEMENTS: int = 4
## Fastest change of the turn, in radians per second.
const TURN_SPEED: float = 14.0


## One bone and what is drawn around it.
class Piece:
	extends RefCounted
	var bone: StringName
	## Corners around everything drawn on the bone, in its own space.
	var outline: PackedVector2Array = []
	var turn: float = 0.0
	## The piece it hangs on, or null for the first of a chain.
	var parent: Piece


## All pieces, those nearer to the body first.
var _pieces: Array[Piece] = []


## Finds the tails and wings of [param definition].
func setup(definition: CharacterDefinition) -> void:
	var bones: Array[BoneDefinition] = definition.rig.bones_parent_first()
	var rest: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(bones, null)
	for layer: MotionLayer in definition.own_layers:
		var chain: Array[StringName] = []
		if layer is ChainPhysicsLayer:
			chain = (layer as ChainPhysicsLayer).chain
		elif layer is WingLayer:
			chain = (layer as WingLayer).chain
		var parent: Piece = null
		for bone_name: StringName in chain:
			if not rest.has(bone_name):
				continue
			var piece: Piece = Piece.new()
			piece.bone = bone_name
			piece.outline = _outline_of(bone_name, definition, rest)
			if not piece.outline.is_empty():
				piece.parent = parent
				parent = piece
				_pieces.append(piece)


## Moves [param pose] out of the ground. Call it once the rest of the body is in place.
func apply(pose: Pose, context: MotionContext) -> void:
	if _pieces.is_empty() or context.ground == null or not context.ground.has_ground():
		return
	for piece: Piece in _pieces:
		var place: Transform2D = RigKinematics.bone_transform(
			context.bones_parent_first, pose, piece.bone
		)
		# It drops back to where it would hang by itself, so that a tail lies down piece by
		# piece instead of standing up straight behind its first one.
		var carried: float = piece.parent.turn if piece.parent != null else 0.0
		place = place.rotated_local(-carried)
		var side: float = signf(piece.turn) if piece.turn != 0.0 else signf(carried)
		var wanted: float = _find_turn(piece, place, context.ground, side)
		piece.turn = move_toward(piece.turn, wanted, TURN_SPEED * context.delta)
		if piece.turn != carried:
			pose.add_rotation(piece.bone, piece.turn - carried)


## Returns the smallest turn that brings [param piece] out of the ground, or the one that
## brings it out the furthest. With [param side] at 1 or -1 it only turns that way, so that it
## doesn't flip over from one moment to the next.
func _find_turn(piece: Piece, place: Transform2D, ground: GroundProfile, side: float) -> float:
	if _depth_at(0.0, piece, place, ground) <= SINK:
		return 0.0
	var best: float = 0.0
	var least: float = INF
	for step: int in range(1, TRIES + 1):
		for way: float in [1.0, -1.0]:
			if way == -side:
				continue
			var turn: float = way * step * TRY_ANGLE
			var depth: float = _depth_at(turn, piece, place, ground)
			if depth <= SINK:
				return _refine(turn - way * TRY_ANGLE, turn, piece, place, ground)
			if depth < least:
				least = depth
				best = turn
	return best


## Returns the turn between [param inside] and [param outside] at which the piece comes out.
func _refine(
	inside: float, outside: float, piece: Piece, place: Transform2D, ground: GroundProfile
) -> float:
	for step: int in REFINEMENTS:
		var middle: float = (inside + outside) * 0.5
		if _depth_at(middle, piece, place, ground) > SINK:
			inside = middle
		else:
			outside = middle
	return outside


## Returns how deep the lowest corner is in the ground after [param turn].
func _depth_at(turn: float, piece: Piece, place: Transform2D, ground: GroundProfile) -> float:
	var turned: Transform2D = place.rotated_local(turn)
	var deepest: float = -INF
	for corner: Vector2 in piece.outline:
		var spot: Vector2 = turned * corner
		var height: float = ground.height_at(spot.x)
		if height != GroundProfile.NONE:
			deepest = maxf(deepest, spot.y - height)
	return deepest


## Returns the corners around everything that is nearer to [param bone_name] than to the other
## bones it is drawn on, in the bone's space.
func _outline_of(
	bone_name: StringName,
	definition: CharacterDefinition,
	rest: Dictionary[StringName, Transform2D]
) -> PackedVector2Array:
	var own: PackedVector2Array = []
	var to_bone: Transform2D = rest[bone_name].affine_inverse()
	for part: BodyPart in definition.parts:
		if not part is ShapePart or not rest.has(part.bone_name):
			continue
		var bones: Array[StringName] = [part.bone_name]
		if part is BendPart:
			bones = (part as BendPart).get_all_bones()
		if not bones.has(bone_name):
			continue
		bones = bones.filter(func(name: StringName) -> bool: return rest.has(name))
		var tips: PackedVector2Array = []
		for name: StringName in bones:
			tips.append(rest[name] * definition.rig.find_bone(name).tip)
		var on_rig: Transform2D = rest[part.bone_name] * Transform2D(part.rotation, part.offset)
		for spot: Vector2 in on_rig * (part as ShapePart).points:
			if _nearest_bone(spot, bones, tips, rest) == bone_name:
				own.append(to_bone * spot)
	return Geometry2D.convex_hull(own) if own.size() > 2 else own


## Returns which of [param bones], that reach to [param tips], is nearest to [param spot].
func _nearest_bone(
	spot: Vector2,
	bones: Array[StringName],
	tips: PackedVector2Array,
	rest: Dictionary[StringName, Transform2D]
) -> StringName:
	var nearest: StringName = &""
	var least: float = INF
	for index: int in bones.size():
		var from: Vector2 = rest[bones[index]].origin
		var distance: float = spot.distance_squared_to(
			Geometry2D.get_closest_point_to_segment(spot, from, tips[index])
		)
		if distance < least:
			least = distance
			nearest = bones[index]
	return nearest
