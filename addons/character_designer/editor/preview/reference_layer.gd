@tool
extends Node2D
## Draws a character's reference pictures in the preview, and finds the picture and
## color under a point for moving pictures and picking colors.
##
## Two layers are used: one behind the character and one in front of it.

## Gap between the character and the first picture placed beside it, in world pixels.
const BESIDE_GAP: float = 30.0

## The character whose references are drawn.
var definition: CharacterDefinition:
	set(value):
		if definition != null and definition.references_changed.is_connected(_relink):
			definition.references_changed.disconnect(_relink)
		definition = value
		if definition != null:
			definition.references_changed.connect(_relink)
		_relink()
## Draws the pictures placed in front instead of the others.
var front: bool = false

var _linked: Array[ReferenceImage] = []
var _images: Dictionary[Texture2D, Image] = {}


## Returns the area [param reference] covers, in world pixels.
func get_rect(reference: ReferenceImage) -> Rect2:
	var world_size: Vector2 = reference.get_world_size()
	var anchor: Vector2 = Vector2(-world_size.x * 0.5, -world_size.y)
	if reference.placement == ReferenceImage.Placement.BESIDE:
		anchor.x = BESIDE_GAP
		for other: ReferenceImage in _references():
			if other == reference:
				break
			if other.placement == ReferenceImage.Placement.BESIDE and other.visible:
				anchor.x += other.get_world_size().x + BESIDE_GAP
	return Rect2(anchor + reference.position, world_size)


## Returns the top-most visible picture under [param world], or null.
func reference_at(world: Vector2) -> ReferenceImage:
	var found: ReferenceImage = null
	for reference: ReferenceImage in _references():
		if reference.visible and reference.texture != null and get_rect(reference).has_point(world):
			if found == null or _is_in_front(reference) or not _is_in_front(found):
				found = reference
	return found


## Returns the color of the picture under [param world], or a transparent color.
func color_at(world: Vector2) -> Color:
	var reference: ReferenceImage = reference_at(world)
	if reference == null:
		return Color.TRANSPARENT
	var image: Image = get_image(reference.texture)
	var rect: Rect2 = get_rect(reference)
	var pixel: Vector2i = Vector2i(((world - rect.position) / reference.scale).floor())
	pixel = pixel.clamp(Vector2i.ZERO, image.get_size() - Vector2i.ONE)
	return image.get_pixelv(pixel)


## Returns a readable copy of [param texture]'s pixels. Copies are kept for reuse.
func get_image(texture: Texture2D) -> Image:
	if not _images.has(texture):
		var image: Image = texture.get_image()
		if image.is_compressed():
			image.decompress()
		_images[texture] = image
	return _images[texture]


func _references() -> Array[ReferenceImage]:
	var found: Array[ReferenceImage] = []
	if definition != null:
		for reference: ReferenceImage in definition.references:
			if reference != null:
				found.append(reference)
	return found


func _is_in_front(reference: ReferenceImage) -> bool:
	return reference.placement == ReferenceImage.Placement.IN_FRONT


func _relink() -> void:
	for reference: ReferenceImage in _linked:
		if reference.changed.is_connected(queue_redraw):
			reference.changed.disconnect(queue_redraw)
	_linked = _references()
	for reference: ReferenceImage in _linked:
		reference.changed.connect(queue_redraw)
	_images.clear()
	queue_redraw()


func _draw() -> void:
	for reference: ReferenceImage in _references():
		if not reference.visible or reference.texture == null or _is_in_front(reference) != front:
			continue
		draw_texture_rect(
			reference.texture, get_rect(reference), false, Color(1, 1, 1, reference.opacity)
		)
