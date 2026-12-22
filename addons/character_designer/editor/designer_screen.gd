@tool
extends Control
## The Character Designer workspace shown in its own main-screen tab.
##
## Left: the rig and parts tree, and the colors. Center: the live preview and its controls,
## with the tools for changing the art by hand above it. Right: tabs for proportions and
## part kits, paint, ink marks, art styles, animations and motion layers, and reference
## pictures.
## Selecting anything opens it in Godot's Inspector, where every setting can be changed
## while the character keeps moving.

const PRESET_FOLDER: String = "res://addons/character_designer/presets/"
const STARTING_PRESET: String = PRESET_FOLDER + "hero/hero.tres"
## Where new characters are saved by default. The demo level lists characters found here.
const SAVE_FOLDER: String = "res://characters"
## Titles of the tabs on the right, in order.
const SIDE_TAB_TITLES: PackedStringArray = ["Build", "Paint", "Ink", "Style", "Motion", "Reference"]
## Titles of the tabs inside the Motion tab, in order.
const MOTION_TAB_TITLES: PackedStringArray = ["Animations", "Layers"]
const PreviewPanel: GDScript = preload(
	"res://addons/character_designer/editor/preview/preview_panel.gd"
)

## Undo history for changes made in the designer's own panels.
var undo_redo: EditorUndoRedoManager:
	set(value):
		undo_redo = value
		if is_node_ready():
			_rig_tree.undo_redo = value
			_motion_stack.undo_redo = value
			_animations_panel.undo_redo = value
			_preview.undo_redo = value
			_palette_panel.undo_redo = value
			_build_panel.undo_redo = value
			_design_tools.undo_redo = value
			_paint_panel.undo_redo = value
			_ink_panel.undo_redo = value
			_style_panel.undo_redo = value
			_reference_panel.undo_redo = value

var _definition: CharacterDefinition
var _presets: Dictionary[String, String] = {}

@onready var _open_button: Button = %OpenButton
@onready var _new_menu: MenuButton = %NewMenu
@onready var _save_button: Button = %SaveButton
@onready var _name_label: Label = %NameLabel
@onready var _rig_tree: VBoxContainer = %RigTreePanel
@onready var _preview: SubViewportContainer = %Preview
@onready var _motion_bar: HFlowContainer = %MotionBar
@onready var _motion_stack: VBoxContainer = %MotionStackPanel
@onready var _motion_tabs: TabContainer = %MotionTabs
@onready var _animations_panel: VBoxContainer = %AnimationsPanel
@onready var _palette_panel: VBoxContainer = %PalettePanel
@onready var _side_tabs: TabContainer = %SideTabs
@onready var _build_panel: VBoxContainer = %BuildPanel
@onready var _design_tools: VBoxContainer = %DesignTools
@onready var _paint_panel: VBoxContainer = %PaintPanel
@onready var _ink_panel: VBoxContainer = %InkPanel
@onready var _style_panel: VBoxContainer = %StylePanel
@onready var _reference_panel: VBoxContainer = %ReferencePanel


func _ready() -> void:
	_motion_bar.preview = _preview
	_motion_stack.undo_redo = undo_redo
	_animations_panel.undo_redo = undo_redo
	_animations_panel.preview = _preview
	_animations_panel.edit_mode_left.connect(_motion_bar.set_edit_mode.bind(false))
	_animations_panel.state_chosen.connect(_motion_bar.show_state)
	_animations_panel.resource_selected.connect(_inspect)
	for index: int in MOTION_TAB_TITLES.size():
		_motion_tabs.set_tab_title(index, MOTION_TAB_TITLES[index])
	_preview.undo_redo = undo_redo
	_palette_panel.undo_redo = undo_redo
	_build_panel.undo_redo = undo_redo
	_ink_panel.undo_redo = undo_redo
	_ink_panel.preview = _preview
	_ink_panel.resource_selected.connect(_inspect)
	_ink_panel.pen_requested.connect(_motion_bar.set_edit_mode.bind(true))
	_design_tools.undo_redo = undo_redo
	_design_tools.preview = _preview
	_design_tools.edit_requested.connect(_motion_bar.set_edit_mode.bind(true))
	_design_tools.tool_chosen.connect(_on_tool_chosen)
	_motion_bar.edit_mode_changed.connect(func(_on: bool) -> void: _design_tools.update_buttons())
	_paint_panel.undo_redo = undo_redo
	_paint_panel.preview = _preview
	_paint_panel.paint_requested.connect(_design_tools.choose.bind(PreviewPanel.Tool.PAINT))
	_paint_panel.pen_requested.connect(_motion_bar.set_edit_mode.bind(true))
	_paint_panel.part_chosen.connect(_on_part_clicked)
	_side_tabs.tab_changed.connect(_on_tab_changed)
	_preview.mark_clicked.connect(_ink_panel.select_mark)
	_preview.pen_put_down.connect(_ink_panel.release_brushes)
	_preview.pen_put_down.connect(_rig_tree.release_pen)
	_rig_tree.undo_redo = undo_redo
	_rig_tree.preview = _preview
	_rig_tree.pen_requested.connect(_motion_bar.set_edit_mode.bind(true))
	_style_panel.undo_redo = undo_redo
	_style_panel.resource_selected.connect(_on_resource_selected)
	_reference_panel.undo_redo = undo_redo
	_reference_panel.preview = _preview
	_reference_panel.palette_panel = _palette_panel
	_reference_panel.resource_selected.connect(_on_resource_selected)
	_preview.images_dropped.connect(_on_images_dropped)
	for index: int in SIDE_TAB_TITLES.size():
		_side_tabs.set_tab_title(index, SIDE_TAB_TITLES[index])
	_rig_tree.resource_selected.connect(_on_resource_selected)
	_motion_stack.resource_selected.connect(_on_resource_selected)
	_preview.part_clicked.connect(_on_part_clicked)
	_open_button.pressed.connect(_show_open_dialog)
	_save_button.pressed.connect(save)
	_new_menu.about_to_popup.connect(_fill_new_menu)
	_new_menu.get_popup().index_pressed.connect(_on_new_pressed)
	if _definition == null and ResourceLoader.exists(STARTING_PRESET):
		_open_copy_of(STARTING_PRESET)


## Shows [param definition] in every panel.
func open_definition(definition: CharacterDefinition) -> void:
	if _definition != null and _definition.changed.is_connected(_update_name):
		_definition.changed.disconnect(_update_name)
	_definition = definition
	_definition.changed.connect(_update_name)
	_rig_tree.set_definition(definition)
	_preview.set_definition(definition)
	_motion_stack.set_motion_set(definition.motion_set)
	_animations_panel.set_definition(definition)
	_palette_panel.set_palette(definition.palette)
	_build_panel.set_definition(definition)
	_design_tools.set_definition(definition)
	_paint_panel.set_definition(definition)
	_ink_panel.set_definition(definition)
	_style_panel.set_definition(definition)
	_reference_panel.set_definition(definition)
	_update_name()
	_on_resource_selected(definition)


## Saves the open character. A character that has never been saved asks where to save it.
func save() -> void:
	if _definition == null:
		return
	if _definition.resource_path == "" or _definition.resource_path.contains("::"):
		_show_save_dialog()
		return
	for resource: Resource in [
		_definition, _definition.rig, _definition.palette, _definition.motion_set
	]:
		if (
			resource != null
			and resource.resource_path.begins_with("res://")
			and not resource.resource_path.contains("::")
		):
			ResourceSaver.save(resource)
	_after_save()


func _open_copy_of(path: String) -> void:
	var preset: CharacterDefinition = load(path) as CharacterDefinition
	if preset == null:
		return
	var copy: CharacterDefinition = preset.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	# Styles are shared, so that improving one improves every character that uses it.
	copy.style = preset.style
	# So are weapon styles and animations.
	copy.weapon = preset.weapon
	if copy.motion_set != null:
		copy.motion_set.actions = preset.motion_set.actions.duplicate()
		copy.motion_set.bare_hands = preset.motion_set.bare_hands
	copy.display_name = "New %s" % preset.display_name
	open_definition(copy)


func _update_name() -> void:
	var where: String = (
		_definition.resource_path if _definition.resource_path != "" else "not saved yet"
	)
	_name_label.text = "%s  (%s)" % [_definition.display_name, where]


func _on_resource_selected(resource: Resource) -> void:
	_preview.set_selected(resource)
	_design_tools.set_part(resource as FilledPart)
	_paint_panel.set_part(resource as FilledPart)
	_ink_panel.set_part(resource as FilledPart)
	if (resource is ShapePart or resource is ClothPart) and not _preview.edit_mode:
		_motion_bar.set_edit_mode(true)
	_inspect(resource)


func _inspect(resource: Resource) -> void:
	if Engine.is_editor_hint():
		EditorInterface.inspect_object(resource, "", true)


## Opens the tab that goes with a tool.
func _on_tool_chosen(tool: int) -> void:
	if tool == PreviewPanel.Tool.PAINT or tool == PreviewPanel.Tool.ERASE:
		_side_tabs.current_tab = _paint_panel.get_index()
	_paint_panel.update_tool()


## Changes to the tool that goes with a tab.
func _on_tab_changed(tab: int) -> void:
	var is_painting: bool = _preview.tool in [PreviewPanel.Tool.PAINT, PreviewPanel.Tool.ERASE]
	if tab == _paint_panel.get_index():
		if not is_painting:
			_design_tools.choose(PreviewPanel.Tool.PAINT)
	elif tab == _ink_panel.get_index():
		_design_tools.choose(PreviewPanel.Tool.MARKS)
	elif is_painting or _preview.tool == PreviewPanel.Tool.MARKS:
		_preview.put_pen_down()
		_preview.tool = PreviewPanel.Tool.SELECT
		_design_tools.update_buttons()


func _on_part_clicked(part: BodyPart) -> void:
	_rig_tree.select_resource(part)
	_on_resource_selected(part)


func _on_images_dropped(paths: PackedStringArray) -> void:
	_reference_panel.add_pictures(paths)
	_side_tabs.current_tab = _reference_panel.get_index()


func _fill_new_menu() -> void:
	var popup: PopupMenu = _new_menu.get_popup()
	popup.clear()
	_presets.clear()
	for folder: String in DirAccess.get_directories_at(PRESET_FOLDER):
		for file: String in DirAccess.get_files_at(PRESET_FOLDER + folder):
			var path: String = PRESET_FOLDER.path_join(folder).path_join(file)
			if file.get_extension() == "tres" and load(path) is CharacterDefinition:
				_presets[folder.capitalize()] = path
	for label: String in _presets:
		popup.add_item(label)


func _on_new_pressed(index: int) -> void:
	_open_copy_of(_presets[_new_menu.get_popup().get_item_text(index)])


func _show_open_dialog() -> void:
	var dialog: EditorFileDialog = _make_dialog(EditorFileDialog.FILE_MODE_OPEN_FILE)
	dialog.file_selected.connect(
		func(path: String) -> void:
			var loaded: CharacterDefinition = load(path) as CharacterDefinition
			if loaded != null:
				open_definition(loaded)
			else:
				push_warning("%s is not a CharacterDefinition." % path)
	)
	dialog.popup_file_dialog()


func _show_save_dialog() -> void:
	var dialog: EditorFileDialog = _make_dialog(EditorFileDialog.FILE_MODE_SAVE_FILE)
	DirAccess.make_dir_recursive_absolute(SAVE_FOLDER)
	dialog.current_dir = SAVE_FOLDER
	dialog.current_file = _definition.display_name.to_snake_case() + ".tres"
	dialog.file_selected.connect(
		func(path: String) -> void:
			ResourceSaver.save(_definition, path)
			_definition.take_over_path(path)
			_after_save()
	)
	dialog.popup_file_dialog()


func _make_dialog(file_mode: EditorFileDialog.FileMode) -> EditorFileDialog:
	var dialog: EditorFileDialog = EditorFileDialog.new()
	dialog.file_mode = file_mode
	dialog.access = EditorFileDialog.ACCESS_RESOURCES
	dialog.add_filter("*.tres", "Character")
	dialog.close_requested.connect(dialog.queue_free)
	dialog.file_selected.connect(func(_path: String) -> void: dialog.queue_free.call_deferred())
	add_child(dialog)
	return dialog


func _after_save() -> void:
	_update_name()
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()
