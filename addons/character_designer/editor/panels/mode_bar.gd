@tool
extends "res://addons/character_designer/editor/panels/labeled_panel.gd"
## The bar that says what the character in the preview does: hold still to be edited, show an
## animation, or run around a playground.

const PreviewPanel: GDScript = preload(
	"res://addons/character_designer/editor/preview/preview_panel.gd"
)

## The preview these buttons change.
var preview: SubViewportContainer:
	set(value):
		preview = value
		preview.state_changed.connect(_sync)
		_sync()

var _edit: Button
var _animate: Button
var _playground: Button


func _init() -> void:
	super("Mode", true)
	_edit = _add_mode("Edit", "The character holds still, to be changed by hand.", _start_editing)
	_animate = _add_mode(
		"Animate",
		"The character plays the animation picked in Motion > Animations.",
		_start.bind(PreviewPanel.Mode.PUPPET)
	)
	_playground = _add_mode(
		"Playground",
		"Move the character yourself with the arrow keys, Shift and Space.",
		_start.bind(PreviewPanel.Mode.PLAYGROUND)
	)


func _add_mode(text: String, hint: String, handler: Callable) -> Button:
	var button: Button = add_button(content, text, hint, handler)
	button.toggle_mode = true
	return button


func _start_editing() -> void:
	preview.edit_mode = true


func _start(mode: PreviewPanel.Mode) -> void:
	if preview.edit_mode:
		preview.edit_mode = false
	if preview.mode != mode:
		preview.mode = mode
	if mode == PreviewPanel.Mode.PLAYGROUND:
		preview.grab_focus()
	_sync()


func _sync() -> void:
	var is_playground: bool = preview.mode == PreviewPanel.Mode.PLAYGROUND
	_edit.set_pressed_no_signal(preview.edit_mode)
	_animate.set_pressed_no_signal(not preview.edit_mode and not is_playground)
	_playground.set_pressed_no_signal(not preview.edit_mode and is_playground)
