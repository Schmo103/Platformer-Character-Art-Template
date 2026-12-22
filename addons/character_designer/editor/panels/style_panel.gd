@tool
extends VBoxContainer
## Picks the [ArtStyle] a character is drawn in and tunes it with sliders. The preview
## changes right away, and every choice can be undone. Tuning a built-in style first gives
## the character its own copy, so other characters keep theirs.

## Emitted when a style should be shown in the Inspector.
signal resource_selected(resource: Resource)

## Folders searched for saved styles.
const STYLE_FOLDERS: PackedStringArray = [
	"res://addons/character_designer/presets/styles", "res://characters/styles"
]
## Where styles made with "Save style" go.
const SAVE_FOLDER: String = "res://characters/styles"
const EditHistory: GDScript = preload(
	"res://addons/character_designer/editor/tools/edit_history.gd"
)
const LabeledPanel: GDScript = preload(
	"res://addons/character_designer/editor/panels/labeled_panel.gd"
)
const PanelRefresh: GDScript = preload(
	"res://addons/character_designer/editor/panels/panel_refresh.gd"
)
## Settings of the style itself, shown with the shader's: name, lowest, highest.
const STYLE_SETTINGS: Array[Array] = [
	[&"grit", 0.0, 1.0], [&"grit_size", 0.2, 10.0], [&"smallest_detail", 0.0, 3.0]
]
const NO_STYLE: String = "As painted"
const NO_STYLE_HINT: String = "No shader: parts are drawn just as they are painted."

## Undo history to record changes in. Without one, changes are made directly.
var undo_redo: EditorUndoRedoManager

var _definition: CharacterDefinition
## Updates this panel after the character has changed.
var _on_change: PanelRefresh = PanelRefresh.new(self, _refresh)
var _list: VBoxContainer
var _customize: Button
var _save: Button
var _settings: GridContainer
## The shader the settings are shown for.
var _shown_shader: Shader
## The slider or color button of each setting.
var _controls: Dictionary[StringName, Control] = {}


func _ready() -> void:
	var choice: PanelContainer = LabeledPanel.new("Pick a style")
	choice.fill_height()
	add_child(choice)
	var tuner: PanelContainer = LabeledPanel.new("Tune it")
	tuner.fill_height()
	add_child(tuner)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	choice.content.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	var tuning: ScrollContainer = ScrollContainer.new()
	tuning.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tuning.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tuner.content.add_child(tuning)
	_settings = GridContainer.new()
	_settings.columns = 2
	_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tuning.add_child(_settings)
	var row: HBoxContainer = HBoxContainer.new()
	tuner.content.add_child(row)
	_save = Button.new()
	_save.text = "Save style"
	_save.tooltip_text = "Save the tuned style so that other characters can use it."
	_save.pressed.connect(_save_style)
	row.add_child(_save)
	_customize = Button.new()
	_customize.text = "Open in Inspector"
	_customize.tooltip_text = (
		"Gives this character its own copy of the style and opens it in the Inspector.\n"
		+ "The shader's settings are under Finish > Shader Parameters."
	)
	_customize.pressed.connect(_customize_style)
	row.add_child(_customize)
	_refresh()


## Shows the styles for [param definition], with its own one pressed.
func set_definition(definition: CharacterDefinition) -> void:
	if _definition != null and _definition.changed.is_connected(_on_change.queue):
		_definition.changed.disconnect(_on_change.queue)
	_definition = definition
	if _definition != null:
		_definition.changed.connect(_on_change.queue)
	_refresh()


## Returns every saved style in [constant STYLE_FOLDERS].
static func find_styles() -> Array[ArtStyle]:
	var styles: Array[ArtStyle] = []
	for folder: String in STYLE_FOLDERS:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for file: String in DirAccess.get_files_at(folder):
			var path: String = folder.path_join(file.trim_suffix(".remap"))
			if path.get_extension() != "tres":
				continue
			var style: ArtStyle = load(path) as ArtStyle
			if style != null:
				styles.append(style)
	return styles


## Draws the character in [param style] as one undo step. Null draws it as painted.
func choose_style(style: ArtStyle) -> void:
	if _definition == null or _definition.style == style:
		return
	if undo_redo == null:
		_definition.style = style
		return
	undo_redo.create_action("Change art style", UndoRedo.MERGE_DISABLE, _definition)
	undo_redo.add_do_property(_definition, &"style", style)
	undo_redo.add_undo_property(_definition, &"style", _definition.style)
	undo_redo.commit_action()


func _refresh() -> void:
	if not is_node_ready():
		return
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var current: ArtStyle = _definition.style if _definition != null else null
	var styles: Array[ArtStyle] = find_styles()
	if current != null and not styles.has(current):
		styles.push_front(current)
	_add_choice(null, NO_STYLE, NO_STYLE_HINT)
	for style: ArtStyle in styles:
		_add_choice(style, style.display_name, style.description)
	_customize.disabled = current == null
	_save.disabled = current == null or is_shared(current)
	_refresh_settings(current)


## Whether [param style] is a saved one that several characters may use.
static func is_shared(style: ArtStyle) -> bool:
	return STYLE_FOLDERS.has(style.resource_path.get_base_dir())


## Changes a setting of the style, giving the character its own copy first if needed.
## Settings of the style's shader are named [code]shader_parameter/...[/code].
func change_setting(setting: StringName, value: Variant) -> void:
	var style: ArtStyle = _own_style()
	var target: Resource = style.finish if is_shader_setting(setting) else style
	EditHistory.commit(
		undo_redo, "Tune art style", _definition, [[target, setting, value]], UndoRedo.MERGE_ENDS
	)


static func is_shader_setting(setting: StringName) -> bool:
	return String(setting).begins_with("shader_parameter/")


func _refresh_settings(style: ArtStyle) -> void:
	var shader: Shader = style.finish.shader if style != null and style.finish != null else null
	if shader != _shown_shader:
		_shown_shader = shader
		_controls.clear()
		for child: Node in _settings.get_children():
			_settings.remove_child(child)
			child.queue_free()
		if shader != null:
			_add_settings(shader)
	for setting: StringName in _controls:
		var target: Resource = style.finish if is_shader_setting(setting) else style
		var value: Variant = target.get(setting)
		if value == null:
			var uniform: StringName = StringName(String(setting).get_file())
			value = RenderingServer.shader_get_parameter_default(shader.get_rid(), uniform)
		if _controls[setting] is HSlider and value != null:
			(_controls[setting] as HSlider).set_value_no_signal(value)
		elif _controls[setting] is ColorPickerButton and value != null:
			(_controls[setting] as ColorPickerButton).color = _as_color(value)


func _add_settings(shader: Shader) -> void:
	for uniform: Dictionary in shader.get_shader_uniform_list():
		var setting: StringName = StringName("shader_parameter/%s" % uniform[&"name"])
		if uniform[&"hint"] == PROPERTY_HINT_RANGE:
			var limits: PackedStringArray = String(uniform[&"hint_string"]).split(",")
			_add_slider(setting, limits[0].to_float(), limits[1].to_float())
		elif uniform[&"type"] == TYPE_COLOR:
			_add_color(setting)
	for entry: Array in STYLE_SETTINGS:
		_add_slider(entry[0], entry[1], entry[2])


func _add_slider(setting: StringName, low: float, high: float) -> void:
	var slider: HSlider = HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = (high - low) / 100.0
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(value: float) -> void: change_setting(setting, value))
	_add_control(setting, slider)


func _add_color(setting: StringName) -> void:
	var picker: ColorPickerButton = ColorPickerButton.new()
	picker.custom_minimum_size.y = 22
	picker.edit_alpha = false
	picker.color_changed.connect(func(color: Color) -> void: change_setting(setting, color))
	_add_control(setting, picker)


func _add_control(setting: StringName, control: Control) -> void:
	var label: Label = Label.new()
	label.text = String(setting).get_file().capitalize()
	_settings.add_child(label)
	control.custom_minimum_size.x = 110
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings.add_child(control)
	_controls[setting] = control


func _as_color(value: Variant) -> Color:
	return Color(value.x, value.y, value.z) if value is Vector3 else value


## Saves the character's own style to [constant SAVE_FOLDER], named after the character.
func _save_style() -> void:
	var style: ArtStyle = _definition.style
	style.display_name = "%s style" % _definition.display_name
	DirAccess.make_dir_recursive_absolute(SAVE_FOLDER)
	var path: String = SAVE_FOLDER.path_join(style.display_name.to_snake_case() + ".tres")
	if ResourceSaver.save(style, path) != OK:
		push_warning("Could not save the style to %s." % path)
		return
	style.take_over_path(path)
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()
	_refresh()


func _add_choice(style: ArtStyle, title: String, hint: String) -> void:
	var button: Button = Button.new()
	button.text = title
	button.toggle_mode = true
	button.button_pressed = _definition != null and _definition.style == style
	button.disabled = _definition == null
	button.pressed.connect(_on_choice_pressed.bind(style))
	_list.add_child(button)
	var label: Label = Label.new()
	label.text = hint
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.modulate.a = 0.7
	_list.add_child(label)


func _on_choice_pressed(style: ArtStyle) -> void:
	choose_style(style)
	# A second press on the current style would otherwise leave its button up.
	_refresh.call_deferred()


func _customize_style() -> void:
	resource_selected.emit(_own_style())


## Returns the character's style, swapped for a copy of its own if it is a shared one.
func _own_style() -> ArtStyle:
	var style: ArtStyle = _definition.style
	if is_shared(style):
		var copy: ArtStyle = style.duplicate()
		copy.finish = style.finish.duplicate()
		copy.display_name = "My %s" % style.display_name
		choose_style(copy)
		return copy
	return style
