@tool
class_name BendPartRenderer
extends PosedPartRenderer
## Draws a [BendPart]: each corner point follows a blend of the bones nearest to it, so
## the shape bends smoothly at joints instead of splitting apart.

var _bones: Array[StringName] = []
## For each corner, its position in each bone's rest space, one entry per bone.
var _local_corners: Array[PackedVector2Array] = []
## For each corner, how much it follows each bone, one entry per bone, adding up to 1.
var _weights: Array[PackedFloat32Array] = []
var _smoothing: int = 0
var _outline: PackedVector2Array = []
var _turn: float = 0.0
var _painter: PartPainter = PartPainter.new()


## Prepares [param part] using the rest transforms of the bones in rig space,
## [param rest] (from [method RigKinematics.global_transforms]), and the bones' tips.
func setup(
	part: BendPart, palette: Palette, rest: Dictionary[StringName, Transform2D], rig: RigDefinition
) -> void:
	z_index = part.z_index
	visible = part.visible
	_smoothing = part.smoothing
	_painter.setup(part, palette)
	_bones.clear()
	for bone_name: StringName in part.get_all_bones():
		if rest.has(bone_name):
			_bones.append(bone_name)
	_local_corners.clear()
	_weights.clear()
	if _bones.is_empty():
		return
	var to_rig: Transform2D = rest[part.bone_name] * Transform2D(part.rotation, part.offset)
	for point: Vector2 in part.points:
		var corner: Vector2 = to_rig * point
		var locals: PackedVector2Array = []
		var distances: PackedFloat32Array = []
		for bone_name: StringName in _bones:
			locals.append(rest[bone_name].affine_inverse() * corner)
			var start: Vector2 = rest[bone_name].origin
			var end: Vector2 = rest[bone_name] * rig.find_bone(bone_name).tip
			distances.append(
				Geometry2D.get_closest_point_to_segment(corner, start, end).distance_to(corner)
			)
		_local_corners.append(locals)
		_weights.append(blend_weights(distances, part.bend_softness))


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


func _follow(bones: Dictionary[StringName, Node2D]) -> void:
	if _bones.is_empty():
		return
	var transforms: Array[Transform2D] = []
	for bone_name: StringName in _bones:
		transforms.append(bone_transform(bones[bone_name]))
	var corners: PackedVector2Array = []
	for corner: int in _local_corners.size():
		var blended: Vector2 = Vector2.ZERO
		for bone: int in _bones.size():
			blended += transforms[bone] * _local_corners[corner][bone] * _weights[corner][bone]
		corners.append(blended)
	_outline = ShapeSmoothing.smooth_closed(corners, _smoothing)
	_turn = transforms[0].get_rotation()
	queue_redraw()


func _draw() -> void:
	_painter.draw(self, _outline, _turn)
