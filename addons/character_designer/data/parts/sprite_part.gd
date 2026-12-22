@tool
class_name SpritePart
extends BodyPart
## An imported image attached to a bone.

## The image to draw.
@export var texture: Texture2D:
	set(value):
		texture = value
		emit_changed()

## The point of the image, in pixels from its top-left corner, that sits on the bone.
@export var pivot: Vector2 = Vector2.ZERO:
	set(value):
		pivot = value
		emit_changed()

## Tint multiplied with the image. White leaves it unchanged.
@export var modulate: Color = Color.WHITE:
	set(value):
		modulate = value
		emit_changed()
