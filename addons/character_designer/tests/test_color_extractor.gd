extends GutTest

const ColorExtractor: GDScript = preload(
	"res://addons/character_designer/editor/tools/color_extractor.gd"
)


func test_finds_the_main_colors_most_common_first() -> void:
	var image: Image = Image.create(40, 40, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	image.fill_rect(Rect2i(0, 0, 40, 10), Color.BLUE)
	image.fill_rect(Rect2i(0, 0, 10, 10), Color.TRANSPARENT)
	var colors: Array[Color] = ColorExtractor.dominant_colors(image, 4)
	assert_eq(colors.size(), 2, "transparent pixels are ignored")
	assert_true(colors[0].is_equal_approx(Color.RED))
	assert_true(colors[1].is_equal_approx(Color.BLUE))


func test_large_pictures_are_handled() -> void:
	var image: Image = Image.create(1000, 600, false, Image.FORMAT_RGB8)
	image.fill(Color(0.2, 0.6, 0.3))
	var colors: Array[Color] = ColorExtractor.dominant_colors(image, 8)
	assert_eq(colors.size(), 1)
