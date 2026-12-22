extends GutTest

const CharacterInker: GDScript = preload(
	"res://addons/character_designer/editor/tools/character_inker.gd"
)
const ColorRamp: GDScript = preload("res://addons/character_designer/editor/tools/color_ramp.gd")
const EditHistory: GDScript = preload(
	"res://addons/character_designer/editor/tools/edit_history.gd"
)
const InkBrushes: GDScript = preload("res://addons/character_designer/editor/tools/ink_brushes.gd")
const InkStamps: GDScript = preload("res://addons/character_designer/editor/tools/ink_stamps.gd")
const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)
const PartTool: GDScript = preload("res://addons/character_designer/editor/tools/part_tool.gd")
const HERO: String = "res://addons/character_designer/presets/hero/hero.tres"
const HUMANOID: String = "res://addons/character_designer/presets/humanoid/humanoid.tres"


func _limb() -> ShapePart:
	var limb: ShapePart = ShapePart.new()
	limb.resource_name = "Sleeve front"
	limb.bone_name = &"upper_arm_front"
	limb.color_slot = &"coat"
	limb.z_index = 8
	limb.points = [Vector2(-5, 0), Vector2(5, 0), Vector2(5, 20), Vector2(-5, 20)]
	return limb


func _cloth() -> ClothPart:
	var cloth: ClothPart = ClothPart.new()
	cloth.color_slot = &"coat"
	cloth.pin_start = Vector2(9, -20)
	cloth.pin_end = Vector2(-9, -20)
	cloth.fitted_rows = 3
	cloth.waist_width = 0.8
	return cloth


func _copy_of(path: String) -> CharacterDefinition:
	return load(path).duplicate_deep(Resource.DEEP_DUPLICATE_ALL)


func test_cloth_shares_and_points_are_opposites() -> void:
	var cloth: ClothPart = _cloth()
	for share: Vector2 in [Vector2(0.2, 0.1), Vector2(0.9, 0.5), Vector2(0.5, 1.0)]:
		assert_almost_eq(cloth.share_at(cloth.point_at(share)), share, Vector2.ONE * 0.001)


func test_spots_are_measured_between_the_edges_of_a_part() -> void:
	var limb: ShapePart = _limb()
	limb.smoothing = 0
	assert_almost_eq(PartSurface.spot(limb, Vector2(0.0, 0.5)), Vector2(5, 10), Vector2.ONE * 0.01)
	assert_almost_eq(PartSurface.spot(limb, Vector2(1.0, 0.5)), Vector2(-5, 10), Vector2.ONE * 0.01)


func test_a_drawn_line_is_simplified_to_its_corners() -> void:
	var drawn: PackedVector2Array = []
	for step: int in 20:
		drawn.append(Vector2(step, 0))
	for step: int in 20:
		drawn.append(Vector2(19, step))
	var corners: PackedVector2Array = PartSurface.simplified(drawn, 0.5)
	assert_eq(corners, PackedVector2Array([Vector2(0, 0), Vector2(19, 0), Vector2(19, 19)]))


func test_every_brush_paints_something() -> void:
	var line: PackedVector2Array = [Vector2(-3, 4), Vector2(0, 8), Vector2(3, 5)]
	for brush: StringName in InkBrushes.LABELS:
		assert_ne(InkBrushes.LABELS[brush][0], "", "labels are not empty")
		assert_gt(InkBrushes.paint(brush, _limb(), line, 1.0).size(), 0, String(brush))


func test_stamps_stay_on_the_part() -> void:
	for part: FilledPart in [_limb(), _cloth()]:
		var bounds: Rect2 = PartSurface.bounds_of(PartSurface.outline_of(part)).grow(1.0)
		for stamp: StringName in InkStamps.LABELS:
			var marks: Array[PartDetail] = InkStamps.stamped(part, stamp, 7, 0.8)
			assert_gt(marks.size(), 0, String(stamp))
			for mark: PartDetail in marks:
				for point: Vector2 in mark.points:
					var place: Vector2 = PartSurface.from_detail(part, point)
					assert_true(bounds.has_point(place), "%s at %s" % [stamp, place])


func test_stamping_again_replaces_only_the_same_stamp() -> void:
	var limb: ShapePart = _limb()
	var line: PackedVector2Array = [Vector2.ZERO, Vector2.ONE]
	limb.details = InkBrushes.paint(InkBrushes.CREASE, limb, line, 1.0)
	var drawn: PartDetail = limb.details[0]
	limb.details = InkStamps.stamped(limb, InkStamps.WRAPS, 1, 1.0)
	var count: int = limb.details.size()
	limb.details = InkStamps.stamped(limb, InkStamps.WRAPS, 2, 1.0)
	assert_eq(limb.details.size(), count)
	assert_true(limb.details.has(drawn), "marks drawn by hand stay")
	limb.details = InkStamps.stamped(limb, InkStamps.CREASES, 2, 1.0)
	assert_gt(limb.details.size(), count)


func test_inking_a_plain_character() -> void:
	var definition: CharacterDefinition = _copy_of(HUMANOID)
	EditHistory.commit(null, "Ink", definition, CharacterInker.changes_for(definition, 3, 0.9))
	var inked: int = 0
	for part: BodyPart in definition.parts:
		if not (part as FilledPart).details.is_empty():
			inked += 1
		if String(part.bone_name).ends_with("back"):
			assert_gt(part.hidden_in_shadow, 0.0, part.resource_name)
		for slot: StringName in (part as FilledPart).get_slots():
			assert_true(definition.palette.colors.has(slot), "palette has %s" % slot)
	assert_gt(inked, 4)
	assert_eq(CharacterInker.changes_for(definition, 4, 0.9).size(), 0, "inking twice is harmless")


func test_recoloring_moves_the_shade_and_light_along() -> void:
	var colors: Dictionary[StringName, Color] = {
		&"coat": Color.BLUE, &"coat_shade": Color.BLACK, &"coat_light": Color.WHITE
	}
	var red: Dictionary[StringName, Color] = ColorRamp.recolored(colors, &"coat", Color.DARK_RED)
	assert_lt(red[&"coat_shade"].get_luminance(), Color.DARK_RED.get_luminance())
	assert_gt(red[&"coat_light"].get_luminance(), Color.DARK_RED.get_luminance())
	var shade_only: Dictionary[StringName, Color] = ColorRamp.recolored(
		colors, &"coat_shade", Color.RED
	)
	assert_eq(shade_only[&"coat"], Color.BLUE)


func test_a_scheme_only_changes_slots_the_character_has() -> void:
	var scheme: Palette = Palette.new()
	scheme.colors = {&"coat": Color.RED, &"cape": Color.GREEN}
	var colors: Dictionary[StringName, Color] = {&"coat": Color.BLUE, &"skin": Color.TAN}
	assert_eq(
		ColorRamp.with_scheme(colors, scheme),
		{&"coat": Color.RED, &"skin": Color.TAN} as Dictionary[StringName, Color]
	)


func test_mirroring_a_limb_part() -> void:
	var definition: CharacterDefinition = _copy_of(HERO)
	var copy: BodyPart = PartTool.mirrored(definition, _limb())
	assert_eq(copy.bone_name, &"upper_arm_back")
	assert_eq(copy.resource_name, "Sleeve back")
	assert_lt(copy.z_index, 0, "it goes behind the body")
	assert_gt(copy.hidden_in_shadow, 0.0)
	var head: ShapePart = _limb()
	head.bone_name = &"head"
	assert_null(PartTool.mirrored(definition, head))


func test_a_drawn_part_goes_on_top_of_the_selected_one() -> void:
	var definition: CharacterDefinition = _copy_of(HERO)
	var limb: ShapePart = _limb()
	var shape: ShapePart = PartTool.new_shape(definition, limb.bone_name, limb.points, limb)
	assert_eq(shape.z_index, limb.z_index + 1)
	assert_eq(shape.color_slot, limb.color_slot)
