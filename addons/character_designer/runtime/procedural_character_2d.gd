@tool
class_name ProceduralCharacter2D
extends Node2D
## Plays a [CharacterDefinition] in a scene.
##
## Builds one [Node2D] per bone, draws every part on its bone and animates the bones with
## the definition's [MotionSet]. The built nodes are internal: they are not saved into your
## scene and are rebuilt whenever the definition changes.
##
## Make it a child of a [CharacterBody2D] and it follows that body automatically. Without
## a body, set the fields of [member motion] yourself each frame.

## Emitted after the bones and parts have been rebuilt.
signal rebuilt

## The character to show.
@export var definition: CharacterDefinition:
	set(value):
		if definition != null and definition.changed.is_connected(_queue_rebuild):
			definition.changed.disconnect(_queue_rebuild)
		definition = value
		if definition != null:
			definition.changed.connect(_queue_rebuild)
		_queue_rebuild()

## Draws the character in this style instead of its own.
@export var style_override: ArtStyle:
	set(value):
		if style_override != null and style_override.changed.is_connected(_queue_rebuild):
			style_override.changed.disconnect(_queue_rebuild)
		style_override = value
		if style_override != null:
			style_override.changed.connect(_queue_rebuild)
		_queue_rebuild()

## Body to follow. Left empty, the parent is used if it is a [CharacterBody2D].
@export var body: CharacterBody2D

## Animate in the editor too, so changes can be judged while editing.
@export var animate_in_editor: bool = true

## Animate on every physics frame. Turn off to drive the animation yourself with [method animate].
@export var auto_animate: bool = true

## Replaces the physics raycast used to find the ground under the feet. Same form as
## [member MotionContext.ground_probe]. The designer uses it for its playground.
var ground_probe_override: Callable

## Draws only this part, or every part for null. The designer uses it to paint on parts that
## are behind others.
var only_part: BodyPart:
	set(value):
		if value != only_part:
			only_part = value
			_queue_rebuild()

## What the character is doing. Filled from [member body] every physics frame when there is one.
var motion: MotionInput:
	get:
		return _context.input

var _rig_root: Node2D
var _bones: Dictionary[StringName, Node2D] = {}
## Parts that follow several bones or move on their own, updated after each pose.
var _posed_parts: Array[PosedPartRenderer] = []
var _layers: PartLayers
var _layer_states: Dictionary[MotionLayer, RefCounted] = {}
var _context: MotionContext = MotionContext.new()
var _pose: Pose = Pose.new()
var _turn_view: TurnView = TurnView.new()
var _rebuild_queued: bool = false


func _ready() -> void:
	if body == null and get_parent() is CharacterBody2D:
		body = get_parent() as CharacterBody2D
	_rebuild()


func _physics_process(delta: float) -> void:
	if not auto_animate or (Engine.is_editor_hint() and not animate_in_editor):
		return
	if body != null and not Engine.is_editor_hint():
		_context.input.read_body(body)
	animate(delta)


## Runs every motion layer for [param delta] seconds and moves the bones.
## Called automatically each physics frame.
func animate(delta: float) -> void:
	if _rig_root == null or definition.motion_set == null:
		return
	var rig_scale: float = absf(global_scale.x)
	_context.ground_probe = _pick_ground_probe()
	var previous_facing: int = _context.facing
	_context.update(definition.motion_set, delta, rig_scale, _rig_root.global_transform)
	_rig_root.scale = Vector2(_context.facing, 1.0)
	_context.rig_to_world = _rig_root.global_transform

	_pose.reset()
	for layer: MotionLayer in definition.motion_set.layers:
		if layer != null and layer.enabled:
			layer.apply(_pose, _context, _get_layer_state(layer))
	_apply_pose()
	if _context.facing != previous_facing:
		# Turn around in one frame; with physics interpolation on, the flip would
		# otherwise be drawn squashed flat in between.
		_rig_root.reset_physics_interpolation()
	for part: PosedPartRenderer in _posed_parts:
		part.update_pose(_bones, _context)
	if _context.is_turning():
		_show_turn()


## Returns the node for the bone called [param bone_name], or null.
func get_bone(bone_name: StringName) -> Node2D:
	return _bones.get(bone_name)


## Returns the names of all built bones, parents first.
func get_bone_names() -> Array[StringName]:
	return _bones.keys()


## Returns 1 when facing right and -1 when facing left.
func get_facing() -> int:
	return _context.facing


## Puts every bone back in its rest pose, facing right. The designer uses it while editing.
func show_rest_pose() -> void:
	if _rig_root == null:
		return
	_pose.reset()
	_rig_root.scale = Vector2.ONE
	_apply_pose()
	_rig_root.scale = Vector2.ONE
	for part: PosedPartRenderer in _posed_parts:
		part.show_rest(_bones)


## Returns the node that holds the bones. Its transform maps rig space to the scene.
func get_rig_root() -> Node2D:
	return _rig_root


## Returns the current pose: the changes applied on top of the rest pose this frame.
func get_pose() -> Pose:
	return _pose


func _pick_ground_probe() -> Callable:
	if ground_probe_override.is_valid():
		return ground_probe_override
	if Engine.is_editor_hint():
		return Callable()
	return _physics_ground_probe


func _physics_ground_probe(from: Vector2, to: Vector2, mask: int) -> Dictionary:
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(from, to, mask)
	if body != null:
		query.exclude = [body.get_rid()]
	return get_world_2d().direct_space_state.intersect_ray(query)


func _get_layer_state(layer: MotionLayer) -> RefCounted:
	if not _layer_states.has(layer):
		_layer_states[layer] = layer.create_state()
	return _layer_states[layer]


func _apply_pose() -> void:
	_rig_root.scale = Vector2(_context.facing, 1.0) * _pose.body_scale
	for bone: BoneDefinition in _context.bones_parent_first:
		var node: Node2D = _bones[bone.name]
		node.rotation = bone.rest_rotation + _pose.get_rotation(bone.name)
		node.position = bone.rest_position + _pose.get_offset(bone.name)
		node.scale = _pose.get_scale(bone.name)
		node.skew = 0.0
	_layers.follow_bones(_rig_root)


## Draws the finished pose partway through a turn. Only the drawing changes: cloth and other
## physics have already moved with the pose as it was.
func _show_turn() -> void:
	_turn_view.look(
		_context.bones_parent_first,
		_pose,
		_context.body_turn,
		_context.head_turn,
		definition.motion_set.turn_leaders
	)
	for part: PosedPartRenderer in _posed_parts:
		part.before_turn(_bones)
	_turn_view.apply_to(_bones, _context.bones_parent_first, _pose)
	_layers.follow_bones(_rig_root, _turn_view)
	for part: PosedPartRenderer in _posed_parts:
		part.show_turn(_bones, _turn_view)


func _queue_rebuild() -> void:
	if _rebuild_queued or not is_inside_tree():
		return
	_rebuild_queued = true
	_rebuild.call_deferred()


func _rebuild() -> void:
	_rebuild_queued = false
	_clear()
	if definition == null or definition.rig == null:
		return
	var problems: PackedStringArray = definition.rig.validate()
	if not problems.is_empty():
		for problem: String in problems:
			push_warning("%s: %s" % [name, problem])
		return
	_rig_root = Node2D.new()
	_rig_root.name = "Rig"
	add_child(_rig_root, false, Node.INTERNAL_MODE_BACK)
	_context.rig = definition.rig
	_context.bones_parent_first = definition.rig.bones_parent_first()
	_build_bones()
	_build_parts(definition)
	_layers.follow_bones(_rig_root)
	for part: PosedPartRenderer in _posed_parts:
		part.show_rest(_bones)
	rebuilt.emit()


func _clear() -> void:
	_bones.clear()
	_posed_parts.clear()
	_layer_states.clear()
	if is_instance_valid(_rig_root):
		remove_child(_rig_root)
		_rig_root.queue_free()
	_rig_root = null
	_layers = null


func _build_bones() -> void:
	for bone: BoneDefinition in _context.bones_parent_first:
		var node: Node2D = Node2D.new()
		node.name = bone.name
		node.position = bone.rest_position
		node.rotation = bone.rest_rotation
		var parent: Node2D = _rig_root if bone.is_root() else _bones[bone.parent_name]
		parent.add_child(node)
		_bones[bone.name] = node


func _build_parts(built: CharacterDefinition) -> void:
	var rest: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		_context.bones_parent_first, null
	)
	var style: ArtStyle = style_override if style_override != null else built.style
	_layers = PartLayers.new(style)
	for part: BodyPart in built.parts:
		if part == null or (only_part != null and part != only_part):
			continue
		var bone: Node2D = get_bone(part.bone_name)
		if bone == null:
			push_warning("%s: part is attached to unknown bone '%s'." % [name, part.bone_name])
			continue
		var posed: PosedPartRenderer = _create_posed_renderer(part, built, rest, style)
		if posed != null:
			_layers.add(posed, part.z_index, part.flush)
			if posed is ClothPartRenderer and posed.get_front() != null:
				_layers.add(posed.get_front(), (part as ClothPart).front_z_index)
			_posed_parts.append(posed)
			continue
		var renderer: Node2D = _create_renderer(part, built.palette, style)
		if renderer != null:
			_layers.add(renderer, part.z_index, part.flush, bone)
	_layers.finish(_reach_of(rest))
	_rig_root.add_child(_layers.node)


## Returns about where a character with its bones at [param rest] is: around all of them, with
## room for its movements.
func _reach_of(rest: Dictionary[StringName, Transform2D]) -> Rect2:
	var reach: Rect2 = Rect2()
	for place: Transform2D in rest.values():
		reach = reach.expand(place.origin)
	return reach.grow(maxf(reach.size.x, reach.size.y) * 0.25)


## Returns a renderer for parts that are drawn in rig space, or null for other parts.
func _create_posed_renderer(
	part: BodyPart,
	built: CharacterDefinition,
	rest: Dictionary[StringName, Transform2D],
	style: ArtStyle
) -> PosedPartRenderer:
	if part is BendPart:
		var bend_renderer: BendPartRenderer = BendPartRenderer.new()
		bend_renderer.setup(part as BendPart, built, rest, style)
		return bend_renderer
	if part is ClothPart:
		var cloth_renderer: ClothPartRenderer = ClothPartRenderer.new()
		cloth_renderer.setup(part as ClothPart, built, rest, style)
		return cloth_renderer
	return null


func _create_renderer(part: BodyPart, palette: Palette, style: ArtStyle) -> Node2D:
	if part is ShapePart:
		var shape_renderer: ShapePartRenderer = ShapePartRenderer.new()
		shape_renderer.setup(part as ShapePart, palette, style)
		return shape_renderer
	if part is SpritePart:
		var sprite_renderer: SpritePartRenderer = SpritePartRenderer.new()
		sprite_renderer.setup(part as SpritePart)
		return sprite_renderer
	push_warning("%s: no renderer for part type %s." % [name, part.get_class()])
	return null
