@tool
class_name ArtStyle
extends Resource
## How a whole character is drawn: the shader that lights and inks it, and which of the
## painted touches it keeps. Set it on [member CharacterDefinition.style]; any style works
## with any character.
##
## The parts are first drawn flat, each marked with how far in front it is. The
## [member finish] shader then sees the whole character at once, so shadows and ink lines
## follow the limbs as they move. Write a new one by including
## [code]runtime/shaders/character_layers.gdshaderinc[/code].

## Name shown in the designer.
@export var display_name: String = "New Style":
	set(value):
		display_name = value
		emit_changed()

## One line about the look, shown in the designer.
@export var description: String = "":
	set(value):
		description = value
		emit_changed()

## Draws the finished character. Its shader settings can be changed while the character
## moves.
@export var finish: ShaderMaterial:
	set(value):
		finish = value
		emit_changed()

## How far the finish draws outside the parts, as with an ink line around the character.
## What is further out is cut off. More takes longer to draw.
@export_range(0.0, 60.0, 0.5, "suffix:px") var reach: float = 8.0:
	set(value):
		reach = value
		emit_changed()

@export_group("Painted touches")
## Keep the outline painted around every part. Turn off when the finish draws its own.
@export var keep_outlines: bool = false:
	set(value):
		keep_outlines = value
		emit_changed()

## Keep the shade, shadow band and light band painted on every part. Turn off when the
## finish lights the character.
@export var keep_shading: bool = false:
	set(value):
		keep_shading = value
		emit_changed()

## Painted details smaller than this are left out. Raise it for styles that can't show
## fine lines.
@export_range(0.0, 10.0, 0.05, "suffix:px") var smallest_detail: float = 0.0:
	set(value):
		smallest_detail = value
		emit_changed()

## Color that parts with [member BodyPart.hidden_in_shadow] sink into.
@export var shadow_color: Color = Color(0.05, 0.05, 0.07):
	set(value):
		shadow_color = value
		emit_changed()

@export_group("Grit")
## How strongly scratches and stains show on every part. They stick to the parts.
@export_range(0.0, 1.0, 0.01) var grit: float = 0.0:
	set(value):
		grit = value
		emit_changed()

## Size of the scratches.
@export_range(0.2, 10.0, 0.05, "suffix:px") var grit_size: float = 1.2:
	set(value):
		grit_size = value
		emit_changed()


## Returns whether [param detail] is big enough to be drawn in this style.
func shows_detail(detail: PartDetail) -> bool:
	if detail.line_width > 0.0:
		return detail.line_width >= smallest_detail
	if detail.points.is_empty():
		return true
	var bounds: Rect2 = Rect2(detail.points[0], Vector2.ZERO)
	for point: Vector2 in detail.points:
		bounds = bounds.expand(point)
	# Details on cloth are measured in shares of the sheet, so their size is not known here.
	return bounds.size.x <= 1.0 or minf(bounds.size.x, bounds.size.y) >= smallest_detail
