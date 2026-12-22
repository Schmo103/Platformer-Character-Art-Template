class_name PartLayers
extends RefCounted
## Stacks everything a character is drawn with inside one node, back to front, so that an
## [ArtStyle] can draw the finished character in one go.

const SURFACE_SHADER: Shader = preload(
	"res://addons/character_designer/runtime/shaders/part_surface.gdshader"
)
## Room around the character for ink and glow, in screen pixels.
const MARGIN: float = 48.0
## Most depths a style's shader can tell apart. Same as in packing.gdshaderinc.
const MAX_DEPTH: int = 63
## How far parts reach from their middles, about, in character pixels.
const PART_REACH: float = 24.0


class Layer:
	extends RefCounted
	var item: Node2D
	var z_index: int = 0
	## Has the depth of the item below it. See [member BodyPart.flush].
	var flush: bool = false
	## The bone the item is fixed to, or null for items that are placed in rig space.
	var bone: Node2D
	## Where the item is on its bone.
	var on_bone: Transform2D
	## The middle of the item, in the bone's space.
	var center: Vector2 = Vector2.ZERO


## The node that holds the items. Add it to the rig root.
var node: Node2D

var _style: ArtStyle
## The material of each depth. Empty without a style. Depth is not an instance uniform,
## because Godot has room for those on only a few characters at a time.
var _surfaces: Dictionary[int, ShaderMaterial] = {}
var _shown_modulate: Color = Color.WHITE
var _layers: Array[Layer] = []
## See [method _create_blending_reset]. Null without a style.
var _blending_reset: Node2D


func _init(style: ArtStyle) -> void:
	_style = style
	if style == null or style.finish == null:
		node = Node2D.new()
	else:
		var group: CanvasGroup = CanvasGroup.new()
		group.fit_margin = MARGIN
		group.clear_margin = MARGIN
		group.material = style.finish
		node = group
	node.name = &"Layers"


## Adds [param item], drawn over everything added before it with the same or a lower
## [param z_index]. It is carried by [param bone] if there is one.
func add(item: Node2D, z_index: int, flush: bool = false, bone: Node2D = null) -> void:
	if not item is Sprite2D:
		# For the textures painted on parts.
		item.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		item.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var layer: Layer = Layer.new()
	layer.item = item
	layer.z_index = z_index
	layer.flush = flush
	layer.bone = bone
	layer.on_bone = item.transform
	layer.center = item.transform * _center_of(item)
	var place: int = _layers.size()
	while place > 0 and _layers[place - 1].z_index > z_index:
		place -= 1
	_layers.insert(place, layer)


## Returns the middle of [param item] in its own space.
func _center_of(item: Node2D) -> Vector2:
	if item is ShapePartRenderer:
		return (item as ShapePartRenderer).get_center()
	return Vector2.ZERO


## Puts the added items in the node. Call it once, after adding all of them.
func finish() -> void:
	var depths: PackedInt32Array = _depths()
	for index: int in _layers.size():
		var item: Node2D = _layers[index].item
		if node is CanvasGroup:
			item.material = _surface_at(depths[index])
		node.add_child(item)
	if node is CanvasGroup:
		_blending_reset = _create_blending_reset()
		node.add_child(_blending_reset)
		_cover_with_reset()


func _surface_at(depth: int) -> ShaderMaterial:
	if not _surfaces.has(depth):
		var surface: ShaderMaterial = ShaderMaterial.new()
		surface.shader = SURFACE_SHADER
		surface.set_shader_parameter(&"depth", float(depth))
		surface.set_shader_parameter(&"grit", _style.grit)
		surface.set_shader_parameter(&"grit_size", _style.grit_size)
		_surfaces[depth] = surface
	return _surfaces[depth]


## Returns the depth of each item, from 1 at the back. Characters with more parts than
## there are depths get some that share one.
func _depths() -> PackedInt32Array:
	var depths: PackedInt32Array = []
	var depth: int = 0
	for layer: Layer in _layers:
		if depth == 0 or not layer.flush:
			depth += 1
		depths.append(depth)
	if depth > MAX_DEPTH:
		for index: int in depths.size():
			depths[index] = maxi(depths[index] * MAX_DEPTH / depth, 1)
	return depths


## Godot's Compatibility renderer (4.7) leaves blending off when the last thing it drew in a
## [CanvasGroup] was solid, which would cut a box out of the background around the
## character. Something see-through drawn last turns it back on. It has to cover the whole
## character: Godot skips it while it is off screen, and the box would show whenever the
## character is partly out of view.
func _create_blending_reset() -> Node2D:
	var reset: Node2D = Node2D.new()
	reset.name = &"BlendingReset"
	reset.draw.connect(
		func() -> void: reset.draw_rect(Rect2(0.0, 0.0, 1.0, 1.0), Color(0.0, 0.0, 0.0, 0.0))
	)
	return reset


func _cover_with_reset() -> void:
	if _blending_reset == null or _layers.is_empty():
		return
	var covered: Rect2 = Rect2(_layers[0].item.transform.origin, Vector2.ZERO)
	for layer: Layer in _layers:
		covered = covered.expand(layer.item.transform.origin)
	covered = covered.grow(PART_REACH)
	_blending_reset.position = covered.position
	_blending_reset.scale = covered.size


## Moves the items that are fixed to a bone along with it, and keeps up with changes to the
## character's color. [param view] is given partway through a turn.
func follow_bones(rig_root: Node2D, view: TurnView = null) -> void:
	if not _surfaces.is_empty():
		var color: Color = _inherited_modulate()
		if color != _shown_modulate:
			_shown_modulate = color
			for surface: ShaderMaterial in _surfaces.values():
				surface.set_shader_parameter(&"inherited_modulate", color)
	for layer: Layer in _layers:
		if layer.bone != null:
			var place: Transform2D = layer.on_bone
			if view != null:
				var shift: Vector2 = view.views[layer.bone.name].shift_of(layer.center)
				place = place.translated(shift)
			var step: Node = layer.bone
			while step != rig_root:
				place = (step as Node2D).transform * place
				step = step.get_parent()
			layer.item.transform = place
	_cover_with_reset()


func _inherited_modulate() -> Color:
	var color: Color = node.modulate
	var item: CanvasItem = node
	while not item.top_level and item.get_parent() is CanvasItem:
		item = item.get_parent()
		color *= item.modulate
	return color
