extends GutTest
## Painting with textured brushes, rubbing out, and reshaping parts by hand.

const BrushLibrary: GDScript = preload(
	"res://addons/character_designer/editor/tools/brush_library.gd"
)
const PaintTool: GDScript = preload("res://addons/character_designer/editor/tools/paint_tool.gd")
const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)
const ShapeTool: GDScript = preload("res://addons/character_designer/editor/tools/shape_tool.gd")


func _square() -> ShapePart:
	var shape: ShapePart = ShapePart.new()
	shape.color_slot = &"coat"
	shape.smoothing = 0
	shape.points = [Vector2(0, 0), Vector2(20, 0), Vector2(20, 20), Vector2(0, 20)]
	return shape


func _cape() -> ClothPart:
	var cloth: ClothPart = ClothPart.new()
	cloth.color_slot = &"cape"
	cloth.pin_start = Vector2(-6, 0)
	cloth.pin_end = Vector2(8, -2)
	return cloth


func _brush(patterns: bool = false) -> PaintBrush:
	return BrushLibrary.find(patterns)[0]


func _stroke(part: FilledPart, line: PackedVector2Array, size: float = 4.0) -> PartDetail:
	var pressures: PackedFloat32Array = []
	pressures.resize(line.size())
	pressures.fill(1.0)
	return PaintTool.stroke(_brush(), part, line, pressures, size)


func _painted(part: FilledPart) -> PaintMesh:
	var painter: PartPainter = PartPainter.new()
	painter.setup(part, Palette.new(), ArtStyle.new())
	return painter.paint_details(PartSurface.outline_of(part), _unmoved, 0.1)


func _unmoved(corners: PackedVector2Array) -> PackedVector2Array:
	return corners


func _area_of(mesh: PaintMesh) -> float:
	var area: float = 0.0
	for index: int in range(0, mesh.triangles.size(), 3):
		var a: Vector2 = mesh.points[mesh.triangles[index]]
		var b: Vector2 = mesh.points[mesh.triangles[index + 1]]
		var c: Vector2 = mesh.points[mesh.triangles[index + 2]]
		area += absf((b - a).cross(c - a)) * 0.5
	return area


func test_every_brush_is_ready_to_use() -> void:
	for patterns: bool in [false, true]:
		var brushes: Array[PaintBrush] = BrushLibrary.find(patterns)
		assert_gt(brushes.size(), 10)
		for brush: PaintBrush in brushes:
			assert_not_null(brush.texture, brush.resource_name)
			assert_ne(brush.hint, "", brush.resource_name)


func test_a_stroke_stays_inside_the_part() -> void:
	var square: ShapePart = _square()
	square.details = [_stroke(square, [Vector2(-30, 10), Vector2(50, 10)])]
	var mesh: PaintMesh = _painted(square)
	assert_gt(mesh.triangles.size(), 0)
	for index: int in mesh.triangles:
		assert_between(mesh.points[index].x, -0.01, 20.01)


func test_a_pattern_covers_the_whole_part() -> void:
	for pattern: PaintBrush in BrushLibrary.find(true):
		var square: ShapePart = _square()
		square.details = PaintTool.with_pattern(pattern, square, [], 10.0, 0.4)
		var layers: int = 2 if pattern.companion != null else 1
		assert_eq(square.details.size(), layers)
		assert_almost_eq(_area_of(_painted(square)), 400.0 * layers, 0.5)


func test_a_pattern_replaces_itself_and_goes_below_the_marks() -> void:
	var square: ShapePart = _square()
	square.details = [_stroke(square, [Vector2(2, 2), Vector2(18, 18)])]
	square.details = PaintTool.with_pattern(_brush(true), square, [], 10.0, 0.0)
	square.details = PaintTool.with_pattern(_brush(true), square, [], 20.0, 0.0)
	assert_eq(square.details.size(), 2)
	assert_true(square.details[0].covers_part())
	assert_eq(square.details[0].texture_size, 20.0)
	assert_eq(PaintTool.without_cover(_brush(true), square).size(), 1)


func test_erasing_cuts_a_hole() -> void:
	var square: ShapePart = _square()
	square.details = PaintTool.with_pattern(_brush(true), square, [], 10.0, 0.0)
	var before: Array[PartDetail] = square.details
	square.details = PaintTool.erased(square, [Vector2(10, 10)], 3.0)
	assert_almost_eq(_area_of(_painted(square)), 400.0 - PI * 9.0, 1.5)
	assert_true(before[0].erased.is_empty(), "undo gets the old detail back")


func test_erasing_everything_removes_the_stroke() -> void:
	for part: FilledPart in [_square(), _cape()]:
		var center: Vector2 = PartSurface.bounds_of(PartSurface.outline_of(part)).get_center()
		part.details = [_stroke(part, [center - Vector2(3, 0), center + Vector2(3, 0)], 2.0)]
		assert_eq(PaintTool.erased(part, [center + Vector2(0, 30)], 2.0), part.details)
		assert_eq(PaintTool.erased(part, [center], 1.5).size(), 1)
		assert_eq(PaintTool.erased(part, [center], 8.0).size(), 0)


func test_plain_details_can_be_erased_too() -> void:
	var square: ShapePart = _square()
	var crease: PartDetail = PartDetail.new()
	crease.points = [Vector2(2, 10), Vector2(18, 10)]
	crease.line_width = 2.0
	square.details = [crease]
	var whole: float = _area_of(_painted(square))
	square.details = PaintTool.erased(square, [Vector2(10, 5), Vector2(10, 15)], 2.0)
	assert_lt(_area_of(_painted(square)), whole * 0.95)


func test_textured_and_plain_details_keep_their_order_when_filtered() -> void:
	var square: ShapePart = _square()
	var crease: PartDetail = PartDetail.new()
	crease.points = [Vector2(2, 10), Vector2(18, 10)]
	crease.line_width = 2.0
	square.details = [crease, _stroke(square, [Vector2(2, 5), Vector2(18, 5)]), crease]
	var mesh: PaintMesh = _painted(square)
	var all: PaintMesh = mesh.filtered(func(_middle: Vector2) -> bool: return true)
	assert_eq(all.triangles, mesh.triangles)
	var canvas: Node2D = autofree(Node2D.new())
	all.draw(canvas)
	assert_eq(all._batches.size(), mesh._batches.size())


func test_pressure_runs_along_the_stroke() -> void:
	var detail: PartDetail = PartDetail.new()
	assert_eq(detail.pressures_along(2), PackedFloat32Array([1.0, 1.0]))
	detail.pressures = [0.0, 1.0]
	assert_eq(detail.pressures_along(3), PackedFloat32Array([0.0, 0.5, 1.0]))


func test_a_picture_becomes_a_brush() -> void:
	var picture: Image = Image.create(40, 10, false, Image.FORMAT_RGB8)
	picture.fill(Color.WHITE)
	picture.set_pixel(5, 5, Color.BLACK)
	var brush: PaintBrush = BrushLibrary.from_picture(picture, "Mine")
	assert_false(brush.is_pattern, "wide pictures are brushes")
	var made: Image = brush.texture.get_image()
	assert_almost_eq(made.get_pixel(5, 5).a, 1.0, 0.01)
	assert_almost_eq(made.get_pixel(20, 5).a, 0.0, 0.01)


func test_reshaped_cloth_finds_its_shares_back() -> void:
	var cape: ClothPart = _cape()
	var edge: Vector2 = cape.point_at(Vector2(1.0, 0.6))
	for change: Array in ShapeTool.pushed(cape, edge, 14.0, Vector2(5, -2)):
		change[0].set(change[1], change[2])
	assert_gt(cape.point_at(Vector2(1.0, 0.6)).distance_to(edge), 3.0)
	for share: Vector2 in [Vector2(0.9, 0.55), Vector2(0.5, 0.5), Vector2(0.1, 0.9)]:
		assert_almost_eq(cape.share_at(cape.point_at(share)), share, Vector2(0.02, 0.02))


func test_pushing_a_shape_takes_its_paint_along() -> void:
	var square: ShapePart = _square()
	square.details = [_stroke(square, [Vector2(16, 2), Vector2(19, 2)])]
	var last: Vector2 = square.details[0].points[-1]
	for change: Array in ShapeTool.pushed(square, Vector2(20, 0), 8.0, Vector2(3, 0)):
		change[0].set(change[1], change[2])
	assert_eq(square.points[1], Vector2(23, 0))
	assert_eq(square.points[3], Vector2(0, 20))
	assert_gt(square.details[0].points[-1].x, last.x)


func test_a_long_edge_gets_a_corner_to_push() -> void:
	for smoothing: int in [0, 4]:
		var square: ShapePart = _square()
		square.smoothing = smoothing
		var more: PackedVector2Array = ShapeTool.with_corner_near(square, Vector2(10, 21), 6.0)
		assert_eq(more.size(), 5)
		assert_almost_eq(more[3].x, 10.0, 3.0)
		assert_eq(ShapeTool.with_corner_near(square, Vector2(20, 20), 6.0).size(), 4)


func test_adding_and_cutting() -> void:
	var square: ShapePart = _square()
	var loop: PackedVector2Array = [
		Vector2(15, 5), Vector2(30, 5), Vector2(30, 15), Vector2(15, 15)
	]
	for cutting: bool in [false, true]:
		var changes: Array[Array] = ShapeTool.joined(square, loop, cutting)
		var area: float = PartSurface.area_of(changes[0][2])
		assert_true(area < 380.0 if cutting else area > 480.0, str(area))
	assert_true(ShapeTool.joined(square, Transform2D(0.0, Vector2(50, 0)) * loop, false).is_empty())


func test_cloth_takes_on_a_drawn_outline() -> void:
	var cape: ClothPart = _cape()
	var loop: PackedVector2Array = [
		Vector2(-10, 0), Vector2(10, 0), Vector2(25, 50), Vector2(-5, 60)
	]
	for change: Array in ShapeTool.redrawn(cape, loop):
		change[0].set(change[1], change[2])
	var drawn: Rect2 = PartSurface.bounds_of(loop)
	var bounds: Rect2 = PartSurface.bounds_of(PartSurface.outline_of(cape))
	assert_almost_eq(bounds.size, drawn.size, Vector2(6, 6))


func test_every_painted_part_survives_saving() -> void:
	var square: ShapePart = _square()
	square.details = [_stroke(square, [Vector2(2, 5), Vector2(18, 5)])]
	square.details = PaintTool.erased(square, [Vector2(10, 5)], 1.0)
	var path: String = "user://painted_part_test.tres"
	assert_eq(ResourceSaver.save(square, path), OK)
	var loaded: ShapePart = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	assert_eq(loaded.details[0].erased, square.details[0].erased)
	assert_eq(loaded.details[0].texture, square.details[0].texture)
	assert_eq(loaded.details[0].pressures, square.details[0].pressures)
	DirAccess.remove_absolute(path)
