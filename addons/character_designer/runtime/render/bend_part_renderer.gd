@tool
class_name BendPartRenderer
extends PosedPartRenderer
## Draws a [BendPart]: it is painted once in its rest pose, and every painted point then
## follows a blend of the bones nearest to it, so the shape bends smoothly at joints instead
## of splitting apart. The graphics card moves the points, see [TiedPoints].

const PLAIN: Shader = preload("res://addons/character_designer/runtime/shaders/bend_plain.gdshader")
const SURFACE: Shader = preload(
	"res://addons/character_designer/runtime/shaders/bend_surface.gdshader"
)

var _part: BendPart
var _rig: RigDefinition
## Where the bones are at rest, in rig space.
var _rest: Dictionary[StringName, Transform2D] = {}
var _bones: Array[StringName] = []
## The painted part, made the first time it is drawn, and its points.
var _paint: PaintMesh
var _paint_points: TiedPoints
var _posed: PosedPaint
var _is_stretched: bool = false
var _transforms: Array[Transform2D] = []
## Extra movement of the whole part while the character turns around.
var _shift: Vector2 = Vector2.ZERO
## The [member _shift] that the shader knows of.
var _drawn_shift: Vector2 = Vector2.ZERO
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
		if _bones.size() == TiedPoints.MOST_BONES:
			break
	_paint = null
	_posed = PosedPaint.new(PLAIN if style == null else SURFACE)
	add_child(_posed)


## Ties [param points], in the part's space, to the bones around them.
func _tie(points: PackedVector2Array) -> TiedPoints:
	var at_rest: Array[Transform2D] = []
	var tips: PackedVector2Array = []
	for bone_name: StringName in _bones:
		at_rest.append(_rest[bone_name])
		tips.append(_rest[bone_name] * _rig.find_bone(bone_name).tip)
	var to_rig: Transform2D = _rest[_part.bone_name] * Transform2D(_part.rotation, _part.offset)
	var look: Array = ["tied", points, at_rest, tips, to_rig, _part.bend_softness]
	return PaintCache.fetch(look, _tie_to.bind(at_rest, tips, to_rig * points))


## Ties [param corners], in rig space, to bones at [param at_rest] that reach to
## [param tips].
func _tie_to(
	at_rest: Array[Transform2D], tips: PackedVector2Array, corners: PackedVector2Array
) -> TiedPoints:
	var tied: TiedPoints = TiedPoints.new(at_rest)
	var distances: PackedFloat32Array = []
	distances.resize(tips.size())
	for corner: Vector2 in corners:
		for bone: int in tips.size():
			var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(
				corner, at_rest[bone].origin, tips[bone]
			)
			distances[bone] = nearest.distance_to(corner)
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
		_move_points()


func _follow(bones: Dictionary[StringName, Node2D]) -> void:
	if _bones.is_empty():
		return
	_shift = Vector2.ZERO
	_transforms.clear()
	var to_own: Transform2D = global_transform.affine_inverse()
	for bone_name: StringName in _bones:
		_transforms.append(to_own * bones[bone_name].global_transform)
	if _paint == null:
		queue_redraw()
	else:
		_move_points()


## Paints the part. Only needed once, since only the shader of the paint moves it later.
func _draw() -> void:
	if _transforms.is_empty():
		return
	if _paint == null:
		var outline: PackedVector2Array = ShapeSmoothing.smooth_closed(
			_part.points, _part.smoothing
		)
		_paint = _painter.paint(outline, SoftBrush.feather_on(self))
		_paint_points = _tie(_paint.points)
		_posed.show_model(PaintCache.fetch(["bent", _paint, _paint_points], _create_model))
		_move_points()


func _create_model() -> PosedPaint.Model:
	return PosedPaint.create_model(
		_paint,
		_paint_points.places,
		_paint_points.for_shader(false),
		_paint_points.for_shader(true)
	)


## Moves what is drawn to where the bones are now.
func _move_points() -> void:
	if _paint == null:
		return
	# Most of the time, only the bends are news to the shader.
	_posed.set_value(&"bends", _paint_points.bends(_transforms))
	var stretches: Array[Transform2D] = _paint_points.stretches(_transforms)
	if not stretches.is_empty():
		var axes: PackedVector4Array = []
		var offsets: PackedVector2Array = []
		for stretch: Transform2D in stretches:
			axes.append(Vector4(stretch.x.x, stretch.x.y, stretch.y.x, stretch.y.y))
			offsets.append(stretch.origin)
		_posed.set_value(&"stretches", axes)
		_posed.set_value(&"stretch_offsets", offsets)
	if _is_stretched == stretches.is_empty():
		_is_stretched = not _is_stretched
		_posed.set_value(&"is_stretched", _is_stretched)
	if _shift != _drawn_shift:
		_drawn_shift = _shift
		_posed.set_value(&"shift", _shift)
	var reach: Rect2 = _paint_points.reach(_transforms)
	_posed.set_reach(Rect2(reach.position + _shift, reach.size))
