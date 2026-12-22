@tool
extends VBoxContainer
## Quick ways to reshape a character: "Surprise me", which makes up a new one, proportion
## sliders, and part kits that swap a whole head, hairstyle or tail in one click. Every change
## can be undone.
##
## The sliders work from the character as it was when they were last at 100%. Any other
## edit makes that the new starting point and sets the sliders back to 100%.

const ProportionTool: GDScript = preload(
	"res://addons/character_designer/editor/tools/proportion_tool.gd"
)
const KitPicture: GDScript = preload("res://addons/character_designer/editor/panels/kit_picture.gd")
const KitLibrary: GDScript = preload("res://addons/character_designer/editor/tools/kit_library.gd")
const CharacterMixer: GDScript = preload(
	"res://addons/character_designer/editor/tools/character_mixer.gd"
)
## Where kits made with "Save as kit" go, in a subfolder per group.
const SAVE_FOLDER: String = "res://characters/kits"
const SLIDERS: Dictionary[StringName, String] = {
	ProportionTool.HEAD: "Head size",
	ProportionTool.TORSO: "Torso length",
	ProportionTool.ARMS: "Arm length",
	ProportionTool.LEGS: "Leg length",
	ProportionTool.BUILD: "Thickness",
	ProportionTool.SHOULDERS: "Shoulder width",
	ProportionTool.HIPS: "Hip width",
	ProportionTool.HANDS: "Hand size",
	ProportionTool.FEET: "Foot length",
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
## Holds every group of controls, one below the other.
var _column: VBoxContainer
## Buttons to pick the group whose kits are shown.
var _group_buttons: HFlowContainer
var _kit_buttons: HFlowContainer
var _lock: CheckBox
var _shown_group: StringName = &"head"
## Groups that "Surprise me" leaves alone.
var _locked: Array[StringName] = []
var _mix_colors: CheckBox
var _mix_build: CheckBox
var _dice: RandomNumberGenerator = RandomNumberGenerator.new()
var _save_group: OptionButton
var _save_name: LineEdit


func _ready() -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_column = VBoxContainer.new()
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_column)
	_add_mix_row()
	_add_kits()
	_add_proportions()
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


func _add_mix_row() -> void:
	var group: PanelContainer = LabeledPanel.new("New character")
	_column.add_child(group)
	var row: HBoxContainer = HBoxContainer.new()
	group.content.add_child(row)
	LabeledPanel.add_button(
		row,
		"Surprise me",
		"Make up a new character from the part kits. Undo brings the old one back.",
		_surprise
	)
	_mix_colors = _add_check(row, "Colors", "Also pick new colors.")
	_mix_build = _add_check(
		row, "Body", "Also pick a new build. It stays as it is while any kind of part is kept."
	)


func _add_check(row: HBoxContainer, text: String, hint: String) -> CheckBox:
	var check: CheckBox = CheckBox.new()
	check.text = text
	check.tooltip_text = hint
	check.button_pressed = true
	row.add_child(check)
	return check


## Makes up a new character, as a single undo step.
func _surprise() -> void:
	if _definition == null or _definition.rig == null or _definition.palette == null:
		return
	var mixed: CharacterDefinition = _definition.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)
	mixed.rig = _definition.rig.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	mixed.palette = _definition.palette.duplicate()
	var kits: Dictionary[StringName, Array] = KitLibrary.find_kits(_definition.rig.body)
	CharacterMixer.mix(
		mixed, kits, _locked, _mix_colors.button_pressed, _mix_build.button_pressed, _dice
	)
	_commit(
		"Surprise me",
		{
			_definition:
			{
				&"parts": mixed.parts,
				&"own_layers": mixed.own_layers,
				&"weapon": mixed.weapon,
			},
			_definition.rig: {&"bones": mixed.rig.bones},
			_definition.palette: {&"colors": mixed.palette.colors},
		}
	)


func _add_kits() -> void:
	var kits: PanelContainer = LabeledPanel.new("Part kits")
	_column.add_child(kits)
	_group_buttons = HFlowContainer.new()
	kits.content.add_child(_group_buttons)
	_lock = CheckBox.new()
	_lock.toggled.connect(_on_lock_toggled)
	kits.content.add_child(_lock)
	_kit_buttons = HFlowContainer.new()
	kits.content.add_child(_kit_buttons)


func _add_proportions() -> void:
	var proportions: PanelContainer = LabeledPanel.new("Proportions")
	_column.add_child(proportions)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	proportions.content.add_child(grid)
	for group: StringName in SLIDERS:
		_add_slider(grid, group)
	var reset: Button = Button.new()
	reset.text = "Back to 100%"
	reset.pressed.connect(_reset_sliders)
	proportions.content.add_child(reset)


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
	if _kit_buttons == null or _definition == null or not is_visible_in_tree():
		return
	var kits: Dictionary[StringName, Array] = KitLibrary.find_kits(
		_definition.rig.body if _definition.rig != null else &""
	)
	_clear(_group_buttons)
	_clear(_kit_buttons)
	_lock.visible = not kits.is_empty()
	if kits.is_empty():
		return
	if not kits.has(_shown_group):
		_shown_group = kits.keys()[0]
	var choice: ButtonGroup = ButtonGroup.new()
	for group: StringName in kits:
		var button: Button = Button.new()
		button.text = String(group).capitalize()
		button.toggle_mode = true
		button.button_group = choice
		button.button_pressed = group == _shown_group
		button.pressed.connect(_show_group.bind(group))
		_group_buttons.add_child(button)
	_lock.text = "Keep the %s when surprised" % String(_shown_group)
	_lock.set_pressed_no_signal(_locked.has(_shown_group))
	for kit: PartKit in kits[_shown_group]:
		_kit_buttons.add_child(_make_kit_button(kit))


func _show_group(group: StringName) -> void:
	_shown_group = group
	# The buttons are made again, so let this one finish its press first.
	_refresh_kits.call_deferred()


func _on_lock_toggled(is_locked: bool) -> void:
	_locked.erase(_shown_group)
	if is_locked:
		_locked.append(_shown_group)


func _clear(container: Container) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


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
	_commit("Put on %s" % kit.display_name, kit.changes_for(_definition))


## Sets the properties of each resource in [param changes], as a single undo step.
func _commit(action: String, changes: Dictionary[Resource, Dictionary]) -> void:
	# The bones go first, so that no part is drawn before its bone is there.
	var order: Array[Resource] = [_definition.rig, _definition.palette, _definition]
	if undo_redo == null:
		for resource: Resource in order:
			for property: StringName in changes[resource]:
				resource.set(property, changes[resource][property])
		return
	undo_redo.create_action(action, UndoRedo.MERGE_DISABLE, _definition)
	for resource: Resource in order:
		for property: StringName in changes[resource]:
			undo_redo.add_do_property(resource, property, changes[resource][property])
			undo_redo.add_undo_property(resource, property, resource.get(property))
	undo_redo.commit_action()


func _groups_in_character() -> Array[StringName]:
	var groups: Array[StringName] = []
	for part: BodyPart in _definition.parts:
		if part != null and part.group != &"" and not groups.has(part.group):
			groups.append(part.group)
	return KitLibrary.sort_groups(groups)


func _add_save_row() -> void:
	var group: PanelContainer = LabeledPanel.new("Save your own kit")
	_column.add_child(group)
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
