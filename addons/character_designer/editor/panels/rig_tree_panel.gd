@tool
extends VBoxContainer
## Lists the character's bones as a tree, with the parts drawn on each bone beneath it.
## Selecting a row sends its resource to the Inspector. The buttons below draw new parts and
## copy, mirror and delete the selected one.

## Emitted when a row is picked. [param resource] is a bone, part, palette, rig or the character.
signal resource_selected(resource: Resource)
## Emitted when a part is about to be drawn, which only works in edit mode.
signal pen_requested

const EditHistory: GDScript = preload(
	"res://addons/character_designer/editor/tools/edit_history.gd"
)
const PartTool: GDScript = preload("res://addons/character_designer/editor/tools/part_tool.gd")

## Undo history to record changes in. Without one, changes are made directly.
var undo_redo: EditorUndoRedoManager
## The preview new parts are drawn in.
var preview: SubViewportContainer

var _tree: Tree
var _draw_button: Button
var _definition: CharacterDefinition
var _refresh_queued: bool = false


func _ready() -> void:
	var title: Label = Label.new()
	title.text = "Rig and parts"
	add_child(title)
	_tree = Tree.new()
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.hide_root = true
	_tree.item_selected.connect(_on_item_selected)
	add_child(_tree)
	var buttons: HFlowContainer = HFlowContainer.new()
	add_child(buttons)
	_draw_button = _add_button(
		buttons, "Draw part", "Draw the outline of a new part on the selected bone or part."
	)
	_draw_button.toggle_mode = true
	_draw_button.toggled.connect(_on_draw_toggled)
	_add_button(buttons, "Copy", "Add a copy of the selected part.").pressed.connect(_copy_part)
	(
		_add_button(
			buttons, "Other side", "Copy the selected part to the same limb on the other side."
		)
		. pressed
		. connect(_mirror_part)
	)
	_add_button(buttons, "Delete", "Delete the selected part.").pressed.connect(_delete_part)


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


## Pops the draw button out. Called when the pen is put down.
func release_pen() -> void:
	_draw_button.set_pressed_no_signal(false)


## Adds a part with the outline [param loop], in the preview's world, to the selected bone,
## or on top of the selected part.
func add_drawn_part(loop: PackedVector2Array) -> void:
	var selected: Resource = _selected_resource()
	var like: FilledPart = selected as FilledPart
	var bone_name: StringName = &""
	if selected is BodyPart:
		bone_name = (selected as BodyPart).bone_name
	elif selected is BoneDefinition:
		bone_name = (selected as BoneDefinition).name
	var bone: Node2D = preview.get_character().get_bone(bone_name)
	if bone == null:
		return
	var points: PackedVector2Array = bone.global_transform.affine_inverse() * loop
	preview.put_pen_down()
	_add_part("Draw part", PartTool.new_shape(_definition, bone_name, points, like))


func _add_button(parent: Control, text: String, hint: String) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.tooltip_text = hint
	parent.add_child(button)
	return button


func _on_draw_toggled(on: bool) -> void:
	if not on:
		preview.put_pen_down()
		return
	var selected: Resource = _selected_resource()
	if not (selected is BodyPart or selected is BoneDefinition):
		push_warning("Select the bone or part to draw the new part on first.")
		release_pen()
		return
	pen_requested.emit()
	preview.pick_pen_up(add_drawn_part, true)
	_draw_button.set_pressed_no_signal(true)


func _copy_part() -> void:
	if _selected_resource() is BodyPart:
		_add_part("Copy part", PartTool.copy_of(_selected_resource() as BodyPart))


func _mirror_part() -> void:
	if _selected_resource() is BodyPart:
		var copy: BodyPart = PartTool.mirrored(_definition, _selected_resource() as BodyPart)
		if copy != null:
			_add_part("Copy part to other side", copy)


func _add_part(action: String, part: BodyPart) -> void:
	var parts: Array[BodyPart] = _definition.parts.duplicate()
	parts.append(part)
	EditHistory.commit(undo_redo, action, _definition, [[_definition, &"parts", parts]])
	_refresh()
	select_resource(part)
	resource_selected.emit(part)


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
