extends GutTest

const ProportionTool: GDScript = preload(
	"res://addons/character_designer/editor/tools/proportion_tool.gd"
)
const HUMANOID: String = "res://addons/character_designer/presets/humanoid/humanoid.tres"

var _definition: CharacterDefinition


func before_each() -> void:
	_definition = load(HUMANOID).duplicate_deep(Resource.DEEP_DUPLICATE_ALL)


func test_longer_legs_keep_the_feet_on_the_ground() -> void:
	var foot_before: Vector2 = _rest_position_in_rig(&"foot_front")
	_apply({ProportionTool.LEGS: 1.5})
	assert_almost_eq(_rest_position_in_rig(&"foot_front").y, foot_before.y, 0.01)
	assert_almost_eq(_definition.rig.find_bone(&"thigh_front").tip.y, 31.5, 0.01)
	assert_lt(_rest_position_in_rig(&"head").y, -80.0, "the body rises on longer legs")


func test_bigger_head_scales_the_face_and_its_attachments() -> void:
	var face: ShapePart = _part("Face")
	var first_point: Vector2 = face.points[0]
	var eye: Vector2 = _definition.rig.find_bone(&"eye").rest_position
	_apply({ProportionTool.HEAD: 2.0})
	assert_eq(face.points[0], first_point * 2.0)
	assert_eq(_definition.rig.find_bone(&"eye").rest_position, eye * 2.0)


func test_longer_arms_stretch_along_the_bone_only() -> void:
	var bone: BoneDefinition = _definition.rig.find_bone(&"upper_arm_front")
	var tip: Vector2 = bone.tip
	var shape: ShapePart = _part("Upper arm front")
	var width: float = _width(shape.points)
	_apply({ProportionTool.ARMS: 1.5})
	assert_eq(bone.tip, tip * 1.5)
	assert_almost_eq(_width(shape.points), width, 0.01)


func test_thickness_widens_parts_but_not_bones() -> void:
	var shape: ShapePart = _part("Torso")
	var width: float = _width(shape.points)
	var head: Vector2 = _definition.rig.find_bone(&"head").rest_position
	_apply({ProportionTool.BUILD: 2.0})
	assert_almost_eq(_width(shape.points), width * 2.0, 0.01)
	assert_eq(_definition.rig.find_bone(&"head").rest_position, head)


func test_returning_to_one_restores_the_original() -> void:
	var snapshot: Dictionary[Resource, Dictionary] = ProportionTool.capture(_definition)
	var points: PackedVector2Array = _part("Face").points
	var hips: Vector2 = _definition.rig.find_bone(&"hips").rest_position
	_apply({ProportionTool.HEAD: 1.7, ProportionTool.LEGS: 0.6}, snapshot)
	_apply({ProportionTool.HEAD: 1.0, ProportionTool.LEGS: 1.0}, snapshot)
	assert_eq(_part("Face").points, points)
	assert_eq(_definition.rig.find_bone(&"hips").rest_position, hips)


func test_groups_without_bones_are_reported_missing() -> void:
	var rig: RigDefinition = RigDefinition.new()
	var root: BoneDefinition = BoneDefinition.new()
	root.name = &"root"
	rig.bones = [root]
	assert_false(ProportionTool.has_group(rig, ProportionTool.ARMS))
	assert_true(ProportionTool.has_group(_definition.rig, ProportionTool.ARMS))


func _apply(
	factors: Dictionary[StringName, float], snapshot: Dictionary[Resource, Dictionary] = {}
) -> void:
	if snapshot.is_empty():
		snapshot = ProportionTool.capture(_definition)
	ProportionTool.apply(_definition, snapshot, factors)


func _part(title: String) -> ShapePart:
	for part: BodyPart in _definition.parts:
		if part.resource_name == title:
			return part as ShapePart
	return null


func _rest_position_in_rig(bone_name: StringName) -> Vector2:
	var position: Vector2 = Vector2.ZERO
	var bone: BoneDefinition = _definition.rig.find_bone(bone_name)
	while bone != null:
		position = Transform2D(bone.rest_rotation, bone.rest_position) * position
		bone = _definition.rig.find_bone(bone.parent_name)
	return position


func _width(points: PackedVector2Array) -> float:
	var left: float = INF
	var right: float = -INF
	for point: Vector2 in points:
		left = minf(left, point.x)
		right = maxf(right, point.x)
	return right - left
