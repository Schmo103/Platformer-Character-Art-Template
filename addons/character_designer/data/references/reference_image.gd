@tool
class_name ReferenceImage
extends Resource
## A picture shown in the designer's preview to trace over or compare against.
## Only the designer uses it; games ignore it.
##
## The bottom center of the picture sits on the ground under the character's feet,
## moved by [member position].

## Where the picture is drawn.
enum Placement {
	BEHIND,  ## Behind the character, for tracing.
	IN_FRONT,  ## Over the character. Lower the opacity to see through it.
	BESIDE,  ## Next to the character, for side-by-side comparison.
}

## The picture.
@export var texture: Texture2D:
	set(value):
		texture = value
		emit_changed()

## Where the picture is drawn.
@export var placement: Placement = Placement.BEHIND:
	set(value):
		placement = value
		emit_changed()

## How see-through the picture is, from 0 (invisible) to 1 (solid).
@export_range(0.0, 1.0, 0.01) var opacity: float = 0.5:
	set(value):
		opacity = value
		emit_changed()

## Size of the picture. 1 draws one image pixel per world pixel.
@export_range(0.01, 10.0, 0.01, "or_greater") var scale: float = 1.0:
	set(value):
		scale = value
		emit_changed()

## Moves the picture away from its anchor at the character's feet, in world pixels.
@export var position: Vector2 = Vector2.ZERO:
	set(value):
		position = value
		emit_changed()

## Hidden pictures are not drawn.
@export var visible: bool = true:
	set(value):
		visible = value
		emit_changed()


## Returns the picture's size in world pixels.
func get_world_size() -> Vector2:
	if texture == null:
		return Vector2.ZERO
	return texture.get_size() * scale
