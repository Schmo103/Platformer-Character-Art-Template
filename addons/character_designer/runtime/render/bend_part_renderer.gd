@tool
class_name BendPartRenderer
extends PosedPartRenderer
## Draws a [BendPart]: it is painted once in its rest pose, and every painted point then
## follows a blend of the bones nearest to it, so the shape bends smoothly at joints instead
## of splitting apart.


## Points tied to the bones around them.
class TiedPoints:
	extends RefCounted
	## For each bone, every point's position in the bone's rest space.
	var locals: Array[PackedVector2Array] = []
	## For each bone, how much every point follows it. A point's shares add up to 1.
	var weights: Array[PackedFloat32Array] = []

	## Returns where the points are with the bones at [param transforms].
	func placed(transforms: Array[Transform2D]) -> PackedVector2Array:
		var sum: PackedVector2Array = []
		sum.resize(locals[0].size() if not locals.is_empty() else 0)
		for bone: int in locals.size():
			var moved: PackedVector2Array = transforms[bone] * locals[bone]
			var shares: PackedFloat32Array = weights[bone]
			for index: int in sum.size():
				sum[index] += moved[index] * shares[index]
		return sum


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
	var tied: TiedPoints = TiedPoints.new()
	for bone_name: StringName in _bones:
		tied.locals.append(PackedVector2Array())
		tied.weights.append(PackedFloat32Array())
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
		var shares: PackedFloat32Array = blend_weights(distances, _part.bend_softness)
		for bone: int in _bones.size():
			tied.locals[bone].append(_rest[_bones[bone]].affine_inverse() * corner)
			tied.weights[bone].append(shares[bone])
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
