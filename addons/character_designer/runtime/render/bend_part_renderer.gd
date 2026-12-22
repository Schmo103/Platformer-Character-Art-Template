@tool
class_name BendPartRenderer
extends PosedPartRenderer
## Draws a [BendPart]: it is painted once in its rest pose, and every painted point then
## follows a blend of the bones nearest to it, so the shape bends smoothly at joints instead
## of splitting apart.


## Points tied to the bones around them. Points near a joint turn around it, instead of
## going straight from where one bone has them to where the other has them. That way a knee or
## elbow stays as thick when it is folded.
class TiedPoints:
	extends RefCounted
	## A point that follows one bone at least this much is left to that bone alone.
	const OWNED: float = 0.995

	var _rest: Array[Transform2D] = []
	## For each bone, the points it has for itself: which ones, and where in its rest space.
	var _own: Array[PackedInt32Array] = []
	var _own_places: Array[PackedVector2Array] = []
	## The points that follow several bones, their places at rest, and their shares of every
	## bone, one point after another. The shares of a point add up to 1.
	var _shared: PackedInt32Array = []
	var _shared_places: PackedVector2Array = []
	var _shares: PackedFloat32Array = []
	var _count: int = 0

	## [param rest] holds where the bones are at rest.
	func _init(rest: Array[Transform2D]) -> void:
		_rest = rest
		for bone: int in rest.size():
			_own.append(PackedInt32Array())
			_own_places.append(PackedVector2Array())

	## Adds a point at [param place] at rest. [param weights] is how much it follows each bone.
	func add(place: Vector2, weights: PackedFloat32Array) -> void:
		for bone: int in weights.size():
			if weights[bone] >= OWNED:
				_own[bone].append(_count)
				_own_places[bone].append(_rest[bone].affine_inverse() * place)
				_count += 1
				return
		_shared.append(_count)
		_shared_places.append(place)
		_shares.append_array(weights)
		_count += 1

	## Returns where the points are with the bones at [param transforms].
	func placed(transforms: Array[Transform2D]) -> PackedVector2Array:
		var result: PackedVector2Array = []
		result.resize(_count)
		for bone: int in _own.size():
			var moved: PackedVector2Array = transforms[bone] * _own_places[bone]
			for index: int in moved.size():
				result[_own[bone][index]] = moved[index]
		var bends: PackedVector4Array = _bends(transforms)
		var stretches: Array[Transform2D] = []
		for bone: int in transforms.size():
			stretches.append(_stretch_of(transforms[bone]) * _rest[bone].affine_inverse())
		var next: int = 0
		for index: int in _shared.size():
			var place: Vector2 = _shared_places[index]
			var bend: Vector4 = Vector4.ZERO
			var seen: Vector2 = Vector2.ZERO
			for bone: int in bends.size():
				var share: float = _shares[next]
				next += 1
				bend += bends[bone] * share
				seen += (stretches[bone] * place) * share
			result[_shared[index]] = _bend_point(bend, place) + seen
		return result

	## Returns how each bone moves the points from their rest places, as a planar dual
	## quaternion: x and y turn, z and w move. A mix of two of these turns around the joint
	## the bones share.
	func _bends(transforms: Array[Transform2D]) -> PackedVector4Array:
		var bends: PackedVector4Array = []
		for bone: int in transforms.size():
			var turn: float = transforms[bone].get_rotation() - _rest[bone].get_rotation()
			var half: Vector2 = Vector2.from_angle(wrapf(turn, -PI, PI) / 2.0)
			var shift: Vector2 = transforms[bone].origin - _rest[bone].origin.rotated(turn)
			var bend: Vector4 = Vector4(
				half.x,
				half.y,
				(shift.x * half.x + shift.y * half.y) / 2.0,
				(shift.y * half.x - shift.x * half.y) / 2.0
			)
			# The same turn can be written in two ways. Take the one nearest to the first bone.
			if bone > 0 and Vector2(bend.x, bend.y).dot(Vector2(bends[0].x, bends[0].y)) < 0.0:
				bend = -bend
			bends.append(bend)
		return bends

	func _bend_point(bend: Vector4, place: Vector2) -> Vector2:
		var size: float = maxf(bend.x * bend.x + bend.y * bend.y, 0.000001)
		var cosine: float = (bend.x * bend.x - bend.y * bend.y) / size
		var sine: float = 2.0 * bend.x * bend.y / size
		return Vector2(
			place.x * cosine - place.y * sine + 2.0 * (bend.x * bend.z - bend.y * bend.w) / size,
			place.x * sine + place.y * cosine + 2.0 * (bend.x * bend.w + bend.y * bend.z) / size
		)

	## Returns what the size of a bone adds to a point in its rest space. Nothing at size 1.
	func _stretch_of(bone: Transform2D) -> Transform2D:
		var turn: Transform2D = Transform2D(bone.get_rotation(), Vector2.ZERO)
		return Transform2D(bone.x - turn.x, bone.y - turn.y, Vector2.ZERO)


var _part: BendPart
var _rig: RigDefinition
## Where the bones are at rest, in rig space.
var _rest: Dictionary[StringName, Transform2D] = {}
var _bones: Array[StringName] = []
## The painted part, made the first time it is drawn, and its points.
var _paint: PaintMesh
var _paint_points: TiedPoints
var _transforms: Array[Transform2D] = []
## Extra movement of the whole part while the character turns around.
var _shift: Vector2 = Vector2.ZERO
var _painter: PartPainter = PartPainter.new()


## Prepares [param part] using the rest transforms of the bones in rig space,
## [param rest] (from [method RigKinematics.global_transforms]), and the bones' tips.
func setup(
	part: BendPart,
	built: CharacterDefinition,
	rest: Dictionary[StringName, Transform2D],
	style: ArtStyle
) -> void:
	_part = part
	_rig = built.rig
	_rest = rest
	visible = part.visible
	_painter.setup(part, built.palette, style)
	_bones.clear()
	for bone_name: StringName in part.get_all_bones():
		if rest.has(bone_name):
			_bones.append(bone_name)
	_paint = null


## Ties [param points], in the part's space, to the bones around them.
func _tie(points: PackedVector2Array) -> TiedPoints:
	var at_rest: Array[Transform2D] = []
	for bone_name: StringName in _bones:
		at_rest.append(_rest[bone_name])
	var tied: TiedPoints = TiedPoints.new(at_rest)
	var to_rig: Transform2D = _rest[_part.bone_name] * Transform2D(_part.rotation, _part.offset)
	for point: Vector2 in points:
		var corner: Vector2 = to_rig * point
		var distances: PackedFloat32Array = []
		for bone_name: StringName in _bones:
			var start: Vector2 = _rest[bone_name].origin
			var end: Vector2 = _rest[bone_name] * _rig.find_bone(bone_name).tip
			distances.append(
				Geometry2D.get_closest_point_to_segment(corner, start, end).distance_to(corner)
			)
		tied.add(corner, blend_weights(distances, _part.bend_softness))
	return tied


## Returns how much a point follows each bone, given its distance to each bone.
## The nearest bone gets the most; bones within about [param softness] pixels of the
## nearest share the point, which spreads the bend around a joint.
static func blend_weights(distances: PackedFloat32Array, softness: float) -> PackedFloat32Array:
	var nearest: float = INF
	for distance: float in distances:
		nearest = minf(nearest, distance)
	var weights: PackedFloat32Array = []
	var total: float = 0.0
	for distance: float in distances:
		var weight: float = exp(-(distance - nearest) / maxf(softness, 0.01))
		weights.append(weight)
		total += weight
	for index: int in weights.size():
		weights[index] /= total
	return weights


func update_pose(bones: Dictionary[StringName, Node2D], _context: MotionContext) -> void:
	_follow(bones)


func show_rest(bones: Dictionary[StringName, Node2D]) -> void:
	_follow(bones)


func show_turn(bones: Dictionary[StringName, Node2D], view: TurnView) -> void:
	_follow(bones)
	var center: Vector2 = (
		Transform2D(_part.rotation, _part.offset) * TurnView.center_of(_part.points)
	)
	var bone: StringName = _part.bone_name
	if view.views.has(bone):
		_shift = bone_transform(bones[bone]).basis_xform(view.views[bone].shift_of(center))


func _follow(bones: Dictionary[StringName, Node2D]) -> void:
	if _bones.is_empty():
		return
	_shift = Vector2.ZERO
	_transforms.clear()
	for bone_name: StringName in _bones:
		_transforms.append(bone_transform(bones[bone_name]))
	queue_redraw()


func _draw() -> void:
	if _transforms.is_empty():
		return
	if _paint == null:
		var outline: PackedVector2Array = ShapeSmoothing.smooth_closed(
			_part.points, _part.smoothing
		)
		_paint = _painter.paint(outline, SoftBrush.feather_on(self))
		_paint_points = _tie(_paint.points)
	_paint.draw(self, Transform2D(0.0, _shift) * _paint_points.placed(_transforms))
