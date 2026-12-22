@tool
extends VBoxContainer
## The motion layer stack: tick to enable, select to edit in the Inspector,
## reorder, add and remove layers. Every change can be undone.

## Emitted when the motion set or a layer is picked.
signal resource_selected(resource: Resource)

const LabeledPanel: GDScript = preload(
	"res://addons/character_designer/editor/panels/labeled_panel.gd"
)

## Undo history to record changes in. Without one, changes are made directly.
var undo_redo: EditorUndoRedoManager

var _tree: Tree
var _add_menu: MenuButton
var _motion_set: MotionSet
var _layer_scripts: Dictionary[String, String] = {}
var _refresh_queued: bool = false


func _ready() -> void:
	var group: PanelContainer = LabeledPanel.new("Motion layers (run top to bottom)")
	group.fill_height()
	add_child(group)
	_tree = Tree.new()
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.hide_root = true
	_tree.item_selected.connect(_on_item_selected)
	_tree.item_edited.connect(_on_item_edited)
	group.content.add_child(_tree)
	var buttons: HBoxContainer = HBoxContainer.new()
	group.content.add_child(buttons)
	_add_menu = MenuButton.new()
	_add_menu.text = "Add"
	_add_menu.flat = false
	_add_menu.about_to_popup.connect(_fill_add_menu)
	_add_menu.get_popup().index_pressed.connect(_on_add_pressed)
	buttons.add_child(_add_menu)
	_add_button(buttons, "Up", _move_selected.bind(-1))
	_add_button(buttons, "Down", _move_selected.bind(1))
	_add_button(buttons, "Remove", _remove_selected)


## Shows the layers of [param motion_set].
func set_motion_set(motion_set: MotionSet) -> void:
	if _motion_set != null and _motion_set.changed.is_connected(_queue_refresh):
		_motion_set.changed.disconnect(_queue_refresh)
	_motion_set = motion_set
	if _motion_set != null:
		_motion_set.changed.connect(_queue_refresh)
	_refresh()


func _add_button(parent: Control, label: String, action: Callable) -> void:
	var button: Button = Button.new()
	button.text = label
	button.pressed.connect(action)
	parent.add_child(button)


## Refreshes at the end of the frame. A tree cannot be filled while it handles a click, and
## ticking a layer changes the motion set in the middle of one.
func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh.call_deferred()


func _refresh() -> void:
	_refresh_queued = false
	var selected_index: int = _selected_layer_index()
	_tree.clear()
	var root: TreeItem = _tree.create_item()
	if _motion_set == null:
		return
	var settings: TreeItem = _tree.create_item(root)
	settings.set_text(0, "Speeds and blending")
	settings.set_metadata(0, _motion_set)
	for index: int in _motion_set.layers.size():
		var layer: MotionLayer = _motion_set.layers[index]
		if layer == null:
			continue
		var row: TreeItem = _tree.create_item(root)
		row.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
		row.set_editable(0, true)
		row.set_checked(0, layer.enabled)
		row.set_text(0, _layer_label(layer))
		row.set_metadata(0, layer)
		if index == selected_index:
			# Nothing new was picked, so what is open in the Inspector stays.
			_tree.set_block_signals(true)
			row.select(0)
			_tree.set_block_signals(false)


func _layer_label(layer: MotionLayer) -> String:
	if layer.resource_name != "":
		return layer.resource_name
	var script: Script = layer.get_script()
	return script.get_global_name() if script != null else "Layer"


func _selected_layer_index() -> int:
	var row: TreeItem = _tree.get_selected() if _tree != null else null
	if row == null or _motion_set == null:
		return -1
	return _motion_set.layers.find(row.get_metadata(0))


func _on_item_selected() -> void:
	var row: TreeItem = _tree.get_selected()
	if row != null:
		resource_selected.emit(row.get_metadata(0))


func _on_item_edited() -> void:
	var row: TreeItem = _tree.get_edited()
	var layer: MotionLayer = row.get_metadata(0) as MotionLayer
	if layer == null:
		return
	_commit("Toggle motion layer", layer, &"enabled", layer.enabled, row.is_checked(0))


func _move_selected(step: int) -> void:
	var index: int = _selected_layer_index()
	var target: int = index + step
	if index < 0 or target < 0 or target >= _motion_set.layers.size():
		return
	var reordered: Array[MotionLayer] = _motion_set.layers.duplicate()
	var layer: MotionLayer = reordered.pop_at(index)
	reordered.insert(target, layer)
	_commit("Move motion layer", _motion_set, &"layers", _motion_set.layers, reordered)


func _remove_selected() -> void:
	var index: int = _selected_layer_index()
	if index < 0:
		return
	var remaining: Array[MotionLayer] = _motion_set.layers.duplicate()
	remaining.remove_at(index)
	_commit("Remove motion layer", _motion_set, &"layers", _motion_set.layers, remaining)


func _fill_add_menu() -> void:
	var popup: PopupMenu = _add_menu.get_popup()
	popup.clear()
	_layer_scripts = _find_layer_scripts()
	var names: Array[String] = _layer_scripts.keys()
	names.sort()
	for layer_name: String in names:
		popup.add_item(layer_name)


## Returns every global class that extends [MotionLayer], mapped to its script path.
func _find_layer_scripts() -> Dictionary[String, String]:
	var bases: Dictionary[StringName, StringName] = {}
	var paths: Dictionary[StringName, String] = {}
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		bases[entry["class"]] = entry["base"]
		paths[entry["class"]] = entry["path"]
	var found: Dictionary[String, String] = {}
	for class_title: StringName in bases:
		var base: StringName = bases[class_title]
		while base != &"":
			if base == &"MotionLayer":
				found[String(class_title)] = paths[class_title]
				break
			base = bases.get(base, &"")
	return found


func _on_add_pressed(index: int) -> void:
	if _motion_set == null:
		return
	var layer_name: String = _add_menu.get_popup().get_item_text(index)
	var layer: MotionLayer = load(_layer_scripts[layer_name]).new()
	layer.resource_name = layer_name.trim_suffix("Layer").capitalize()
	var grown: Array[MotionLayer] = _motion_set.layers.duplicate()
	grown.append(layer)
	_commit("Add motion layer", _motion_set, &"layers", _motion_set.layers, grown)


func _commit(
	action: String, target: Object, property: StringName, old: Variant, new: Variant
) -> void:
	if undo_redo == null:
		target.set(property, new)
		return
	undo_redo.create_action(action, UndoRedo.MERGE_DISABLE, target)
	undo_redo.add_do_property(target, property, new)
	undo_redo.add_undo_property(target, property, old)
	undo_redo.commit_action()
