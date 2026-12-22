@tool
extends Control
## The Character Designer workspace shown in its own main-screen tab.
##
## Top: the character's file, what the preview does (edit, animate or playground) and how it
## is viewed. Left: the rig and parts tree, and the colors. Center: the live preview, with
## playback under it. Right: one tab per kind of work, each with all of its own tools.
## Selecting anything opens it in Godot's Inspector, where every setting can be changed
## while the character keeps moving.

const PRESET_FOLDER: String = "res://addons/character_designer/presets/"
const STARTING_PRESET: String = PRESET_FOLDER + "hero/hero.tres"
## Where new characters are saved by default. The demo level lists characters found here.
const SAVE_FOLDER: String = "res://characters"
## Titles of the tabs on the right, in order, and what they are for.
const SIDE_TABS: Dictionary[String, String] = {
	"Build": "Proportions, and ready-made heads, hair, clothes, armor and weapons.",
	"Shape": "Draw new parts, reshape parts, and set their color and layer.",
	"Paint": "Paint and erase with brushes, and cover parts with patterns.",
	"Ink": "Folds, creases, stitches and other ink marks.",
	"Style": "The art style the character is drawn in.",
	"Motion": "Every animation, and the layers behind walking and jumping.",
	"Reference": "Pictures to trace, compare with or take colors from.",
}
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
			_share_undo_history()

var _definition: CharacterDefinition

@onready var _character_bar: PanelContainer = %CharacterBar
@onready var _mode_bar: PanelContainer = %ModeBar
@onready var _view_bar: PanelContainer = %ViewBar
@onready var _rig_tree: VBoxContainer = %RigTreePanel
@onready var _palette_panel: VBoxContainer = %PalettePanel
@onready var _preview: SubViewportContainer = %Preview
@onready var _playback_bar: PanelContainer = %PlaybackBar
@onready var _hint_line: Label = %HintLine
@onready var _tab_buttons: HFlowContainer = %TabButtons
@onready var _side_tabs: TabContainer = %SideTabs
@onready var _build_panel: VBoxContainer = %BuildPanel
@onready var _shape_panel: VBoxContainer = %ShapePanel
@onready var _paint_panel: VBoxContainer = %PaintPanel
@onready var _ink_panel: VBoxContainer = %InkPanel
@onready var _style_panel: VBoxContainer = %StylePanel
@onready var _motion_tabs: TabContainer = %MotionTabs
@onready var _animations_panel: VBoxContainer = %AnimationsPanel
@onready var _motion_stack: VBoxContainer = %MotionStackPanel
@onready var _reference_panel: VBoxContainer = %ReferencePanel


func _ready() -> void:
	_share_undo_history()
	_tab_buttons.set_tabs(_side_tabs, SIDE_TABS)
	for index: int in MOTION_TAB_TITLES.size():
		_motion_tabs.set_tab_title(index, MOTION_TAB_TITLES[index])
	for panel: Control in [
		_mode_bar,
		_view_bar,
		_hint_line,
		_shape_panel,
		_paint_panel,
		_ink_panel,
		_animations_panel,
		_reference_panel,
		_playback_bar,
	]:
		panel.preview = _preview
	_playback_bar.animations = _animations_panel
	_reference_panel.palette_panel = _palette_panel
	_connect_bars_and_preview()
	_connect_panels()
	if _definition == null and ResourceLoader.exists(STARTING_PRESET):
		_open_copy_of(STARTING_PRESET)


func _share_undo_history() -> void:
	for panel: Control in [
		_rig_tree,
		_palette_panel,
		_preview,
		_build_panel,
		_shape_panel,
		_paint_panel,
		_ink_panel,
		_style_panel,
		_animations_panel,
		_motion_stack,
		_reference_panel,
	]:
		panel.undo_redo = undo_redo


func _connect_bars_and_preview() -> void:
	_character_bar.new_requested.connect(_open_copy_of)
	_character_bar.open_requested.connect(_show_open_dialog)
	_character_bar.save_requested.connect(save)
	_preview.part_clicked.connect(_on_part_clicked)
	_preview.mark_clicked.connect(_ink_panel.select_mark)
	_preview.pen_put_down.connect(_ink_panel.release_brushes)
	_preview.images_dropped.connect(_on_images_dropped)


func _connect_panels() -> void:
	_side_tabs.tab_changed.connect(_on_tab_changed)
	_rig_tree.resource_selected.connect(_on_resource_selected)
	_shape_panel.tab_requested.connect(_open_tab.bind(_shape_panel))
	_shape_panel.part_drawn.connect(_rig_tree.add_part.bind("Draw part"))
	_shape_panel.refused.connect(_hint_line.show_message)
	_paint_panel.tab_requested.connect(_open_tab.bind(_paint_panel))
	_paint_panel.part_chosen.connect(_on_part_clicked)
	_ink_panel.resource_selected.connect(_inspect)
	_style_panel.resource_selected.connect(_on_resource_selected)
	_animations_panel.resource_selected.connect(_inspect)
	_motion_stack.resource_selected.connect(_inspect)
	_reference_panel.resource_selected.connect(_inspect)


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
	_shape_panel.set_definition(definition)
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
	copy.shield = preset.shield
	if copy.motion_set != null:
		copy.motion_set.actions = preset.motion_set.actions.duplicate()
		copy.motion_set.bare_hands = preset.motion_set.bare_hands
	copy.display_name = "New %s" % preset.display_name
	open_definition(copy)


func _update_name() -> void:
	_character_bar.show_name(_definition)


func _on_resource_selected(resource: Resource) -> void:
	_preview.set_selected(resource)
	_view_bar.set_part(resource as BodyPart)
	_shape_panel.set_selected(resource)
	_paint_panel.set_part(resource as FilledPart)
	_ink_panel.set_part(resource as FilledPart)
	if (resource is ShapePart or resource is ClothPart) and not _preview.edit_mode:
		_preview.edit_mode = true
	_inspect(resource)


func _inspect(resource: Resource) -> void:
	if Engine.is_editor_hint():
		EditorInterface.inspect_object(resource, "", true)


func _open_tab(panel: Control) -> void:
	_side_tabs.current_tab = panel.get_index()


## Changes to the mode and the tool that go with a tab. Tabs without tools of their own
## leave the mode as it is.
func _on_tab_changed(tab: int) -> void:
	_preview.put_pen_down()
	var panel: Control = _side_tabs.get_tab_control(tab)
	match panel:
		_paint_panel:
			_preview.tool = PreviewPanel.Tool.PAINT
		_ink_panel:
			_preview.tool = PreviewPanel.Tool.MARKS
		_:
			_preview.tool = PreviewPanel.Tool.SELECT
	if panel in [_shape_panel, _paint_panel, _ink_panel]:
		_preview.edit_mode = true
	elif panel == _motion_tabs:
		_preview.edit_mode = false


func _on_part_clicked(part: BodyPart) -> void:
	_rig_tree.select_resource(part)
	_on_resource_selected(part)


func _on_images_dropped(paths: PackedStringArray) -> void:
	_reference_panel.add_pictures(paths)
	_open_tab(_reference_panel)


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
