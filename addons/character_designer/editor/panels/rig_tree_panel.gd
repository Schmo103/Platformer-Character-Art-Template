@tool
extends VBoxContainer
## Lists the character's bones as a tree, with the parts drawn on each bone beneath it.
## Selecting a row sends its resource to the Inspector. The buttons below copy,
## mirror and delete the selected part.

## Emitted when a row is picked. [param resource] is a bone, part, palette, rig or the character.
signal resource_selected(resource: Resource)

const EditHistory: GDScript = preload(
	"res://addons/character_designer/editor/tools/edit_history.gd"
)
const LabeledPanel: GDScript = preload(
	"res://addons/character_designer/editor/panels/labeled_panel.gd"
)
const PartTool: GDScript = preload("res://addons/character_designer/editor/tools/part_tool.gd")

## Undo history to record changes in. Without one, changes are made directly.
var undo_redo: EditorUndoRedoManager

var _tree: Tree
var _definition: CharacterDefinition
var _refresh_queued: bool = false


func _ready() -> void:
	var group: PanelContainer = LabeledPanel.new("Rig and parts")
	group.fill_height()
	add_child(group)
	_tree = Tree.new()
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.hide_root = true
	_tree.item_selected.connect(_on_item_selected)
	group.content.add_child(_tree)
	var buttons: HFlowContainer = HFlowContainer.new()
	group.content.add_child(buttons)
	LabeledPanel.add_button(buttons, "Copy", "Add a copy of the selected part.", _copy_part)
	LabeledPanel.add_button(
		buttons,
		"Other side",
		"Copy the selected part to the same limb on the other side.",
		_mirror_part
	)
	LabeledPanel.add_button(buttons, "Delete", "Delete the selected part.", _delete_part)


## Shows [param definition]. The tree refreshes itself when the definition changes.
func set_definition(definition: CharacterDefinition) -> void:
	if _definition != null and _definition.changed.is_connected(_queue_refresh):
		_definition.changed.disconnect(_queue_refresh)
	_definition = definition
	if _definition != null:
		_definition.changed.connect(_queue_refresh)
	_refresh()


## Selects the row for [param resource] without sending it back out.
func select_resource(resource: Resource) -> void:
	set_block_signals(true)
	_tree.deselect_all()
	_reselect(_tree.get_root(), resource)
	set_block_signals(false)


## Adds [param part] to the character and selects it, as an undo step named [param action].
func add_part(part: BodyPart, action: String) -> void:
	var parts: Array[BodyPart] = _definition.parts.duplicate()
	parts.append(part)
	EditHistory.commit(undo_redo, action, _definition, [[_definition, &"parts", parts]])
	_refresh()
	select_resource(part)
	resource_selected.emit(part)


func _copy_part() -> void:
	if _selected_resource() is BodyPart:
		add_part(PartTool.copy_of(_selected_resource() as BodyPart), "Copy part")


func _mirror_part() -> void:
	if _selected_resource() is BodyPart:
		var copy: BodyPart = PartTool.mirrored(_definition, _selected_resource() as BodyPart)
		if copy != null:
			add_part(copy, "Copy part to other side")


func _delete_part() -> void:
	var part: BodyPart = _selected_resource() as BodyPart
	if part == null:
		return
	var parts: Array[BodyPart] = _definition.parts.duplicate()
	parts.erase(part)
	EditHistory.commit(undo_redo, "Delete part", _definition, [[_definition, &"parts", parts]])
	resource_selected.emit(_definition)


func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh.call_deferred()


func _refresh() -> void:
	_refresh_queued = false
	var selected: Resource = _selected_resource()
	_tree.clear()
	var root: TreeItem = _tree.create_item()
	if _definition == null:
		return
	_add_row(root, _definition.display_name, "CharacterBody2D", _definition)
	if _definition.palette != null:
		_add_row(root, "Palette", "Paint", _definition.palette)
	if _definition.rig == null:
		return
	var rig_row: TreeItem = _add_row(root, "Rig", "Skeleton2D", _definition.rig)
	var rows: Dictionary[StringName, TreeItem] = {}
	for bone: BoneDefinition in _definition.rig.bones_parent_first():
		var parent_row: TreeItem = rig_row if bone.is_root() else rows[bone.parent_name]
		rows[bone.name] = _add_row(parent_row, String(bone.name), "Bone2D", bone)
	for part: BodyPart in _definition.parts:
		if part != null and rows.has(part.bone_name):
			var label: String = part.resource_name if part.resource_name != "" else "Part"
			_add_row(rows[part.bone_name], label, _part_icon(part), part)
	_reselect(root, selected)


func _add_row(
	parent: TreeItem, label: String, icon_name: StringName, resource: Resource
) -> TreeItem:
	var row: TreeItem = _tree.create_item(parent)
	row.set_text(0, label)
	row.set_metadata(0, resource)
	if Engine.is_editor_hint() and has_theme_icon(icon_name, &"EditorIcons"):
		row.set_icon(0, get_theme_icon(icon_name, &"EditorIcons"))
	return row


func _part_icon(part: BodyPart) -> StringName:
	return &"Sprite2D" if part is SpritePart else &"Polygon2D"


func _selected_resource() -> Resource:
	var row: TreeItem = _tree.get_selected() if _tree != null else null
	return row.get_metadata(0) if row != null else null


func _reselect(row: TreeItem, resource: Resource) -> void:
	if resource == null:
		return
	for child: TreeItem in row.get_children():
		if child.get_metadata(0) == resource:
			child.select(0)
			return
		_reselect(child, resource)


func _on_item_selected() -> void:
	var resource: Resource = _selected_resource()
	if resource != null:
		resource_selected.emit(resource)
