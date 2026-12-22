@tool
extends VBoxContainer
## Quick ways to reshape a character: proportion sliders, and part kits that swap a
## whole head, hairstyle or torso in one click. Every change can be undone.
##
## The sliders work from the character as it was when they were last at 100%. Any other
## edit makes that the new starting point and sets the sliders back to 100%.

const ProportionTool: GDScript = preload(
	"res://addons/character_designer/editor/tools/proportion_tool.gd"
)
const KitPicture: GDScript = preload("res://addons/character_designer/editor/panels/kit_picture.gd")
## Folders searched for [PartKit]s, including their subfolders.
const KIT_FOLDERS: PackedStringArray = [
	"res://addons/character_designer/presets/kits", "res://characters/kits"
]
## Where kits made with "Save as kit" go, in a subfolder per group.
const SAVE_FOLDER: String = "res://characters/kits"
const SLIDERS: Dictionary[StringName, String] = {
	ProportionTool.HEAD: "Head size",
	ProportionTool.TORSO: "Torso length",
	ProportionTool.ARMS: "Arm length",
	ProportionTool.LEGS: "Leg length",
	ProportionTool.BUILD: "Thickness",
}

const LabeledPanel: GDScript = preload(
	"res://addons/character_designer/editor/panels/labeled_panel.gd"
)

## Undo history to record changes in. Without one, changes are made directly.
var undo_redo: EditorUndoRedoManager

var _definition: CharacterDefinition
var _sliders: Dictionary[StringName, HSlider] = {}
var _slider_rows: Dictionary[StringName, Array] = {}
## The character as it was with every slider at 100%.
var _base: Dictionary[Resource, Dictionary] = {}
## The character before the slider change that has not been recorded for undo yet.
var _before_change: Dictionary[Resource, Dictionary] = {}
var _dragging: bool = false
var _applying: bool = false
var _kit_list: VBoxContainer
var _save_group: OptionButton
var _save_name: LineEdit


func _ready() -> void:
	var proportions: PanelContainer = LabeledPanel.new("Proportions")
	add_child(proportions)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	proportions.content.add_child(grid)
	for group: StringName in SLIDERS:
		_add_slider(grid, group)
	var reset: Button = Button.new()
	reset.text = "Back to 100%"
	reset.pressed.connect(_reset_sliders)
	proportions.content.add_child(reset)
	var kits: PanelContainer = LabeledPanel.new("Part kits")
	kits.fill_height()
	add_child(kits)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	kits.content.add_child(scroll)
	_kit_list = VBoxContainer.new()
	_kit_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_kit_list)
	_add_save_row()
	visibility_changed.connect(_refresh_kits)


## Shows [param definition].
func set_definition(definition: CharacterDefinition) -> void:
	if _definition != null and _definition.changed.is_connected(_on_definition_changed):
		_definition.changed.disconnect(_on_definition_changed)
	_definition = definition
	_definition.changed.connect(_on_definition_changed)
	_on_definition_changed()
	_refresh_kits()


func _add_title(text: String) -> void:
	var title: Label = Label.new()
	title.text = text
	add_child(title)


func _add_slider(grid: GridContainer, group: StringName) -> void:
	var label: Label = Label.new()
	label.text = SLIDERS[group]
	grid.add_child(label)
	var slider: HSlider = HSlider.new()
	slider.min_value = 50.0
	slider.max_value = 200.0
	slider.step = 1.0
	slider.value = 100.0
	slider.custom_minimum_size.x = 100
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_child(slider)
	var amount: Label = Label.new()
	amount.text = "100%"
	amount.custom_minimum_size.x = 40
	grid.add_child(amount)
	slider.value_changed.connect(
		func(value: float) -> void:
			amount.text = "%d%%" % value
			_on_slider_changed()
	)
	slider.drag_started.connect(func() -> void: _dragging = true)
	slider.drag_ended.connect(
		func(_changed: bool) -> void:
			_dragging = false
			_record_change()
	)
	_sliders[group] = slider
	_slider_rows[group] = [label, slider, amount]


func _on_definition_changed() -> void:
	if _applying:
		return
	_base = {}
	for group: StringName in _sliders:
		_sliders[group].set_value_no_signal(100.0)
		_slider_rows[group][2].text = "100%"
		var usable: bool = ProportionTool.has_group(_definition.rig, group)
		for control: Control in _slider_rows[group]:
			control.visible = usable
	_refresh_save_groups()


func _on_slider_changed() -> void:
	if _definition == null or _definition.rig == null:
		return
	if _base.is_empty():
		_base = ProportionTool.capture(_definition)
	if _before_change.is_empty():
		_before_change = ProportionTool.capture(_definition)
	var factors: Dictionary[StringName, float] = {}
	for group: StringName in _sliders:
		factors[group] = _sliders[group].value / 100.0
	_applying = true
	ProportionTool.apply(_definition, _base, factors)
	_applying = false
	if not _dragging:
		_record_change()


func _reset_sliders() -> void:
	for slider: HSlider in _sliders.values():
		slider.set_value_no_signal(100.0)
	_on_slider_changed()
	for group: StringName in _slider_rows:
		_slider_rows[group][2].text = "100%"


## Records the slider change made since the last one as a single undo step.
func _record_change() -> void:
	if _before_change.is_empty():
		return
	var before: Dictionary[Resource, Dictionary] = _before_change
	_before_change = {}
	if undo_redo == null:
		return
	_applying = true
	undo_redo.create_action("Change proportions", UndoRedo.MERGE_DISABLE, _definition)
	for resource: Resource in before:
		for property: StringName in before[resource]:
			undo_redo.add_do_property(resource, property, resource.get(property))
			undo_redo.add_undo_property(resource, property, before[resource][property])
	undo_redo.commit_action()
	_applying = false


func _refresh_kits() -> void:
	if _kit_list == null or _definition == null or not is_visible_in_tree():
		return
	for child: Node in _kit_list.get_children():
		_kit_list.remove_child(child)
		child.queue_free()
	var kits: Dictionary[StringName, Array] = _find_kits()
	var groups: Array[StringName] = kits.keys()
	groups.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for group: StringName in groups:
		var label: Label = Label.new()
		label.text = String(group).capitalize()
		_kit_list.add_child(label)
		var buttons: HFlowContainer = HFlowContainer.new()
		_kit_list.add_child(buttons)
		for kit: PartKit in kits[group]:
			buttons.add_child(_make_kit_button(kit))


func _refresh_save_groups() -> void:
	var groups: Array[StringName] = _groups_in_character()
	var chosen: String = (
		_save_group.get_item_text(_save_group.selected) if _save_group.selected >= 0 else ""
	)
	_save_group.clear()
	for group: StringName in groups:
		_save_group.add_item(String(group))
		if String(group) == chosen:
			_save_group.select(_save_group.item_count - 1)


func _make_kit_button(kit: PartKit) -> Button:
	var button: Button = Button.new()
	button.text = kit.display_name if kit.display_name != "" else kit.resource_path.get_file()
	if not kit.parts.is_empty():
		var picture: SubViewport = KitPicture.new()
		picture.kit = kit
		picture.wearer = _definition
		button.add_child(picture)
		button.icon = picture.get_texture()
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	var missing: Array[StringName] = kit.find_missing_bones(_definition.rig)
	if missing.is_empty():
		button.tooltip_text = "Put this %s on the character." % String(kit.group)
	elif missing.size() == kit.parts.size():
		button.disabled = true
		button.tooltip_text = "Needs bones this character does not have: %s" % ", ".join(missing)
	else:
		button.tooltip_text = "Parts on these missing bones are left out: %s" % ", ".join(missing)
	button.pressed.connect(_put_on.bind(kit))
	return button


func _put_on(kit: PartKit) -> void:
	var parts: Array[BodyPart] = kit.swap_into(_definition.parts, _definition.rig)
	var palette: Palette = _definition.palette
	var colors: Dictionary[StringName, Color] = kit.add_missing_colors(palette.colors)
	if undo_redo == null:
		_definition.parts = parts
		if kit.group == PartKit.WEAPON_GROUP:
			_definition.weapon = kit.weapon
		palette.colors = colors
		return
	undo_redo.create_action("Put on %s" % kit.display_name, UndoRedo.MERGE_DISABLE, _definition)
	undo_redo.add_do_property(_definition, &"parts", parts)
	undo_redo.add_undo_property(_definition, &"parts", _definition.parts)
	if kit.group == PartKit.WEAPON_GROUP:
		undo_redo.add_do_property(_definition, &"weapon", kit.weapon)
		undo_redo.add_undo_property(_definition, &"weapon", _definition.weapon)
	undo_redo.add_do_property(palette, &"colors", colors)
	undo_redo.add_undo_property(palette, &"colors", palette.colors)
	undo_redo.commit_action()


## Returns the kits found in [constant KIT_FOLDERS] for the character's body, by their
## [member PartKit.group].
func _find_kits() -> Dictionary[StringName, Array]:
	var kits: Dictionary[StringName, Array] = {}
	var body: StringName = _definition.rig.body if _definition.rig != null else &""
	var paths: PackedStringArray = []
	for folder: String in KIT_FOLDERS:
		_collect_resources(folder, paths)
	paths.sort()
	for path: String in paths:
		var kit: PartKit = load(path) as PartKit
		if kit != null and kit.group != &"" and kit.body == body:
			if not kits.has(kit.group):
				kits[kit.group] = []
			kits[kit.group].append(kit)
	return kits


func _collect_resources(folder: String, into: PackedStringArray) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for file: String in DirAccess.get_files_at(folder):
		if file.get_extension() == "tres":
			into.append(folder.path_join(file))
	for subfolder: String in DirAccess.get_directories_at(folder):
		_collect_resources(folder.path_join(subfolder), into)


func _groups_in_character() -> Array[StringName]:
	var groups: Array[StringName] = []
	for part: BodyPart in _definition.parts:
		if part != null and part.group != &"" and not groups.has(part.group):
			groups.append(part.group)
	groups.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return groups


func _add_save_row() -> void:
	var group: PanelContainer = LabeledPanel.new("Save your own kit")
	add_child(group)
	var row: HBoxContainer = HBoxContainer.new()
	group.content.add_child(row)
	_save_group = OptionButton.new()
	_save_group.tooltip_text = "Which group of the character's parts to save."
	row.add_child(_save_group)
	_save_name = LineEdit.new()
	_save_name.placeholder_text = "kit name"
	_save_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_save_name)
	var save: Button = Button.new()
	save.text = "Save as kit"
	save.tooltip_text = "Save these parts so any character can put them on."
	save.pressed.connect(_save_kit)
	row.add_child(save)


func _save_kit() -> void:
	var kit_name: String = _save_name.text.strip_edges()
	if _save_group.selected < 0 or kit_name == "":
		return
	var group: StringName = StringName(_save_group.get_item_text(_save_group.selected))
	var kit: PartKit = PartKit.from_character(_definition, group, kit_name)
	var folder: String = SAVE_FOLDER.path_join(String(group))
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join(kit_name.to_snake_case() + ".tres")
	if ResourceSaver.save(kit, path) != OK:
		push_warning("Could not save the kit to %s." % path)
		return
	_save_name.clear()
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()
	_refresh_kits()
