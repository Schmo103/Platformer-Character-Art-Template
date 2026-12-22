@tool
extends VBoxContainer
## Draws ink marks (folds, creases, stitches, patches) on the selected part, by hand with
## brushes or in one click with stamps, and sets how the part takes light.

## Emitted when a mark or part should be shown in the Inspector.
signal resource_selected(resource: Resource)
## Emitted when a brush is picked up, which only works in edit mode.
signal pen_requested

const CharacterInker: GDScript = preload(
	"res://addons/character_designer/editor/tools/character_inker.gd"
)
const ColorRamp: GDScript = preload("res://addons/character_designer/editor/tools/color_ramp.gd")
const EditHistory: GDScript = preload(
	"res://addons/character_designer/editor/tools/edit_history.gd"
)
const InkBrushes: GDScript = preload("res://addons/character_designer/editor/tools/ink_brushes.gd")
const InkStamps: GDScript = preload("res://addons/character_designer/editor/tools/ink_stamps.gd")
const PaintTool: GDScript = preload("res://addons/character_designer/editor/tools/paint_tool.gd")
const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)
const PartTool: GDScript = preload("res://addons/character_designer/editor/tools/part_tool.gd")
const INK_STYLE: String = "res://addons/character_designer/presets/styles/heavy_ink.tres"
const OWN_COLOR: String = "Brush's own color"

## Undo history to record changes in. Without one, changes are made directly.
var undo_redo: EditorUndoRedoManager
## The preview to draw on.
var preview: SubViewportContainer

var _definition: CharacterDefinition
var _part: FilledPart
var _refresh_queued: bool = false
var _part_box: VBoxContainer
var _part_label: Label
var _material: OptionButton
var _layer: SpinBox
var _flush: CheckBox
var _shadow: HSlider
var _brush_buttons: Dictionary[StringName, Button] = {}
var _size: HSlider
var _color: OptionButton
var _marks: ItemList


func _ready() -> void:
	var ink_all: Button = _add_button(self, "Ink the whole character", ink_character)
	ink_all.tooltip_text = (
		"Adds folds, creases, strands and glints to every part that has no marks yet,\n"
		+ "sinks far limbs and hands into shadow, and picks the Heavy Ink style if the\n"
		+ "character has none. Press again after undo for another variation."
	)
	_part_label = Label.new()
	_part_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_part_label)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_part_box = VBoxContainer.new()
	_part_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_part_box)
	_add_part_settings()
	_add_brushes()
	_add_stamps()
	_add_marks()
	_refresh()


## Shows [param definition], with no part selected.
func set_definition(definition: CharacterDefinition) -> void:
	if _definition != null and _definition.changed.is_connected(_queue_refresh):
		_definition.changed.disconnect(_queue_refresh)
	_definition = definition
	_definition.changed.connect(_queue_refresh)
	set_part(null)


## Shows the marks and settings of [param part], or none for null.
func set_part(part: FilledPart) -> void:
	_part = part
	_refresh()


## Selects [param mark] in the list, or nothing for null.
func select_mark(mark: PartDetail) -> void:
	if _part == null:
		return
	_refresh_marks()
	_marks.deselect_all()
	for row: int in _marks.item_count:
		if mark != null and _marks_in(row).has(mark):
			_marks.select(row)
			_marks.ensure_current_is_visible()
			resource_selected.emit(mark)


## Gets every part ready for the ink look as one undo step. See [CharacterInker].
func ink_character() -> void:
	if _definition == null:
		return
	var changes: Array[Array] = CharacterInker.changes_for(_definition, randi(), _size.value)
	if _definition.style == null:
		changes.append([_definition, &"style", load(INK_STYLE)])
	EditHistory.commit(undo_redo, "Ink the whole character", _definition, changes)


## Puts the marks of [param stamp] on the selected part, in a new variation every time.
func put_stamp(stamp: StringName) -> void:
	if _part == null:
		return
	var details: Array[PartDetail] = InkStamps.stamped(
		_part, stamp, randi(), _size.value, _chosen_slot()
	)
	_set_details("Stamp %s" % InkStamps.LABELS[stamp][0], details)


## Draws with [param brush] along [param line], in the preview's world.
func draw_mark(line: PackedVector2Array, brush: StringName) -> void:
	if _part == null:
		return
	var to_part: Transform2D = (
		PartSurface.transform_of(preview.get_character(), _part).affine_inverse()
	)
	var points: PackedVector2Array = []
	for point: Vector2 in line:
		points.append(PartSurface.to_detail(_part, to_part * point))
	var details: Array[PartDetail] = _part.details.duplicate()
	details.append_array(InkBrushes.paint(brush, _part, points, _size.value, _chosen_slot()))
	_set_details("Draw %s" % InkBrushes.LABELS[brush][0], details)


func _set_details(action: String, details: Array[PartDetail]) -> void:
	EditHistory.commit(
		undo_redo, action, _definition, PartTool.detail_changes(_definition, _part, details)
	)


func _change_part(property: StringName, value: Variant) -> void:
	if _part != null and _part.get(property) != value:
		EditHistory.commit(undo_redo, "Change part", _definition, [[_part, property, value]])


func _chosen_slot() -> StringName:
	return &"" if _color.selected <= 0 else StringName(_color.get_item_text(_color.selected))


func _add_part_settings() -> void:
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	_part_box.add_child(grid)
	_material = OptionButton.new()
	_material.item_selected.connect(_on_material_selected)
	_add_row(grid, "Color", _material, "The palette color the part is made of.")
	_layer = SpinBox.new()
	_layer.min_value = -64
	_layer.max_value = 64
	_layer.value_changed.connect(func(value: float) -> void: _change_part(&"z_index", int(value)))
	_add_row(grid, "Layer", _layer, "Higher parts are drawn in front, and cast shadows down.")
	_shadow = _new_slider(0.0, 1.0, 0.05)
	_shadow.value_changed.connect(
		func(value: float) -> void: _change_part(&"hidden_in_shadow", value)
	)
	_add_row(
		grid, "Sink into shadow", _shadow, "Hides far limbs and hard-to-draw parts like hands."
	)
	_flush = CheckBox.new()
	_flush.text = "Yes"
	_flush.toggled.connect(func(on: bool) -> void: _change_part(&"flush", on))
	_add_row(
		grid, "Lies flat", _flush, "Joined to the part below, with no ink line or shadow between."
	)


func _add_brushes() -> void:
	_add_heading("Draw on the part")
	var buttons: HFlowContainer = HFlowContainer.new()
	_part_box.add_child(buttons)
	for brush: StringName in InkBrushes.LABELS:
		var button: Button = Button.new()
		button.text = InkBrushes.LABELS[brush][0]
		button.tooltip_text = InkBrushes.LABELS[brush][1]
		button.toggle_mode = true
		button.toggled.connect(_on_brush_toggled.bind(brush))
		buttons.add_child(button)
		_brush_buttons[brush] = button
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	_part_box.add_child(grid)
	_size = _new_slider(0.2, 3.0, 0.05)
	_size.value = 0.9
	_add_row(grid, "Line size", _size, "Width of new marks, in pixels.")
	_color = OptionButton.new()
	_add_row(grid, "Line color", _color, "Color of new marks.")


func _add_stamps() -> void:
	_add_heading("Add in one click (again for a new variation)")
	var buttons: HFlowContainer = HFlowContainer.new()
	_part_box.add_child(buttons)
	for stamp: StringName in InkStamps.LABELS:
		var button: Button = _add_button(buttons, InkStamps.LABELS[stamp][0], put_stamp.bind(stamp))
		button.tooltip_text = InkStamps.LABELS[stamp][1]


func _add_marks() -> void:
	_add_heading("Marks on the part")
	_marks = ItemList.new()
	_marks.select_mode = ItemList.SELECT_MULTI
	_marks.custom_minimum_size.y = 130
	_marks.multi_selected.connect(_on_mark_row_selected)
	_part_box.add_child(_marks)
	var row: HBoxContainer = HBoxContainer.new()
	_part_box.add_child(row)
	_add_button(row, "Delete", _delete_marks)
	_add_button(row, "Bring to front", _bring_to_front)
	_add_button(row, "Clear all", func() -> void: _set_details("Clear ink marks", []))


func _add_heading(text: String) -> void:
	_part_box.add_child(HSeparator.new())
	var label: Label = Label.new()
	label.text = text
	_part_box.add_child(label)


func _add_button(parent: Control, text: String, handler: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.pressed.connect(handler)
	parent.add_child(button)
	return button


func _add_row(grid: GridContainer, text: String, control: Control, hint: String) -> void:
	var label: Label = Label.new()
	label.text = text
	label.tooltip_text = hint
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	grid.add_child(label)
	control.tooltip_text = hint
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(control)


func _new_slider(low: float, high: float, step: float) -> HSlider:
	var slider: HSlider = HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.custom_minimum_size.x = 100
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return slider


func _queue_refresh() -> void:
	if not _refresh_queued:
		_refresh_queued = true
		_refresh.call_deferred()


func _refresh() -> void:
	_refresh_queued = false
	if not is_node_ready():
		return
	if _part != null and not _definition.parts.has(_part):
		_part = null
	_part_box.visible = _part != null
	if _part == null:
		_part_label.text = "Click a part of the character to draw on it."
		return
	_part_label.text = "Selected: %s" % _name_of(_part)
	_flush.set_pressed_no_signal(_part.flush)
	_shadow.set_value_no_signal(_part.hidden_in_shadow)
	_layer.set_value_no_signal(_part.z_index)
	_fill_slots(_material, _part.color_slot, true)
	_fill_slots(_color, _chosen_slot(), false)
	_refresh_marks()


func _refresh_marks() -> void:
	var selected: Array[PartDetail] = _selected_marks()
	_marks.clear()
	# The top mark first, like layers in a drawing program. Strokes of paint that follow each
	# other share a row, as there can be hundreds.
	var index: int = _part.details.size() - 1
	while index >= 0:
		var marks: Array[PartDetail] = [_part.details[index]]
		var title: String = _name_of(marks[0]) if marks[0] != null else "(empty)"
		while index > 0 and PaintTool.is_paint(marks[0]) and _is_same_paint(index):
			index -= 1
			marks.append(_part.details[index])
		if marks.size() > 1:
			title += " (%d strokes)" % marks.size()
		var row: int = _marks.add_item(title)
		_marks.set_item_metadata(row, marks)
		if marks[0] != null and selected.has(marks[0]):
			_marks.select(row, false)
		index -= 1


## Whether the details at [param index] and just below it are paint of the same brush.
func _is_same_paint(index: int) -> bool:
	var below: PartDetail = _part.details[index - 1]
	return below != null and below.resource_name == _part.details[index].resource_name


func _marks_in(row: int) -> Array[PartDetail]:
	return _marks.get_item_metadata(row)


func _name_of(resource: Resource) -> String:
	return resource.resource_name if resource.resource_name != "" else "Unnamed"


## Lists the palette's slots in [param options] with [param chosen] picked. With
## [param bases_only] shades and lights are left out.
func _fill_slots(options: OptionButton, chosen: StringName, bases_only: bool) -> void:
	options.clear()
	if not bases_only:
		options.add_item(OWN_COLOR)
	var slots: Array[StringName] = []
	if _definition.palette != null:
		slots = _definition.palette.colors.keys()
	slots.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for slot: StringName in slots:
		if not bases_only or slot == ColorRamp.base_of(slot) or slot == chosen:
			options.add_item(String(slot))
			if slot == chosen:
				options.select(options.item_count - 1)


func _on_material_selected(index: int) -> void:
	var slot: StringName = StringName(_material.get_item_text(index))
	if _part == null or slot == _part.color_slot:
		return
	var old_base: StringName = ColorRamp.base_of(_part.color_slot)
	var changes: Array[Array] = [[_part, &"color_slot", slot]]
	var slots: Array[StringName] = []
	# The part's own shades and marks follow it to the new color.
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


## Returns the shade, light or base of [param base], whichever [param slot] is of its own.
func _follow(slot: StringName, base: StringName) -> StringName:
	if slot == ColorRamp.shade_slot(slot):
		return ColorRamp.shade_slot(base)
	if slot == ColorRamp.light_slot(slot):
		return ColorRamp.light_slot(base)
	return base


func _on_brush_toggled(on: bool, brush: StringName) -> void:
	if not on:
		preview.put_pen_down()
		return
	pen_requested.emit()
	preview.pick_pen_up(draw_mark.bind(brush), InkBrushes.is_area(brush))
	_brush_buttons[brush].set_pressed_no_signal(true)


## Pops the brush buttons out. Called when the pen is put down.
func release_brushes() -> void:
	for button: Button in _brush_buttons.values():
		button.set_pressed_no_signal(false)


func _selected_marks() -> Array[PartDetail]:
	var marks: Array[PartDetail] = []
	for row: int in _marks.get_selected_items():
		marks.append_array(_marks_in(row))
	return marks


func _on_mark_row_selected(row: int, selected: bool) -> void:
	if selected:
		var mark: PartDetail = _marks_in(row)[0]
		preview.select_mark(mark)
		resource_selected.emit(mark)


func _delete_marks() -> void:
	var gone: Array[PartDetail] = _selected_marks()
	var kept: Array[PartDetail] = _part.details.filter(
		func(detail: PartDetail) -> bool: return not gone.has(detail)
	)
	if kept.size() < _part.details.size():
		preview.select_mark(null)
		_set_details("Delete ink marks", kept)


func _bring_to_front() -> void:
	var raised: Array[PartDetail] = _selected_marks()
	raised.reverse()
	var details: Array[PartDetail] = _part.details.filter(
		func(detail: PartDetail) -> bool: return not raised.has(detail)
	)
	details.append_array(raised)
	_set_details("Bring ink marks to front", details)
