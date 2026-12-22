extends GutTest
## Shortcuts that make characters cheaper to draw must not change what is drawn.

const HERO: CharacterDefinition = preload("res://characters/wanderer.tres")
const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)


func _paint(part: ShapePart) -> PaintMesh:
	var painter: PartPainter = PartPainter.new()
	painter.setup(part, HERO.palette, HERO.style)
	return painter.paint(PartSurface.outline_of(part), 0.5)


func _create_part() -> ShapePart:
	var part: ShapePart = ShapePart.new()
	part.points = [Vector2(0, 0), Vector2(20, 0), Vector2(20, 20), Vector2(0, 20)]
	var line: PartDetail = PartDetail.new()
	line.points = [Vector2(2, 2), Vector2(18, 18)]
	line.line_width = 2.0
	line.taper_start = 0.0
	line.taper_end = 0.0
	part.details = [line]
	return part


func test_equal_parts_are_painted_once() -> void:
	assert_same(_paint(_create_part()), _paint(_create_part()))


func test_changed_part_is_painted_again() -> void:
	var part: ShapePart = _create_part()
	var before: PaintMesh = _paint(part)
	part.details[0].line_width = 3.0
	var wider: PaintMesh = _paint(part)
	assert_ne(wider.points, before.points, "detail changed")
	part.points[1] = Vector2(25, 0)
	assert_ne(_paint(part).points, wider.points, "shape changed")


func test_bone_transform_matches_global_transforms() -> void:
	var bones: Array[BoneDefinition] = HERO.rig.bones_parent_first()
	var pose: Pose = Pose.new()
	for index: int in bones.size():
		pose.add_rotation(bones[index].name, 0.1 * index)
		pose.add_offset(bones[index].name, Vector2(index, 1.0))
	var all: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(bones, pose)
	for bone: BoneDefinition in bones:
		var one: Transform2D = RigKinematics.bone_transform(HERO.rig, pose, bone.name)
		assert_true(one.is_equal_approx(all[bone.name]), bone.name)


func test_room_for_ink_grows_with_the_character() -> void:
	var character: ProceduralCharacter2D = ProceduralCharacter2D.new()
	character.definition = HERO
	add_child_autofree(character)
	for size: float in [1.0, 4.0]:
		character.scale = Vector2(size, size)
		await wait_process_frames(2)
		var group: CanvasGroup = character._layers.node as CanvasGroup
		assert_gte(group.fit_margin, HERO.style.reach * size)
