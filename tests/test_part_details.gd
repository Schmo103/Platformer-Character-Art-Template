extends GutTest

const ProportionTool: GDScript = preload(
	"res://addons/character_designer/editor/tools/proportion_tool.gd"
)
const WANDERER: String = "res://characters/wanderer.tres"


func test_tapered_stroke_grows_and_thins_out() -> void:
	var line: PackedVector2Array = [Vector2(0, 0), Vector2(5, 0), Vector2(10, 0)]
	var widths: PackedFloat32Array = SoftBrush.tapered_widths(line, 4.0, 0.5, 0.5)
	assert_almost_eq(widths[0], 0.0, 0.001)
	assert_almost_eq(widths[1], 4.0, 0.001)
	assert_almost_eq(widths[2], 0.0, 0.001)


func test_dashes_leave_gaps() -> void:
	var line: PackedVector2Array = [Vector2(0, 0), Vector2(5, 0)]
	var dashes: Array[PackedVector2Array] = SoftBrush.dashes(line, 1.0)
	assert_eq(dashes.size(), 3)
	assert_almost_eq(dashes[1][0].x, 2.0, 0.001)
	assert_almost_eq(dashes[1][-1].x, 3.0, 0.001)


func test_share_at_finds_grid_points_on_a_cloth_with_a_waist() -> void:
	var cloth: ClothPart = ClothPart.new()
	cloth.pin_start = Vector2(8, -18)
	cloth.pin_end = Vector2(-8, -17)
	cloth.columns = 5
	cloth.rows = 9
	cloth.fitted_rows = 4
	cloth.waist_width = 0.8
	cloth.hem_width = 2.0
	var grid: PackedVector2Array = cloth.get_rest_grid()
	for row: int in cloth.rows:
		for column: int in cloth.columns:
			var share: Vector2 = cloth.share_at(grid[row * cloth.columns + column])
			assert_almost_eq(share, Vector2(column / 4.0, row / 8.0), Vector2.ONE * 0.001)


func test_editing_a_detail_updates_the_character() -> void:
	var character: CharacterDefinition = _wanderer()
	watch_signals(character)
	_first_detail(character, "Face").opacity = 0.5
	assert_signal_emitted(character, "changed")


func test_proportions_scale_details_with_their_part() -> void:
	var character: CharacterDefinition = _wanderer()
	var detail: PartDetail = _first_detail(character, "Face")
	var point: Vector2 = detail.points[0]
	var factors: Dictionary[StringName, float] = {ProportionTool.HEAD: 2.0}
	ProportionTool.apply(character, ProportionTool.capture(character), factors)
	assert_almost_eq(detail.points[0], point * 2.0, Vector2.ONE * 0.001)


func _wanderer() -> CharacterDefinition:
	return load(WANDERER).duplicate_deep(Resource.DEEP_DUPLICATE_ALL)


func _first_detail(character: CharacterDefinition, part_name: String) -> PartDetail:
	for part: BodyPart in character.parts:
		if part.resource_name == part_name:
			return (part as FilledPart).details[0]
	return null
