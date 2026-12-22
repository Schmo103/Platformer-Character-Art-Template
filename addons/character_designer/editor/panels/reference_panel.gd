@tool
extends VBoxContainer
## Reference pictures: add photos or drawings, place them behind, in front of or beside
## the character, and take colors from them for the palette.
##
## Pick color samples the next click on a picture. Find colors lists a picture's main
## colors. Either way, choose which palette slot gets the color from the menu that opens.

## Emitted when a picture is chosen for the Inspector.
signal resource_selected(resource: Resource)

const ColorExtractor: GDScript = preload(
	"res://addons/character_designer/editor/tools/color_extractor.gd"
)
const LabeledPanel: GDScript = preload(
	"res://addons/character_designer/editor/panels/labeled_panel.gd"
)
## Pictures picked from outside the project are copied here.
const IMPORT_FOLDER: String = "res://characters/references"
## Height new pictures are scaled to, in world pixels: a little taller than the presets.
const STARTING_HEIGHT: float = 90.0
const FOUND_COLORS: int = 8
## How long to wait for a copied picture to be imported.
const IMPORT_WAIT_SECONDS: float = 10.0
const PLACEMENT_NAMES: PackedStringArray = ["Behind", "In front", "Beside"]

## Undo history to record changes in. Without one, changes are made directly.
var undo_redo: EditorUndoRedoManager
## The preview, for pick mode.
var preview: SubViewportContainer:
	set(value):
		preview = value
		preview.color_picked.connect(show_slot_menu)
## The palette panel that receives picked colors.
var palette_panel: VBoxContainer

var _definition: CharacterDefinition
var _list: VBoxContainer
var _pick_button: Button
var _slot_menu: PopupMenu
var _pending_color: Color
## Signal connections of the rows shown, as [reference, callable] pairs.
var _row_links: Array[Array] = []


func _ready() -> void:
	var group: PanelContainer = LabeledPanel.new("Reference pictures")
	group.fill_height()
	add_child(group)
	var buttons: HBoxContainer = HBoxContainer.new()
	group.content.add_child(buttons)
	var add: Button = Button.new()
	add.text = "Add picture..."
	add.pressed.connect(_show_add_dialog)
	buttons.add_child(add)
	_pick_button = Button.new()
	_pick_button.text = "Pick color"
	_pick_button.toggle_mode = true
	_pick_button.tooltip_text = "Click a picture in the preview to use its color in the palette."
	_pick_button.toggled.connect(func(on: bool) -> void: preview.pick_mode = on)
	buttons.add_child(_pick_button)
	var hint: Label = Label.new()
	hint.text = (
		"Drop images from the FileSystem dock onto the preview to add them."
		+ " Alt+drag a picture to move it."
	)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 200
	hint.modulate = Color(1, 1, 1, 0.6)
	group.content.add_child(hint)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	group.content.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_slot_menu = PopupMenu.new()
	_slot_menu.index_pressed.connect(_on_slot_chosen)
	add_child(_slot_menu)


## Shows the pictures of [param definition].
func set_definition(definition: CharacterDefinition) -> void:
	if _definition != null and _definition.references_changed.is_connected(_refresh):
		_definition.references_changed.disconnect(_refresh)
	_definition = definition
	_definition.references_changed.connect(_refresh)
	_refresh()


## Adds the images at [param paths] as reference pictures, as one undo step. Images from
## outside the project are copied into [constant IMPORT_FOLDER] and imported first, which
## can take a moment.
func add_pictures(paths: PackedStringArray) -> void:
	var definition: CharacterDefinition = _definition
	var added: Array[ReferenceImage] = definition.references.duplicate()
	for path: String in paths:
		var texture: Texture2D = await _load_texture(path)
		if texture == null:
			push_warning("Could not load %s as a picture." % path)
			continue
		var reference: ReferenceImage = ReferenceImage.new()
		reference.texture = texture
		reference.scale = STARTING_HEIGHT / maxf(texture.get_height(), 1.0)
		if not added.is_empty():
			reference.placement = ReferenceImage.Placement.BESIDE
			reference.opacity = 1.0
		added.append(reference)
	if definition == _definition:
		_set_references("Add reference picture", added)


## Opens the menu that puts [param color] into a palette slot, at [param at] on screen.
func show_slot_menu(color: Color, at: Vector2) -> void:
	_pick_button.set_pressed_no_signal(false)
	if palette_panel == null:
		return
	_pending_color = color
	_slot_menu.clear()
	_slot_menu.add_item("Use this color for:")
	_slot_menu.set_item_disabled(0, true)
	_slot_menu.set_item_icon(0, _swatch_icon(color))
	for slot: StringName in palette_panel.get_slots():
		_slot_menu.add_icon_item(
			_swatch_icon(_definition.palette.colors[slot]), String(slot).capitalize()
		)
		_slot_menu.set_item_metadata(_slot_menu.item_count - 1, slot)
	_slot_menu.popup(Rect2i(Vector2i(at), Vector2i.ZERO))


func _on_slot_chosen(index: int) -> void:
	palette_panel.assign_color(_slot_menu.get_item_metadata(index), _pending_color)


func _refresh() -> void:
	for link: Array in _row_links:
		(link[0] as ReferenceImage).changed.disconnect(link[1])
	_row_links.clear()
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for reference: ReferenceImage in _definition.references:
		if reference != null:
			_list.add_child(_make_row(reference))
	if _definition.references.is_empty():
		var empty: Label = Label.new()
		empty.text = "No pictures yet."
		empty.modulate = Color(1, 1, 1, 0.6)
		_list.add_child(empty)


func _make_row(reference: ReferenceImage) -> Control:
	var row: VBoxContainer = VBoxContainer.new()
	var top: HBoxContainer = HBoxContainer.new()
	row.add_child(top)
	var shown: CheckBox = CheckBox.new()
	shown.tooltip_text = "Show"
	shown.button_pressed = reference.visible
	shown.toggled.connect(func(on: bool) -> void: _change(reference, &"visible", on))
	top.add_child(shown)
	var title: Button = Button.new()
	title.text = reference.texture.resource_path.get_file() if reference.texture else "(empty)"
	title.flat = true
	title.alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.clip_text = true
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.pressed.connect(resource_selected.emit.bind(reference))
	top.add_child(title)
	var remove: Button = Button.new()
	remove.text = "Remove"
	remove.pressed.connect(_remove.bind(reference))
	top.add_child(remove)

	var settings: GridContainer = GridContainer.new()
	settings.columns = 2
	row.add_child(settings)
	var placement: OptionButton = OptionButton.new()
	for label: String in PLACEMENT_NAMES:
		placement.add_item(label)
	placement.selected = reference.placement
	placement.item_selected.connect(
		func(index: int) -> void: _change(reference, &"placement", index)
	)
	_add_setting(settings, "Place", placement)
	var opacity: HSlider = HSlider.new()
	opacity.min_value = 0.0
	opacity.max_value = 1.0
	opacity.step = 0.01
	opacity.value = reference.opacity
	opacity.value_changed.connect(func(value: float) -> void: _change(reference, &"opacity", value))
	_add_setting(settings, "Opacity", opacity)
	var size: SpinBox = SpinBox.new()
	size.min_value = 1.0
	size.max_value = 1000.0
	size.step = 0.1
	size.suffix = "%"
	size.value = reference.scale * 100.0
	size.value_changed.connect(
		func(value: float) -> void: _change(reference, &"scale", value / 100.0)
	)
	_add_setting(settings, "Size", size)
	var sync: Callable = func() -> void:
		shown.set_pressed_no_signal(reference.visible)
		placement.selected = reference.placement
		opacity.set_value_no_signal(reference.opacity)
		size.set_value_no_signal(reference.scale * 100.0)
	reference.changed.connect(sync)
	_row_links.append([reference, sync])

	var found: HFlowContainer = HFlowContainer.new()
	var find: Button = Button.new()
	find.text = "Find colors"
	find.tooltip_text = "List the picture's main colors. Click one to put it in the palette."
	find.disabled = reference.texture == null
	find.pressed.connect(_find_colors.bind(reference, found))
	row.add_child(find)
	row.add_child(found)
	row.add_child(HSeparator.new())
	return row


func _add_setting(grid: GridContainer, label_text: String, control: Control) -> void:
	var label: Label = Label.new()
	label.text = label_text
	grid.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(control)


func _find_colors(reference: ReferenceImage, found: HFlowContainer) -> void:
	for child: Node in found.get_children():
		child.queue_free()
	var colors: Array[Color] = ColorExtractor.dominant_colors(
		reference.texture.get_image(), FOUND_COLORS
	)
	for color: Color in colors:
		var swatch: Button = Button.new()
		swatch.custom_minimum_size = Vector2(28, 22)
		swatch.tooltip_text = "#%s: click to put in the palette" % color.to_html(false)
		for state: String in ["normal", "hover", "pressed", "focus"]:
			swatch.add_theme_stylebox_override(state, _swatch_style(color, state == "hover"))
		swatch.pressed.connect(
			func() -> void: show_slot_menu(color, Vector2(DisplayServer.mouse_get_position()))
		)
		found.add_child(swatch)


func _swatch_style(color: Color, highlighted: bool) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(3)
	style.set_border_width_all(2 if highlighted else 1)
	style.border_color = Color.WHITE if highlighted else Color(0, 0, 0, 0.5)
	return style


func _swatch_icon(color: Color) -> Texture2D:
	var image: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


func _remove(reference: ReferenceImage) -> void:
	var fewer: Array[ReferenceImage] = _definition.references.duplicate()
	fewer.erase(reference)
	_set_references("Remove reference picture", fewer)


func _set_references(action: String, references: Array[ReferenceImage]) -> void:
	if undo_redo == null:
		_definition.references = references
		return
	undo_redo.create_action(action, UndoRedo.MERGE_DISABLE, _definition)
	undo_redo.add_do_property(_definition, &"references", references)
	undo_redo.add_undo_property(_definition, &"references", _definition.references)
	undo_redo.commit_action()


## Changes one setting of a picture. Repeated changes to the same setting, like dragging
## a slider, merge into one undo step.
func _change(reference: ReferenceImage, property: StringName, value: Variant) -> void:
	if undo_redo == null:
		reference.set(property, value)
		return
	var action: String = "Change reference %s" % String(property).capitalize().to_lower()
	undo_redo.create_action(action, UndoRedo.MERGE_ENDS, reference)
	undo_redo.add_do_property(reference, property, value)
	undo_redo.add_undo_property(reference, property, reference.get(property))
	undo_redo.commit_action()


func _show_add_dialog() -> void:
	var dialog: EditorFileDialog = EditorFileDialog.new()
	dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILES
	dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
	for extension: String in preview.IMAGE_EXTENSIONS:
		dialog.add_filter("*." + extension)
	dialog.files_selected.connect(
		func(paths: PackedStringArray) -> void:
			add_pictures(paths)
			dialog.queue_free.call_deferred()
	)
	dialog.close_requested.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_file_dialog()


## Loads the picture at [param path], copying it into the project and waiting for Godot
## to import it first if it is outside the project.
func _load_texture(path: String) -> Texture2D:
	var local: String = ProjectSettings.localize_path(path)
	if not local.begins_with("res://"):
		DirAccess.make_dir_recursive_absolute(IMPORT_FOLDER)
		local = IMPORT_FOLDER.path_join(path.get_file())
		if DirAccess.copy_absolute(path, ProjectSettings.globalize_path(local)) != OK:
			return null
	if not ResourceLoader.exists(local) and Engine.is_editor_hint():
		var files: EditorFileSystem = EditorInterface.get_resource_filesystem()
		files.scan()
		var waited: float = 0.0
		while not ResourceLoader.exists(local) and waited < IMPORT_WAIT_SECONDS:
			await get_tree().create_timer(0.1).timeout
			waited += 0.1
	if ResourceLoader.exists(local):
		return load(local) as Texture2D
	return null
