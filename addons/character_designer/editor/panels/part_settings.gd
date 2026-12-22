@tool
extends "res://addons/character_designer/editor/panels/labeled_panel.gd"
## Settings of the selected part: its color, its place between the other parts, and how it
## takes light.

const ColorRamp: GDScript = preload("res://addons/character_designer/editor/tools/color_ramp.gd")
const EditHistory: GDScript = preload(
	"res://addons/character_designer/editor/tools/edit_history.gd"
)
const SlotOptions: GDScript = preload(
	"res://addons/character_designer/editor/panels/slot_options.gd"
)

## Undo history to record changes in. Without one, changes are made directly.
var undo_redo: EditorUndoRedoManager

var _definition: CharacterDefinition
var _part: FilledPart
var _grid: GridContainer
var _material: OptionButton
var _layer: SpinBox
var _flush: CheckBox
var _shadow: HSlider


func _init() -> void:
	super("Part settings")
	_grid = GridContainer.new()
	_grid.columns = 2
	content.add_child(_grid)
	_material = SlotOptions.new()
	_material.item_selected.connect(func(_index: int) -> void: change_color(_material.get_slot()))
	_add_row("Color", _material, "The palette color the part is made of.")
	_layer = SpinBox.new()
	_layer.min_value = -64
	_layer.max_value = 64
	_layer.value_changed.connect(func(value: float) -> void: _change(&"z_index", int(value)))
	_add_row("Layer", _layer, "Higher parts are drawn in front, and cast shadows down.")
	_shadow = HSlider.new()
	_shadow.max_value = 1.0
	_shadow.step = 0.05
	_shadow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_shadow.value_changed.connect(func(value: float) -> void: _change(&"hidden_in_shadow", value))
	_add_row("Sink into shadow", _shadow, "Hides far limbs and hard-to-draw parts like hands.")
	_flush = CheckBox.new()
	_flush.text = "Yes"
	_flush.toggled.connect(func(on: bool) -> void: _change(&"flush", on))
	_add_row("Lies flat", _flush, "Joined to the part below, with no ink line or shadow between.")


## Shows the settings of [param part] of [param definition], or nothing for null.
func show_part(definition: CharacterDefinition, part: FilledPart) -> void:
	_definition = definition
	_part = part
	visible = part != null
	if part == null:
		return
	_flush.set_pressed_no_signal(part.flush)
	_shadow.set_value_no_signal(part.hidden_in_shadow)
	_layer.set_value_no_signal(part.z_index)
	_material.fill(definition.palette, part.color_slot, true)


## Makes the part of the palette color [param slot]. The part's own shades and marks follow
## it to the new color.
func change_color(slot: StringName) -> void:
	if _part == null or slot == _part.color_slot:
		return
	var old_base: StringName = ColorRamp.base_of(_part.color_slot)
	var changes: Array[Array] = [[_part, &"color_slot", slot]]
	var slots: Array[StringName] = []
	for property: StringName in [&"shade_slot", &"shadow_slot", &"light_slot"]:
		if _part.get(property) != &"" and ColorRamp.base_of(_part.get(property)) == old_base:
			changes.append([_part, property, _follow(_part.get(property), slot)])
	for detail: PartDetail in _part.details:
		if detail != null and ColorRamp.base_of(detail.color_slot) == old_base:
			changes.append([detail, &"color_slot", _follow(detail.color_slot, slot)])
	for change: Array in changes:
		slots.append(change[2])
	var palette: Palette = _definition.palette
	changes.push_front([palette, &"colors", ColorRamp.with_slots(palette.colors, slots)])
	EditHistory.commit(undo_redo, "Change part color", _definition, changes)


func _add_row(text: String, control: Control, hint: String) -> void:
	var label: Label = Label.new()
	label.text = text
	label.tooltip_text = hint
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	_grid.add_child(label)
	control.tooltip_text = hint
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_child(control)


func _change(property: StringName, value: Variant) -> void:
	if _part != null and _part.get(property) != value:
		EditHistory.commit(undo_redo, "Change part", _definition, [[_part, property, value]])


## Returns the shade, light or base of [param base], whichever [param slot] is of its own.
func _follow(slot: StringName, base: StringName) -> StringName:
	if slot == ColorRamp.shade_slot(slot):
		return ColorRamp.shade_slot(base)
	if slot == ColorRamp.light_slot(slot):
		return ColorRamp.light_slot(base)
	return base
