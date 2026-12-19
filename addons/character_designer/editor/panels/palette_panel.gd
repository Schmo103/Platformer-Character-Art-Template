@tool
extends VBoxContainer
## Color swatches for the character's palette. Click a swatch to change a color,
## or type a name and press Add to make a new color slot. Changes can be undone.

## Suffix of the slot that holds the shadow color of another slot, as in
## [code]skin[/code] and [code]skin_shade[/code].
const SHADE_SUFFIX: String = "_shade"

## Undo history to record changes in. Without one, changes are made directly.
var undo_redo: EditorUndoRedoManager

var _palette: Palette
var _grid: GridContainer
var _new_slot: LineEdit
var _colors_before_pick: Dictionary[StringName, Color] = {}


func _ready() -> void:
	var title: Label = Label.new()
	title.text = "Colors"
	add_child(title)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)
	var row: HBoxContainer = HBoxContainer.new()
	add_child(row)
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


## Sets [param slot] to [param color] as one undo step. If the slot has a matching shade
## slot, the shade is moved along with it so the light and dark pair keeps its look.
func assign_color(slot: StringName, color: Color) -> void:
	if _palette == null or not _palette.colors.has(slot):
		return
	var colors: Dictionary[StringName, Color] = _palette.colors.duplicate()
	var shade_slot: StringName = StringName(String(slot) + SHADE_SUFFIX)
	if colors.has(shade_slot):
		colors[shade_slot] = shade_for(color, colors[slot], colors[shade_slot])
	colors[slot] = color
	_record("Set %s color" % String(slot).capitalize(), _palette.colors, colors)


## Returns a shadow color for [param color] that relates to it the way [param old_shade]
## related to [param old_color]: the same hue shift and the same drop in brightness.
static func shade_for(color: Color, old_color: Color, old_shade: Color) -> Color:
	if old_color.s < 0.01 or old_color.v < 0.01:
		return color.darkened(0.2)
	var hue: float = wrapf(color.h + old_shade.h - old_color.h, 0.0, 1.0)
	var saturation: float = clampf(color.s * old_shade.s / old_color.s, 0.0, 1.0)
	var value: float = clampf(color.v * old_shade.v / old_color.v, 0.0, 1.0)
	return Color.from_hsv(hue, saturation, value, color.a)


func _refresh() -> void:
	if not _colors_before_pick.is_empty():
		return
	for child: Node in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	if _palette == null:
		return
	for slot: StringName in get_slots():
		var label: Label = Label.new()
		label.text = String(slot).capitalize()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_grid.add_child(label)
		var picker: ColorPickerButton = ColorPickerButton.new()
		picker.custom_minimum_size = Vector2(48, 20)
		picker.color = _palette.colors[slot]
		picker.color_changed.connect(_preview_color.bind(slot))
		picker.popup_closed.connect(_commit_colors.bind("Change color"))
		_grid.add_child(picker)


## Shows a color live while the picker is open, without recording an undo step yet.
func _preview_color(color: Color, slot: StringName) -> void:
	if _colors_before_pick.is_empty():
		_colors_before_pick = _palette.colors.duplicate()
	var colors: Dictionary[StringName, Color] = _palette.colors.duplicate()
	colors[slot] = color
	_palette.set_block_signals(true)
	_palette.colors = colors
	_palette.set_block_signals(false)
	_palette.emit_changed.call_deferred()


func _commit_colors(action: String) -> void:
	if _colors_before_pick.is_empty():
		return
	_record(action, _colors_before_pick, _palette.colors.duplicate())
	_colors_before_pick = {}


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
