@tool
extends VBoxContainer
## The Paint tab: textured brushes to draw on the character with, patterns that cover a part
## or an area of it, and the color, size and pressure they are used with.

## Emitted when a brush is picked, so that the preview changes to the paint tool.
signal paint_requested
## Emitted when an area is about to be drawn, which only works in edit mode.
signal pen_requested
## Emitted when painting starts on another part than the selected one.
signal part_chosen(part: BodyPart)

const BrushLibrary: GDScript = preload(
	"res://addons/character_designer/editor/tools/brush_library.gd"
)
const BrushPicture: GDScript = preload(
	"res://addons/character_designer/editor/panels/brush_picture.gd"
)
const ColorRamp: GDScript = preload("res://addons/character_designer/editor/tools/color_ramp.gd")
const EditHistory: GDScript = preload(
	"res://addons/character_designer/editor/tools/edit_history.gd"
)
const PaintTool: GDScript = preload("res://addons/character_designer/editor/tools/paint_tool.gd")
const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)
const PartTool: GDScript = preload("res://addons/character_designer/editor/tools/part_tool.gd")
const PreviewPanel: GDScript = preload(
	"res://addons/character_designer/editor/preview/preview_panel.gd"
)
const PICTURE_FILTER: String = "*.png,*.jpg,*.jpeg,*.webp"
const SWATCH_SIZE: Vector2 = Vector2(24, 24)

## Undo history to record changes in. Without one, changes are made directly.
var undo_redo: EditorUndoRedoManager
## The preview to paint in.
var preview: SubViewportContainer:
	set(value):
		preview = value
		preview.brush_resized.connect(_on_brush_resized)
		_equip()

var _definition: CharacterDefinition
var _part: FilledPart
var _brush: PaintBrush
## The color picked, or empty for the brush's own.
var _slot: StringName = &""
var _refresh_queued: bool = false
var _part_label: Label
var _brush_grid: HFlowContainer
var _pattern_grid: HFlowContainer
var _brush_group: ButtonGroup = ButtonGroup.new()
var _swatches: HFlowContainer
var _size: HSlider
var _pressure: HSlider
var _pattern_size: HSlider
var _pattern_angle: HSlider
var _only_area: CheckBox
var _eraser_size: float = 5.0


func _ready() -> void:
	_part_label = Label.new()
	_part_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_part_label)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	_add_heading(box, "Color")
	_swatches = HFlowContainer.new()
	box.add_child(_swatches)
	_add_heading(box, "Brushes")
	_brush_grid = HFlowContainer.new()
	box.add_child(_brush_grid)
	var strokes: GridContainer = _add_grid(box)
	_size = _add_slider(strokes, "Size", 0.4, 40.0, "Width of the brush. Shift+scroll or [ and ].")
	_size.exp_edit = true
	_size.value_changed.connect(_on_size_changed)
	_pressure = _add_slider(
		strokes,
		"Pressure",
		0.1,
		1.0,
		"Lighter leaves less paint and more gaps. A pen adds its own."
	)
	_pressure.value = 1.0
	_add_heading(box, "Cover with a pattern (click again to remove)")
	_pattern_grid = HFlowContainer.new()
	box.add_child(_pattern_grid)
	var patterns: GridContainer = _add_grid(box)
	_pattern_size = _add_slider(patterns, "Scale", 0.25, 4.0, "Scale of the next pattern.")
	_pattern_size.value = 1.0
	_pattern_angle = _add_slider(patterns, "Turn", -90.0, 90.0, "Turns the next pattern.")
	_pattern_angle.step = 1.0
	_pattern_angle.value = 0.0
	_only_area = CheckBox.new()
	_only_area.text = "Only inside a loop I draw"
	box.add_child(_only_area)
	box.add_child(HSeparator.new())
	var row: HFlowContainer = HFlowContainer.new()
	box.add_child(row)
	_add_button(
		row,
		"New brush from a picture",
		(
			"Pick any image. It paints where the image is dark, or solid if it has a see-through\n"
			+ "background. Wide images become brushes, the others patterns."
		),
		_show_picture_dialog
	)
	_add_button(row, "Clear paint", "Removes all paint and patterns from the part.", clear_paint)
	_fill_brushes()
	_refresh()


## Shows [param definition], with no part selected.
func set_definition(definition: CharacterDefinition) -> void:
	if _definition != null and _definition.changed.is_connected(_queue_refresh):
		_definition.changed.disconnect(_queue_refresh)
	_definition = definition
	_definition.changed.connect(_queue_refresh)
	set_part(null)


## Paints on [param part] from now on, or on whichever part is painted on first for null.
func set_part(part: FilledPart) -> void:
	_part = part
	_refresh()


## Picks up [param brush].
func choose_brush(brush: PaintBrush) -> void:
	_brush = brush
	_size.set_value_no_signal(brush.size)
	paint_requested.emit()
	_equip()


## Uses the palette color [param slot], or the brush's own for an empty one.
func choose_color(slot: StringName) -> void:
	_slot = slot


## Hands the preview's brush what it needs for the tool that is in use.
func update_tool() -> void:
	_equip()


## Paints a stroke along [param line], in the preview's world, pressed down by
## [param pressures] at each point.
func paint(line: PackedVector2Array, pressures: PackedFloat32Array) -> void:
	if _part == null or _brush == null:
		return
	var details: Array[PartDetail] = _part.details.duplicate()
	details.append(_stroke(_part, _to_part() * line, pressures))
	_set_details("Paint", details)


## Rubs out what is on the part along [param line], in the preview's world.
func erase(line: PackedVector2Array, _pressures: PackedFloat32Array) -> void:
	if _part == null:
		return
	var details: Array[PartDetail] = PaintTool.erased(_part, _to_part() * line, _eraser_size * 0.5)
	if details != _part.details:
		_set_details("Erase", details)


## Covers the part with [param pattern], or takes it off if it is on with these settings.
## With "Only inside a loop" on, the pen is picked up to draw where.
func use_pattern(pattern: PaintBrush) -> void:
	if _only_area.button_pressed:
		pen_requested.emit()
		preview.pick_pen_up(_fill_loop.bind(pattern), true)
		return
	if _part == null:
		return
	var details: Array[PartDetail] = _patterned(pattern, [])
	if _is_on_already(details):
		details = PaintTool.without_cover(pattern, _part)
	_set_details("Cover with %s" % pattern.resource_name, details)


func clear_paint() -> void:
	if _part != null:
		var kept: Array[PartDetail] = _part.details.filter(
			func(detail: PartDetail) -> bool: return not PaintTool.is_paint(detail)
		)
		_set_details("Clear paint", kept)


func _fill_loop(loop: PackedVector2Array, pattern: PaintBrush) -> void:
	_on_stroke_started(PartSurface.bounds_of(loop).get_center())
	preview.put_pen_down()
	if _part != null:
		_set_details("Fill with %s" % pattern.resource_name, _patterned(pattern, _to_part() * loop))


func _patterned(pattern: PaintBrush, loop: PackedVector2Array) -> Array[PartDetail]:
	return PaintTool.with_pattern(
		pattern,
		_part,
		loop,
		pattern.pattern_size * _pattern_size.value,
		deg_to_rad(_pattern_angle.value),
		_slot
	)


## Whether everything that is new in [param details] looks like something the part has.
func _is_on_already(details: Array[PartDetail]) -> bool:
	for detail: PartDetail in details:
		if not _part.details.has(detail) and not _part.details.any(_looks_like.bind(detail)):
			return false
	return true


func _looks_like(a: PartDetail, b: PartDetail) -> bool:
	if a == null:
		return false
	for property: StringName in [
		&"texture", &"texture_size", &"texture_angle", &"color_slot", &"points", &"erased"
	]:
		if a.get(property) != b.get(property):
			return false
	return true


func _stroke(
	part: FilledPart, line: PackedVector2Array, pressures: PackedFloat32Array
) -> PartDetail:
	var pressed: PackedFloat32Array = pressures.duplicate()
	for index: int in pressed.size():
		pressed[index] *= _pressure.value
	return PaintTool.stroke(_brush, part, line, pressed, _size.value, _slot)


## Returns the stroke as it will look on the part, for showing it while it is drawn.
func _look(line: PackedVector2Array, pressures: PackedFloat32Array) -> PaintMesh:
	if _part == null or _brush == null:
		return null
	# A shape has its details in pixels, which cloth doesn't.
	var canvas: ShapePart = ShapePart.new()
	canvas.color_slot = _part.color_slot
	canvas.details = [_stroke(canvas, _to_part() * line, pressures)]
	var palette: Palette = Palette.new()
	palette.colors = ColorRamp.with_slots(_definition.palette.colors, canvas.get_slots())
	var painter: PartPainter = PartPainter.new()
	painter.setup(canvas, palette)
	var unmoved: Callable = func(corners: PackedVector2Array) -> PackedVector2Array: return corners
	var mesh: PaintMesh = painter.paint_details(PartSurface.outline_of(_part), unmoved, 0.1)
	mesh.points = _to_part().affine_inverse() * mesh.points
	return mesh


func _to_part() -> Transform2D:
	return PartSurface.transform_of(preview.get_character(), _part).affine_inverse()


func _set_details(action: String, details: Array[PartDetail]) -> void:
	EditHistory.commit(
		undo_redo, action, _definition, PartTool.detail_changes(_definition, _part, details)
	)


## Moves on to the part under the brush when it isn't on the selected one.
func _on_stroke_started(world: Vector2) -> void:
	if preview.show_alone and _part != null:
		return
	if _part != null:
		var outline: PackedVector2Array = PartSurface.outline_of(_part)
		if Geometry2D.is_point_in_polygon(_to_part() * world, outline):
			return
	var under: FilledPart = PartSurface.part_at(preview.get_character(), world) as FilledPart
	if under != null and under != _part:
		part_chosen.emit(under)


func _equip() -> void:
	if preview == null or not is_node_ready():
		return
	var brush: Node2D = preview.get_brush()
	var erasing: bool = preview.tool == PreviewPanel.Tool.ERASE
	brush.on_started = _on_stroke_started
	brush.on_stroke = erase if erasing else paint
	brush.look = Callable() if erasing else _look
	brush.size = _eraser_size if erasing else _size.value


func _on_size_changed(value: float) -> void:
	if preview.tool != PreviewPanel.Tool.ERASE:
		preview.get_brush().size = value


func _on_brush_resized(factor: float) -> void:
	match preview.tool:
		PreviewPanel.Tool.PAINT:
			_size.value *= factor
		PreviewPanel.Tool.ERASE:
			_eraser_size = clampf(_eraser_size * factor, 0.4, 60.0)
			preview.get_brush().size = _eraser_size
		PreviewPanel.Tool.PUSH:
			var push: Node2D = preview.get_push()
			push.size = clampf(push.size * factor, 2.0, 120.0)


func _fill_brushes() -> void:
	for grid: HFlowContainer in [_brush_grid, _pattern_grid]:
		for child: Node in grid.get_children():
			grid.remove_child(child)
			child.queue_free()
	for brush: PaintBrush in BrushLibrary.find(false):
		var button: Button = _add_picture_button(_brush_grid, brush)
		button.toggle_mode = true
		button.button_group = _brush_group
		button.pressed.connect(choose_brush.bind(brush))
		if _brush == null:
			_brush = brush
			_size.set_value_no_signal(brush.size)
		button.set_pressed_no_signal(brush == _brush)
	for pattern: PaintBrush in BrushLibrary.find(true):
		_add_picture_button(_pattern_grid, pattern).pressed.connect(use_pattern.bind(pattern))


func _add_picture_button(grid: Control, brush: PaintBrush) -> Button:
	var button: Button = Button.new()
	button.tooltip_text = "%s\n%s" % [brush.resource_name, brush.hint]
	button.custom_minimum_size = BrushPicture.PICTURE_SIZE + Vector2(4, 22)
	var box: VBoxContainer = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(box)
	var picture: Control = BrushPicture.new()
	picture.brush = brush
	box.add_child(picture)
	var label: Label = Label.new()
	label.text = brush.resource_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override(&"font_size", 11)
	box.add_child(label)
	grid.add_child(button)
	return button


func _queue_refresh() -> void:
	if not _refresh_queued:
		_refresh_queued = true
		_refresh.call_deferred()


func _refresh() -> void:
	_refresh_queued = false
	if not is_node_ready() or _definition == null:
		return
	if _part != null and not _definition.parts.has(_part):
		_part = null
	_part_label.text = "Paint anywhere on the character."
	if _part != null:
		_part_label.text = "Painting on: %s" % _part.resource_name
	_fill_swatches()


## Lists the palette's colors, those of the selected part first.
func _fill_swatches() -> void:
	for child: Node in _swatches.get_children():
		_swatches.remove_child(child)
		child.queue_free()
	var colors: Dictionary[StringName, Color] = {}
	if _definition.palette != null:
		colors = _definition.palette.colors
	var first: Array[StringName] = [ColorRamp.INK_SLOT]
	if _part != null and _part.color_slot != &"":
		var base: StringName = _part.color_slot
		first = [base, ColorRamp.shade_slot(base), ColorRamp.light_slot(base), ColorRamp.INK_SLOT]
	var shown: Dictionary[StringName, Color] = ColorRamp.with_slots(colors, first)
	var rest: Array[StringName] = shown.keys()
	rest.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for slot: StringName in rest:
		if not first.has(slot):
			first.append(slot)
	if _slot != &"" and not shown.has(_slot):
		_slot = &""
	var group: ButtonGroup = ButtonGroup.new()
	var own: Button = _add_button(
		_swatches, "Auto", "Each brush picks a fitting color: ink, shade or light.", Callable()
	)
	_set_up_swatch(own, group, &"")
	for slot: StringName in first:
		var swatch: Button = _add_button(_swatches, "", String(slot), Callable())
		var fill: ColorRect = ColorRect.new()
		fill.color = shown[slot]
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill.set_anchors_and_offsets_preset(
			Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4
		)
		swatch.add_child(fill)
		_set_up_swatch(swatch, group, slot)


func _set_up_swatch(swatch: Button, group: ButtonGroup, slot: StringName) -> void:
	swatch.custom_minimum_size = SWATCH_SIZE
	swatch.toggle_mode = true
	swatch.button_group = group
	swatch.set_pressed_no_signal(slot == _slot)
	swatch.pressed.connect(choose_color.bind(slot))


func _show_picture_dialog() -> void:
	var dialog: EditorFileDialog = EditorFileDialog.new()
	dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
	dialog.add_filter(PICTURE_FILTER, "Pictures")
	dialog.file_selected.connect(add_brush_from)
	dialog.visibility_changed.connect(
		func() -> void:
			if not dialog.visible:
				dialog.queue_free.call_deferred()
	)
	add_child(dialog)
	dialog.popup_file_dialog()


## Makes a brush of the image file at [param path] and adds it to the user's own.
func add_brush_from(path: String) -> void:
	var picture: Image = Image.load_from_file(path)
	if picture == null or picture.is_empty():
		push_warning("%s can't be opened as a picture." % path)
		return
	var label: String = path.get_file().get_basename().capitalize()
	var brush: PaintBrush = BrushLibrary.from_picture(picture, label)
	if BrushLibrary.save(brush):
		_fill_brushes()


func _add_heading(parent: Control, text: String) -> void:
	parent.add_child(HSeparator.new())
	var label: Label = Label.new()
	label.text = text
	parent.add_child(label)


func _add_grid(parent: Control) -> GridContainer:
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	parent.add_child(grid)
	return grid


func _add_slider(
	grid: GridContainer, text: String, low: float, high: float, hint: String
) -> HSlider:
	var label: Label = Label.new()
	label.text = text
	label.tooltip_text = hint
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	grid.add_child(label)
	var slider: HSlider = HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.05
	slider.tooltip_text = hint
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_child(slider)
	return slider


func _add_button(parent: Control, text: String, hint: String, handler: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.tooltip_text = hint
	if handler.is_valid():
		button.pressed.connect(handler)
	parent.add_child(button)
	return button
