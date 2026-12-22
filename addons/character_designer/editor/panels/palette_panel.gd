@tool
extends VBoxContainer
## Color swatches for the character's palette, one material per row: its color, light and
## shade. Changing the color works out the other two again; they can then be changed on
## their own. A scheme recolors the whole character. Changes can be undone.

const ColorRamp: GDScript = preload("res://addons/character_designer/editor/tools/color_ramp.gd")
## Folders searched for color schemes: [Palette]s with a color for some of the slots.
const SCHEME_FOLDERS: PackedStringArray = [
	"res://addons/character_designer/presets/schemes", "res://characters/schemes"
]
const LabeledPanel: GDScript = preload(
	"res://addons/character_designer/editor/panels/labeled_panel.gd"
)
const SWATCH_SIZE: Vector2 = Vector2(36, 20)

## Undo history to record changes in. Without one, changes are made directly.
var undo_redo: EditorUndoRedoManager

var _palette: Palette
var _grid: GridContainer
var _new_slot: LineEdit
var _schemes: MenuButton
var _scheme_paths: PackedStringArray = []
var _colors_before_pick: Dictionary[StringName, Color] = {}


func _ready() -> void:
	var group: PanelContainer = LabeledPanel.new("Colors")
	group.fill_height()
	add_child(group)
	_schemes = MenuButton.new()
	_schemes.text = "Pick a scheme"
	_schemes.tooltip_text = "Recolor clothes, leather and metal together. Skin and hair stay."
	_schemes.flat = false
	_schemes.about_to_popup.connect(_fill_schemes)
	_schemes.get_popup().index_pressed.connect(_on_scheme_pressed)
	group.content.add_child(_schemes)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	group.content.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)
	var row: HBoxContainer = HBoxContainer.new()
	group.content.add_child(row)
	_new_slot = LineEdit.new()
	_new_slot.placeholder_text = "new color name"
	_new_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_new_slot.text_submitted.connect(func(_text: String) -> void: _add_slot())
	row.add_child(_new_slot)
	var add: Button = Button.new()
	add.text = "Add"
	add.pressed.connect(_add_slot)
	row.add_child(add)


## Shows the colors of [param palette].
func set_palette(palette: Palette) -> void:
	if _palette != null and _palette.changed.is_connected(_refresh):
		_palette.changed.disconnect(_refresh)
	_palette = palette
	if _palette != null:
		_palette.changed.connect(_refresh)
	_refresh()


## Returns the palette's color slots in alphabetical order.
func get_slots() -> Array[StringName]:
	var slots: Array[StringName] = []
	if _palette != null:
		slots = _palette.colors.keys()
		slots.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return slots


## Sets [param slot] to [param color] as one undo step. The slot's light and shade colors
## follow along.
func assign_color(slot: StringName, color: Color) -> void:
	if _palette == null or not _palette.colors.has(slot):
		return
	_record(
		"Set %s color" % String(slot).capitalize(),
		_palette.colors,
		ColorRamp.recolored(_palette.colors, slot, color)
	)


## Recolors every slot that [param scheme] has a color for, as one undo step.
func apply_scheme(scheme: Palette) -> void:
	if _palette != null:
		var colors: Dictionary[StringName, Color] = ColorRamp.with_scheme(_palette.colors, scheme)
		_record("Change color scheme", _palette.colors, colors)


func _fill_schemes() -> void:
	var popup: PopupMenu = _schemes.get_popup()
	popup.clear()
	_scheme_paths.clear()
	for folder: String in SCHEME_FOLDERS:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for file: String in DirAccess.get_files_at(folder):
			if file.get_extension() == "tres":
				_scheme_paths.append(folder.path_join(file))
				popup.add_item(file.get_basename().capitalize())


func _on_scheme_pressed(index: int) -> void:
	var scheme: Palette = load(_scheme_paths[index]) as Palette
	if scheme != null:
		apply_scheme(scheme)


func _refresh() -> void:
	if not _colors_before_pick.is_empty():
		return
	for child: Node in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	if _palette == null:
		return
	var slots: Array[StringName] = get_slots()
	for slot: StringName in slots:
		var base: StringName = ColorRamp.base_of(slot)
		if slot != base and slots.has(base):
			continue
		var label: Label = Label.new()
		label.text = String(slot).capitalize()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_grid.add_child(label)
		_add_swatch(slot, "")
		_add_swatch(ColorRamp.light_slot(slot) if slot == base else &"", "light")
		_add_swatch(ColorRamp.shade_slot(slot) if slot == base else &"", "shade")


## Adds a swatch for [param slot], or an empty space if the palette lacks it.
func _add_swatch(slot: StringName, role: String) -> void:
	if not _palette.colors.has(slot):
		_grid.add_child(Control.new())
		return
	var picker: ColorPickerButton = ColorPickerButton.new()
	picker.custom_minimum_size = SWATCH_SIZE
	picker.color = _palette.colors[slot]
	picker.tooltip_text = "%s %s" % [String(ColorRamp.base_of(slot)).capitalize(), role]
	picker.color_changed.connect(_preview_color.bind(slot))
	picker.popup_closed.connect(_commit_colors.bind("Change color"))
	_grid.add_child(picker)


## Shows a color live while the picker is open, without recording an undo step yet.
func _preview_color(color: Color, slot: StringName) -> void:
	if _colors_before_pick.is_empty():
		_colors_before_pick = _palette.colors.duplicate()
	var colors: Dictionary[StringName, Color] = ColorRamp.recolored(_palette.colors, slot, color)
	_palette.set_block_signals(true)
	_palette.colors = colors
	_palette.set_block_signals(false)
	_palette.emit_changed.call_deferred()


func _commit_colors(action: String) -> void:
	if _colors_before_pick.is_empty():
		return
	var before: Dictionary[StringName, Color] = _colors_before_pick
	_colors_before_pick = {}
	_record(action, before, _palette.colors.duplicate())
	_refresh()


func _add_slot() -> void:
	var slot: StringName = StringName(_new_slot.text.strip_edges().to_snake_case())
	if _palette == null or slot == &"" or _palette.colors.has(slot):
		return
	var colors: Dictionary[StringName, Color] = _palette.colors.duplicate()
	colors[slot] = Color.WHITE
	_record("Add color", _palette.colors, colors)
	_new_slot.clear()


func _record(action: String, old: Dictionary, new: Dictionary) -> void:
	if undo_redo == null:
		_palette.colors = new
		return
	undo_redo.create_action(action, UndoRedo.MERGE_DISABLE, _palette)
	undo_redo.add_do_property(_palette, &"colors", new)
	undo_redo.add_undo_property(_palette, &"colors", old)
	undo_redo.commit_action()
