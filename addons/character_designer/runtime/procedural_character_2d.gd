@tool
class_name ProceduralCharacter2D
extends Node2D
## Plays a [CharacterDefinition] in a scene.
##
## Builds one [Node2D] per bone and draws every part on its bone. The built nodes are
## internal: they are not saved into your scene and are rebuilt whenever the definition changes.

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

var _rig_root: Node2D
var _bones: Dictionary[StringName, Node2D] = {}
var _rebuild_queued: bool = false


func _ready() -> void:
	_rebuild()


## Returns the node for the bone called [param bone_name], or null.
func get_bone(bone_name: StringName) -> Node2D:
	return _bones.get(bone_name)


## Returns the names of all built bones, parents first.
func get_bone_names() -> Array[StringName]:
	return _bones.keys()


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
	_build_bones(definition.rig)
	_build_parts(definition.parts, definition.palette)
	rebuilt.emit()


func _clear() -> void:
	_bones.clear()
	if is_instance_valid(_rig_root):
		remove_child(_rig_root)
		_rig_root.queue_free()
	_rig_root = null


func _build_bones(rig: RigDefinition) -> void:
	for bone: BoneDefinition in rig.bones_parent_first():
		var node: Node2D = Node2D.new()
		node.name = bone.name
		node.position = bone.rest_position
		node.rotation = bone.rest_rotation
		var parent: Node2D = _rig_root if bone.is_root() else _bones[bone.parent_name]
		parent.add_child(node)
		_bones[bone.name] = node


func _build_parts(parts: Array[BodyPart], palette: Palette) -> void:
	for part: BodyPart in parts:
		if part == null:
			continue
		var bone: Node2D = get_bone(part.bone_name)
		if bone == null:
			push_warning("%s: part is attached to unknown bone '%s'." % [name, part.bone_name])
			continue
		var renderer: Node2D = _create_renderer(part, palette)
		if renderer != null:
			bone.add_child(renderer)


func _create_renderer(part: BodyPart, palette: Palette) -> Node2D:
	if part is ShapePart:
		var shape_renderer: ShapePartRenderer = ShapePartRenderer.new()
		shape_renderer.setup(part as ShapePart, palette)
		return shape_renderer
	if part is SpritePart:
		var sprite_renderer: SpritePartRenderer = SpritePartRenderer.new()
		sprite_renderer.setup(part as SpritePart)
		return sprite_renderer
	push_warning("%s: no renderer for part type %s." % [name, part.get_class()])
	return null
