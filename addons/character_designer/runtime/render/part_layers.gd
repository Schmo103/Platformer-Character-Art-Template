class_name PartLayers
extends RefCounted
## Stacks everything a character is drawn with inside one node, back to front, so that an
## [ArtStyle] can draw the finished character in one go.

const SURFACE_SHADER: Shader = preload(
	"res://addons/character_designer/runtime/shaders/part_surface.gdshader"
)
## Room around the character that shaders may look at, in screen pixels.
const CLEAR_MARGIN: float = 48.0
## Smallest room around the character for its ink, in screen pixels.
const LEAST_ROOM: float = 3.0
## Most depths a style's shader can tell apart. Same as in packing.gdshaderinc.
const MAX_DEPTH: int = 63
## Returned by [method get_raised] for what is at its own depth.
const NOT_RAISED: int = -1000
## How far parts reach from their middles, about, in character pixels.
const PART_REACH: float = 24.0


class Layer:
	extends RefCounted
	var item: Node2D
	var z_index: int = 0
	## Has the depth of the item below it. See [member BodyPart.flush].
	var flush: bool = false
	## What it is stacked with: the bone it was drawn for, or a name of its own.
	var bone_name: StringName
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
## Everything in the items that has a material of its own.
var _posed_paints: Array[PosedPaint] = []
var _shown_modulate: Color = Color.WHITE
var _layers: Array[Layer] = []
## Bones whose parts are drawn at another depth for now, and at which.
var _raised: Dictionary[StringName, int] = {}
## See [method _create_blending_reset]. Null without a style.
var _blending_reset: Node2D


func _init(style: ArtStyle) -> void:
	_style = style
	if style == null or style.finish == null:
		node = Node2D.new()
	else:
		var group: CanvasGroup = CanvasGroup.new()
		group.clear_margin = CLEAR_MARGIN
		group.material = style.finish
		node = group
	node.name = &"Layers"


## Adds [param item], drawn over everything added before it with the same or a lower
## [param z_index]. It is carried by [param bone] if there is one.
## Everything with the same [param bone_name] can be moved to another depth together. It is
## the bone the item was made for, or another name for a group of its own.
func add(
	item: Node2D,
	z_index: int,
	flush: bool = false,
	bone: Node2D = null,
	bone_name: StringName = &""
) -> void:
	if not item is Sprite2D:
		# For the textures painted on parts.
		item.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		item.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for child: Node in item.get_children():
		if child is PosedPaint and node is CanvasGroup:
			var paint: PosedPaint = child as PosedPaint
			paint.set_value(&"grit", _style.grit)
			paint.set_value(&"grit_size", _style.grit_size)
			_posed_paints.append(paint)
	var layer: Layer = Layer.new()
	layer.item = item
	layer.z_index = z_index
	layer.flush = flush
	layer.bone = bone
	layer.bone_name = bone_name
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
	var depths: PackedInt32Array = _depths(_layers)
	for index: int in _layers.size():
		var item: Node2D = _layers[index].item
		_show_at(item, depths[index])
		node.add_child(item)
	if node is CanvasGroup:
		_blending_reset = _create_blending_reset()
		node.add_child(_blending_reset)


## Draws everything on [param bone_name] just above [param z_index], keeping its own order.
func raise(bone_name: StringName, z_index: int) -> void:
	if _raised.get(bone_name) != z_index:
		_raised[bone_name] = z_index
		_restack()


## Returns the depth [param bone_name] was moved to, or [constant NOT_RAISED].
func get_raised(bone_name: StringName) -> int:
	return _raised.get(bone_name, NOT_RAISED)


## Puts what is on [param bone_name] back at its own depth.
func lower(bone_name: StringName) -> void:
	if _raised.erase(bone_name):
		_restack()


func _restack() -> void:
	var stacked: Array[Layer] = []
	for layer: Layer in _layers:
		if not _raised.has(layer.bone_name):
			stacked.append(layer)
	for bone_name: StringName in _raised:
		var place: int = stacked.size()
		while place > 0 and stacked[place - 1].z_index > _raised[bone_name]:
			place -= 1
		for layer: Layer in _layers:
			if layer.bone_name == bone_name:
				stacked.insert(place, layer)
				place += 1
	var depths: PackedInt32Array = _depths(stacked)
	for index: int in stacked.size():
		node.move_child(stacked[index].item, index)
		_show_at(stacked[index].item, depths[index])


## Marks everything drawn by [param item] with [param depth] for the style.
func _show_at(item: Node2D, depth: int) -> void:
	if not node is CanvasGroup:
		return
	item.material = _surface_at(depth)
	for child: Node in item.get_children():
		if child is PosedPaint:
			# It has a material of its own, which moves its points.
			(child as PosedPaint).set_value(&"depth", float(depth))
		elif child is Node2D:
			(child as Node2D).material = item.material


func _surface_at(depth: int) -> ShaderMaterial:
	if not _surfaces.has(depth):
		var surface: ShaderMaterial = ShaderMaterial.new()
		surface.shader = SURFACE_SHADER
		surface.set_shader_parameter(&"depth", float(depth))
		surface.set_shader_parameter(&"grit", _style.grit)
		surface.set_shader_parameter(&"grit_size", _style.grit_size)
		surface.set_shader_parameter(&"inherited_modulate", _shown_modulate)
		_surfaces[depth] = surface
	return _surfaces[depth]


## Returns the depth of each item, from 1 at the back. Characters with more parts than
## there are depths get some that share one.
func _depths(layers: Array[Layer]) -> PackedInt32Array:
	var depths: PackedInt32Array = []
	var depth: int = 0
	for layer: Layer in layers:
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


## Puts the reset over the character, whose parts have their origins in [param covered].
func _cover_with_reset(covered: Rect2) -> void:
	if _blending_reset == null:
		return
	covered = covered.grow(PART_REACH)
	_blending_reset.position = covered.position
	_blending_reset.scale = covered.size


## Moves the items that are fixed to a bone along with it, and keeps up with changes to the
## character's color. [param bones] are all bones, parents first. [param view] is given partway
## through a turn.
func follow_bones(bones: Array[Node2D], view: TurnView = null) -> void:
	if not _surfaces.is_empty():
		var color: Color = _inherited_modulate()
		if color != _shown_modulate:
			_shown_modulate = color
			for surface: ShaderMaterial in _surfaces.values():
				surface.set_shader_parameter(&"inherited_modulate", color)
			for paint: PosedPaint in _posed_paints:
				paint.set_value(&"inherited_modulate", color)
	# Where each bone is in rig space. The parent of a root bone is not in here.
	var places: Dictionary[Node, Transform2D] = {}
	for bone: Node2D in bones:
		places[bone] = places.get(bone.get_parent(), Transform2D.IDENTITY) * bone.transform
	var covered: Rect2 = Rect2()
	for layer: Layer in _layers:
		var spot: Transform2D = Transform2D.IDENTITY
		if layer.bone != null:
			spot = layer.on_bone
			if view != null:
				spot = spot.translated(view.views[layer.bone.name].shift_of(layer.center))
			spot = places[layer.bone] * spot
			layer.item.transform = spot
		if covered.has_area():
			covered = covered.expand(spot.origin)
		else:
			covered = Rect2(spot.origin, Vector2(0.001, 0.001))
	_cover_with_reset(covered)


## Leaves as much room around the character as the style draws outside it at the size it is
## seen now. The finish shader runs on every pixel of that room, so more would be wasted.
## Call it every frame, since a camera can zoom at any time.
func fit_to_view() -> void:
	var group: CanvasGroup = node as CanvasGroup
	if group == null:
		return
	var size: Vector2 = group.get_global_transform_with_canvas().get_scale().abs()
	var room: float = LEAST_ROOM + ceilf(_style.reach * maxf(size.x, size.y))
	if room != group.fit_margin:
		group.fit_margin = room


func _inherited_modulate() -> Color:
	var color: Color = node.modulate
	var item: CanvasItem = node
	while not item.top_level and item.get_parent() is CanvasItem:
		item = item.get_parent()
		color *= item.modulate
	return color
