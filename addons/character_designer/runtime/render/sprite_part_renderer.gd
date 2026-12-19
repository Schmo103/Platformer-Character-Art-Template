@tool
class_name SpritePartRenderer
extends Sprite2D
## Draws one [SpritePart].


## Copies what is needed from [param part].
func setup(part: SpritePart) -> void:
	position = part.offset
	rotation = part.rotation
	z_index = part.z_index
	visible = part.visible
	texture = part.texture
	modulate = part.modulate
	centered = false
	offset = -part.pivot
