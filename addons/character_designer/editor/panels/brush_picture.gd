@tool
extends Control
## A sample of a [PaintBrush] for its button: a wavy stroke, or a swatch of the pattern.

const PICTURE_SIZE: Vector2 = Vector2(92, 34)
const COLOR: Color = Color(0.92, 0.9, 0.86)
const STROKE_WIDTH: float = 17.0
const PATTERN_REPEAT: float = 46.0
const EDGE: float = 5.0

var brush: PaintBrush


func _ready() -> void:
	custom_minimum_size = PICTURE_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _draw() -> void:
	var mesh: PaintMesh = PaintMesh.new()
	var layer: PaintBrush = brush
	while layer != null:
		mesh.use_texture(layer.texture)
		if layer.is_pattern:
			var area: PackedVector2Array = [
				Vector2(EDGE, EDGE),
				Vector2(size.x - EDGE, EDGE),
				size - Vector2(EDGE, EDGE),
				Vector2(EDGE, size.y - EDGE)
			]
			var tint: Color = COLOR if layer == brush else Color.GOLD
			SoftBrush.pattern(mesh, area, tint, PATTERN_REPEAT, 0.0, size.x)
		else:
			_paint_wave(mesh, layer)
		layer = layer.companion
	mesh.draw(self)


func _paint_wave(mesh: PaintMesh, layer: PaintBrush) -> void:
	var line: PackedVector2Array = []
	var pressures: PackedFloat32Array = []
	for index: int in 17:
		var along: float = index / 16.0
		var y: float = size.y * 0.5 + sin(along * TAU) * size.y * 0.13
		line.append(Vector2(lerpf(EDGE, size.x - EDGE, along), y))
		pressures.append(1.0 - layer.runs_dry * smoothstep(0.35, 1.0, along))
	var width: float = minf(STROKE_WIDTH, layer.size * 5.0)
	var widths: PackedFloat32Array = SoftBrush.tapered_widths(
		line, width, layer.taper_start, layer.taper_end
	)
	SoftBrush.ribbon(mesh, line, widths, pressures, COLOR, width * layer.repeat)
