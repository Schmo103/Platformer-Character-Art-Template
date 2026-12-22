@tool
extends VBoxContainer
## The Shape tab: every tool that changes the outline of a part or draws a new one, each with
## a key, and the settings of the selected part.

## Emitted when a key of one of these tools is pressed while another tab is open.
signal tab_requested
## Emitted when the outline of a new part is drawn.
signal part_drawn(part: BodyPart)
## Emitted when a tool can't be used, with the reason.
signal refused(reason: String)

## Tools that draw loops with the preview's pen instead of being a preview tool.
enum Pen { NEW_PART, OUTLINE, ADD, CUT }

const EditHistory: GDScript = preload(
	"res://addons/character_designer/editor/tools/edit_history.gd"
)
const LabeledPanel: GDScript = preload(
	"res://addons/character_designer/editor/panels/labeled_panel.gd"
)
const PartSettings: GDScript = preload(
	"res://addons/character_designer/editor/panels/part_settings.gd"
)
const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)
const PartTool: GDScript = preload("res://addons/character_designer/editor/tools/part_tool.gd")
const PreviewPanel: GDScript = preload(
	"res://addons/character_designer/editor/preview/preview_panel.gd"
)
const ShapeTool: GDScript = preload("res://addons/character_designer/editor/tools/shape_tool.gd")
const HINT_NEW_PART: String = "Draw the outline of a new part for the selected bone"
const HINT_OUTLINE: String = "Draw a loop. It becomes the new shape of the part. Its marks stay"
const HINT_ADD: String = "Draw a loop over the edge of the part to add to its shape"
const HINT_CUT: String = "Draw a loop over the edge of the part to cut that away"

## Undo history to record changes in. Without one, changes are made directly.
var undo_redo: EditorUndoRedoManager:
	set(value):
		undo_redo = value
		_settings.undo_redo = value
## The preview the tools work in.
var preview: SubViewportContainer:
	set(value):
		preview = value
		preview.tool_key_pressed.connect(_on_key_pressed)
		preview.state_changed.connect(_sync)
		_sync()

var _definition: CharacterDefinition
var _selected: Resource
var _part: FilledPart
var _refresh_queued: bool = false
var _tools: Dictionary[PreviewPanel.Tool, Button] = {}
var _pens: Dictionary[Pen, Button] = {}
var _keys: Dictionary[Key, Button] = {}
var _held_pen: int = -1
var _part_label: Label
var _settings: PanelContainer = PartSettings.new()


func _ready() -> void:
	_part_label = Label.new()
	_part_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_part_label)
	var move: HFlowContainer = _add_group("Move and bend")
	_add_tool(move, PreviewPanel.Tool.SELECT, "Select", KEY_V, "Click a part, drag its points.")
	_add_tool(
		move, PreviewPanel.Tool.PUSH, "Push", KEY_G, "Push the edge of a part around like clay."
	)
	var draw: HFlowContainer = _add_group("Draw")
	_add_pen(draw, Pen.NEW_PART, "Draw part", KEY_D, HINT_NEW_PART)
	_add_pen(draw, Pen.OUTLINE, "New outline", KEY_R, HINT_OUTLINE)
	_add_pen(draw, Pen.ADD, "Add", KEY_A, HINT_ADD)
	_add_pen(draw, Pen.CUT, "Cut", KEY_X, HINT_CUT)
	add_child(_settings)
	_refresh()


func set_definition(definition: CharacterDefinition) -> void:
	if _definition != null and _definition.changed.is_connected(_queue_refresh):
		_definition.changed.disconnect(_queue_refresh)
	_definition = definition
	_definition.changed.connect(_queue_refresh)
	set_selected(null)


## Works on [param resource] from now on, if it is a part. New parts can also go on a bone.
func set_selected(resource: Resource) -> void:
	_selected = resource
	_part = resource as FilledPart
	_refresh()


## Uses [param loop], in the preview's world, for [param pen].
func use_loop(loop: PackedVector2Array, pen: Pen) -> void:
	if pen == Pen.NEW_PART:
		_draw_part(loop)
		return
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
		refused.emit(
			(
				"Cloth can't be added to or cut. Use Push or New outline on it"
				if _part is ClothPart
				else "Nothing changed. Draw the loop across the edge of the selected part"
			)
		)


## Adds a part with the outline [param loop] to the selected bone, or on top of the selected
## part.
func _draw_part(loop: PackedVector2Array) -> void:
	var bone_name: StringName = _selected_bone()
	var bone: Node2D = preview.get_character().get_bone(bone_name)
	preview.put_pen_down()
	if bone == null:
		return
	var points: PackedVector2Array = bone.global_transform.affine_inverse() * loop
	part_drawn.emit(PartTool.new_shape(_definition, bone_name, points, _part))


## Returns the bone that is selected, or that the selected part is on, or an empty name.
func _selected_bone() -> StringName:
	if _selected is BodyPart:
		return (_selected as BodyPart).bone_name
	if _selected is BoneDefinition:
		return (_selected as BoneDefinition).name
	return &""


func _choose(tool: PreviewPanel.Tool) -> void:
	preview.put_pen_down()
	preview.tool = tool
	preview.edit_mode = true


func _pick_pen(pen: Pen) -> void:
	if _held_pen == pen:
		preview.put_pen_down()
		return
	if pen == Pen.NEW_PART and _selected_bone() == &"":
		_sync()
		refused.emit("First pick the bone or part to draw the new part on")
		return
	if pen != Pen.NEW_PART and _part == null:
		_sync()
		refused.emit("First click the part to change, then use this")
		return
	preview.edit_mode = true
	preview.pick_pen_up(use_loop.bind(pen), true, _hint_of(pen))
	_held_pen = pen
	_sync()


func _hint_of(pen: Pen) -> String:
	match pen:
		Pen.NEW_PART:
			return HINT_NEW_PART
		Pen.OUTLINE:
			return HINT_OUTLINE
		Pen.ADD:
			return HINT_ADD
	return HINT_CUT


## Presses in the button of the tool in use.
func _sync() -> void:
	if not preview.is_pen_held():
		_held_pen = -1
	for tool: PreviewPanel.Tool in _tools:
		_tools[tool].set_pressed_no_signal(
			preview.edit_mode and not preview.is_pen_held() and preview.tool == tool
		)
	for pen: Pen in _pens:
		_pens[pen].set_pressed_no_signal(pen == _held_pen)


func _queue_refresh() -> void:
	if not _refresh_queued:
		_refresh_queued = true
		_refresh.call_deferred()


func _refresh() -> void:
	_refresh_queued = false
	if not is_node_ready():
		return
	if _part != null and not _definition.parts.has(_part):
		_selected = null
		_part = null
	_part_label.text = "Click a part of the character to change it."
	if _part != null:
		_part_label.text = "Selected: %s" % _part.resource_name
	elif _selected_bone() != &"":
		_part_label.text = "Selected: the bone %s" % _selected_bone()
	_settings.show_part(_definition, _part)


func _on_key_pressed(key: Key) -> void:
	if _keys.has(key):
		tab_requested.emit()
		_keys[key].pressed.emit()


func _add_group(title: String) -> HFlowContainer:
	var group: PanelContainer = LabeledPanel.new(title)
	add_child(group)
	var flow: HFlowContainer = HFlowContainer.new()
	group.content.add_child(flow)
	return flow


func _add_tool(
	parent: Control, tool: PreviewPanel.Tool, text: String, key: Key, hint: String
) -> void:
	_tools[tool] = _add_toggle(parent, text, key, hint, _choose.bind(tool))


func _add_pen(parent: Control, pen: Pen, text: String, key: Key, hint: String) -> void:
	_pens[pen] = _add_toggle(parent, text, key, hint, _pick_pen.bind(pen))


func _add_toggle(
	parent: Control, text: String, key: Key, hint: String, handler: Callable
) -> Button:
	var button: Button = LabeledPanel.add_button(parent, text, hint, handler, key)
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	_keys[key] = button
	return button
