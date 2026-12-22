@tool
extends VBoxContainer
## The toolbar above the preview: every way to change the character's art by hand, each with
## a key, and a line that says how the one in use works.

## Emitted when a tool is picked. [param tool] is one of the preview's Tool values.
signal tool_chosen(tool: int)
## Emitted when a tool needs the character to hold still in edit mode.
signal edit_requested

## Tools that draw one line with the preview's pen instead of being a preview tool.
enum Pen { OUTLINE, ADD, CUT }

const EditHistory: GDScript = preload(
	"res://addons/character_designer/editor/tools/edit_history.gd"
)
const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)
const PreviewPanel: GDScript = preload(
	"res://addons/character_designer/editor/preview/preview_panel.gd"
)
const ShapeTool: GDScript = preload("res://addons/character_designer/editor/tools/shape_tool.gd")
const HINT_RESTING: String = "Pick a tool to change the character's art by hand"
const HINT_MARKS: String = "Drag a mark or its points. Ctrl+click adds one, Shift+click removes one"
const HINT_NO_PART: String = "First click the part to change, then use this"

## Undo history to record changes in. Without one, changes are made directly.
var undo_redo: EditorUndoRedoManager
## The preview the tools work in.
var preview: SubViewportContainer:
	set(value):
		preview = value
		preview.tool_key_pressed.connect(_on_key_pressed)
		preview.pen_put_down.connect(update_buttons)

var _definition: CharacterDefinition
var _part: FilledPart
var _tools: Dictionary[int, Button] = {}
var _pens: Dictionary[int, Button] = {}
var _keys: Dictionary[Key, Button] = {}
var _hints: Dictionary[Button, String] = {}
var _held_pen: int = -1
var _bar: HFlowContainer
var _hint: Label


func _ready() -> void:
	_bar = HFlowContainer.new()
	add_child(_bar)
	_add_tool(
		PreviewPanel.Tool.SELECT,
		"Select",
		KEY_V,
		(
			"Click a part to select it, then drag its blue points. Ctrl+click adds a point,"
			+ " Shift+click removes one. Circles and squares are bones"
		)
	)
	_add_tool(
		PreviewPanel.Tool.PUSH,
		"Push",
		KEY_G,
		(
			"Drag the edge of a part to push it around like clay. Works on cloth too."
			+ " Shift+scroll changes the size"
		)
	)
	_bar.add_child(VSeparator.new())
	_add_pen(
		Pen.OUTLINE,
		"New outline",
		KEY_R,
		"Draw a loop. It becomes the new shape of the selected part, and its marks stay"
	)
	_add_pen(Pen.ADD, "Add", KEY_A, "Draw a loop over the edge of the part to add to its shape")
	_add_pen(Pen.CUT, "Cut", KEY_X, "Draw a loop over the edge of the part to cut that away")
	_bar.add_child(VSeparator.new())
	_add_tool(
		PreviewPanel.Tool.PAINT,
		"Paint",
		KEY_B,
		(
			"Paint on any part with the brush from the Paint tab. Shift+scroll changes the size,"
			+ " scroll zooms, right-drag moves the view"
		)
	)
	_add_tool(
		PreviewPanel.Tool.ERASE,
		"Erase",
		KEY_E,
		"Rubs out paint, patterns and ink on the selected part. Shift+scroll changes the size"
	)
	_bar.add_child(VSeparator.new())
	var alone: Button = _add_button(
		"Show alone", KEY_H, "Hide the other parts, to get at one that is behind them."
	)
	alone.toggle_mode = true
	alone.toggled.connect(_on_alone_toggled)
	_add_button("Zoom to part", KEY_F, "Fill the view with the selected part.").pressed.connect(
		func() -> void: preview.frame(_part)
	)
	_add_button("Whole character", KEY_C, "Show all of the character.").pressed.connect(
		func() -> void: preview.frame(null)
	)
	_hint = Label.new()
	_hint.text = HINT_RESTING
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.modulate.a = 0.75
	add_child(_hint)
	# Always room for two lines, so that the preview doesn't jump when the hint changes.
	_hint.custom_minimum_size.y = _hint.get_line_height() * 2.0


func set_definition(definition: CharacterDefinition) -> void:
	_definition = definition
	set_part(null)


## Works on [param part] from now on.
func set_part(part: FilledPart) -> void:
	_part = part


## Changes the preview to [param tool], one of its Tool values.
func choose(tool: int) -> void:
	preview.put_pen_down()
	preview.tool = tool
	edit_requested.emit()
	tool_chosen.emit(tool)
	update_buttons()


## Presses in the button of the tool in use, and shows how it works.
func update_buttons() -> void:
	if preview == null:
		return
	if _held_pen >= 0 and not preview.is_pen_held():
		_held_pen = -1
	var text: String = HINT_MARKS if preview.edit_mode else HINT_RESTING
	for tool: int in _tools:
		var on: bool = preview.edit_mode and _held_pen < 0 and preview.tool == tool
		_tools[tool].set_pressed_no_signal(on)
		if on:
			text = _hints[_tools[tool]]
	for pen: int in _pens:
		_pens[pen].set_pressed_no_signal(pen == _held_pen)
		if pen == _held_pen:
			text = _hints[_pens[pen]]
	_hint.text = text


## Reshapes the selected part with [param loop], in the preview's world, for [param pen].
func use_loop(loop: PackedVector2Array, pen: int) -> void:
	if _part == null:
		return
	var character: ProceduralCharacter2D = preview.get_character()
	var drawn: PackedVector2Array = (
		PartSurface.transform_of(character, _part).affine_inverse() * loop
	)
	var changes: Array[Array] = []
	if pen == Pen.OUTLINE:
		changes = ShapeTool.redrawn(_part, drawn)
	elif _part is ShapePart:
		changes = ShapeTool.joined(_part as ShapePart, drawn, pen == Pen.CUT)
	EditHistory.commit(undo_redo, _pens[pen].text, _definition, changes)
	if pen == Pen.OUTLINE:
		preview.put_pen_down()
	elif changes.is_empty():
		_hint.text = (
			"Cloth can't be added to or cut. Use Push or New outline on it"
			if _part is ClothPart
			else "Nothing changed. Draw the loop across the edge of the selected part"
		)


func _pick_pen(pen: int) -> void:
	if _held_pen == pen:
		preview.put_pen_down()
		return
	if _part == null:
		update_buttons()
		_hint.text = HINT_NO_PART
		return
	edit_requested.emit()
	preview.pick_pen_up(use_loop.bind(pen), true)
	_held_pen = pen
	update_buttons()


func _on_alone_toggled(on: bool) -> void:
	preview.show_alone = on
	if on:
		edit_requested.emit()


func _on_key_pressed(key: Key) -> void:
	if not _keys.has(key):
		return
	var button: Button = _keys[key]
	if button.toggle_mode and not _hints.has(button):
		button.button_pressed = not button.button_pressed
	else:
		button.pressed.emit()


func _add_tool(tool: int, text: String, key: Key, hint: String) -> void:
	var button: Button = _add_button(text, key, hint)
	button.toggle_mode = true
	button.pressed.connect(choose.bind(tool))
	_tools[tool] = button
	_hints[button] = hint


func _add_pen(pen: int, text: String, key: Key, hint: String) -> void:
	var button: Button = _add_button(text, key, hint)
	button.toggle_mode = true
	button.pressed.connect(_pick_pen.bind(pen))
	_pens[pen] = button
	_hints[button] = hint


func _add_button(text: String, key: Key, hint: String) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.tooltip_text = "%s\nKey: %s" % [hint, OS.get_keycode_string(key)]
	button.focus_mode = Control.FOCUS_NONE
	_bar.add_child(button)
	_keys[key] = button
	return button
