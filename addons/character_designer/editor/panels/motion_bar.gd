@tool
extends HFlowContainer
## Preview controls under the preview: mode, state, speed, facing, pause, frame step and bones.

## Emitted when edit mode is turned on or off.
signal edit_mode_changed(on: bool)

const PuppetDriver: GDScript = preload(
	"res://addons/character_designer/editor/preview/puppet_driver.gd"
)
const PreviewPanel: GDScript = preload(
	"res://addons/character_designer/editor/preview/preview_panel.gd"
)

## The preview these controls drive.
var preview: SubViewportContainer:
	set(value):
		preview = value
		preview.paused_changed.connect(_sync)
		_sync()

var _mode: OptionButton
var _state: OptionButton
var _speed: HSlider
var _face_left: CheckBox
var _pause: Button
var _step: Button
var _bones: CheckBox
var _edit: CheckBox
var _hint: Label


func _ready() -> void:
	_edit = _add_check("Edit", false, _on_edit_toggled)
	_mode = _add_options(["Puppet", "Playground"], _on_mode_selected)
	_state = _add_options(["Idle", "Walk", "Run", "Jump", "Fall"], _on_state_selected)
	_add_label("Speed")
	_speed = HSlider.new()
	_speed.min_value = 0.1
	_speed.max_value = 1.5
	_speed.step = 0.05
	_speed.value = 1.0
	_speed.custom_minimum_size = Vector2(100, 0)
	_speed.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_speed.value_changed.connect(func(value: float) -> void: preview.puppet.speed_scale = value)
	add_child(_speed)
	_face_left = _add_check("Face left", false, _on_face_left_toggled)
	_pause = _add_button("Pause", _on_pause_pressed)
	_step = _add_button("Step", func() -> void: preview.step_frame())
	_bones = _add_check("Bones", true, func(on: bool) -> void: preview.show_bones = on)
	_hint = _add_label("")
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(240, 0)
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sync()


func _add_options(labels: Array[String], handler: Callable) -> OptionButton:
	var options: OptionButton = OptionButton.new()
	for label: String in labels:
		options.add_item(label)
	options.item_selected.connect(handler)
	add_child(options)
	return options


func _add_check(label: String, on: bool, handler: Callable) -> CheckBox:
	var check: CheckBox = CheckBox.new()
	check.text = label
	check.button_pressed = on
	check.toggled.connect(handler)
	add_child(check)
	return check


func _add_button(label: String, handler: Callable) -> Button:
	var button: Button = Button.new()
	button.text = label
	button.pressed.connect(handler)
	add_child(button)
	return button


func _add_label(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	add_child(label)
	return label


## Turns edit mode on or off as if the Edit box were clicked.
func set_edit_mode(on: bool) -> void:
	_edit.set_pressed_no_signal(on)
	_on_edit_toggled(on)


## Shows the character in [param state] as if it were picked from the list, out of edit mode
## and the playground.
func show_state(state: PuppetDriver.State) -> void:
	if preview.edit_mode:
		set_edit_mode(false)
	if preview.mode != PreviewPanel.Mode.PUPPET:
		_mode.select(PreviewPanel.Mode.PUPPET)
		_on_mode_selected(PreviewPanel.Mode.PUPPET)
	_state.select(state)
	_on_state_selected(state)
	preview.paused = false


func _sync() -> void:
	if preview == null or _mode == null:
		return
	var playground: bool = preview.mode == PreviewPanel.Mode.PLAYGROUND
	_mode.disabled = preview.edit_mode
	_state.disabled = playground or preview.edit_mode
	_speed.editable = not playground
	_face_left.disabled = playground
	_pause.text = "Play" if preview.paused else "Pause"
	_step.disabled = not preview.paused
	if preview.edit_mode:
		_hint.text = "Untick Edit to see the character move"
	elif playground:
		_hint.text = "Click the preview, then arrows to move, Shift to run, Space to jump"
	else:
		_hint.text = "Scroll to zoom, right-drag to pan"


func _on_edit_toggled(on: bool) -> void:
	preview.edit_mode = on
	_sync()
	edit_mode_changed.emit(on)


func _on_mode_selected(index: int) -> void:
	preview.mode = index as PreviewPanel.Mode
	_sync()


func _on_state_selected(index: int) -> void:
	preview.puppet.state = index as PuppetDriver.State


func _on_face_left_toggled(on: bool) -> void:
	preview.puppet.face_left = on


func _on_pause_pressed() -> void:
	preview.paused = not preview.paused
