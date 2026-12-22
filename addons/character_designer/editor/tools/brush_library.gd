@tool
extends RefCounted
## Finds the paint brushes and patterns, and makes new ones from pictures.

const PRESET_FOLDER: String = "res://addons/character_designer/presets/brushes"
## Where the user's own brushes are kept. Every PaintBrush in it is found.
const OWN_FOLDER: String = "res://characters/brushes"
const LARGEST_PICTURE: int = 512
## A picture this many times wider than high is taken for a brush instead of a pattern.
const BRUSH_SHAPE: float = 2.0


## Returns the brushes, or with [param patterns] the patterns: the addon's first, then the
## user's own.
static func find(patterns: bool) -> Array[PaintBrush]:
	var found: Array[PaintBrush] = []
	var kind: String = "patterns" if patterns else "strokes"
	for folder: String in [PRESET_FOLDER.path_join(kind), OWN_FOLDER]:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for file: String in ResourceLoader.list_directory(folder):
			if file.get_extension() != "tres":
				continue
			var brush: PaintBrush = load(folder.path_join(file)) as PaintBrush
			if brush != null and brush.is_pattern == patterns:
				found.append(brush)
	return found


## Makes a brush of [param picture]: it paints where the picture is solid or, if none of it
## is see-through, where it is dark.
static func from_picture(picture: Image, label: String) -> PaintBrush:
	var source: Image = picture.duplicate()
	if source.is_compressed():
		source.decompress()
	var largest: int = maxi(source.get_width(), source.get_height())
	if largest > LARGEST_PICTURE:
		var scale: float = float(LARGEST_PICTURE) / largest
		source.resize(
			maxi(roundi(source.get_width() * scale), 1),
			maxi(roundi(source.get_height() * scale), 1)
		)
	source.convert(Image.FORMAT_RGBA8)
	var is_solid: bool = source.detect_alpha() == Image.ALPHA_NONE
	var pixels: PackedByteArray = source.get_data()
	for index: int in range(0, pixels.size(), 4):
		if is_solid:
			pixels[index + 3] = 255 - (pixels[index] + pixels[index + 1] + pixels[index + 2]) / 3
		pixels[index] = 255
		pixels[index + 1] = 255
		pixels[index + 2] = 255
	var texture: PortableCompressedTexture2D = PortableCompressedTexture2D.new()
	texture.keep_compressed_buffer = true
	texture.create_from_image(
		Image.create_from_data(
			source.get_width(), source.get_height(), false, Image.FORMAT_RGBA8, pixels
		),
		PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS
	)
	var brush: PaintBrush = PaintBrush.new()
	brush.resource_name = label
	brush.hint = "Made from your own picture."
	brush.texture = texture
	brush.repeat = float(source.get_width()) / source.get_height()
	brush.is_pattern = brush.repeat < BRUSH_SHAPE
	return brush


## Saves [param brush] with the user's own. Returns whether that worked.
static func save(brush: PaintBrush) -> bool:
	DirAccess.make_dir_recursive_absolute(OWN_FOLDER)
	var path: String = OWN_FOLDER.path_join(brush.resource_name.to_snake_case() + ".tres")
	var number: int = 2
	while ResourceLoader.exists(path):
		path = OWN_FOLDER.path_join("%s_%d.tres" % [brush.resource_name.to_snake_case(), number])
		number += 1
	if ResourceSaver.save(brush, path) != OK:
		return false
	brush.take_over_path(path)
	return true
