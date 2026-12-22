@tool
extends "res://addons/character_designer/editor/panels/labeled_panel.gd"
## The bar that changes what the preview shows, and nothing about the character.

## The preview these buttons change.
var preview: SubViewportContainer:
	set(value):
		preview = value
		preview.state_changed.connect(_sync)
		preview.tool_key_pressed.connect(_on_key_pressed)
		_sync()

var _part: BodyPart
var _zoom_to_part: Button
var _show_alone: Button
var _bones: CheckBox
var _keys: Dictionary[Key, Button] = {}


func _init() -> void:
	super("View", true)
	_keys[KEY_C] = add_button(
		content,
		"Whole character",
		"Show all of the character.",
		func() -> void: preview.frame(null),
		KEY_C
	)
	_zoom_to_part = add_button(
		content,
		"Zoom to part",
		"Fill the view with the selected part.",
		func() -> void: preview.frame(_part),
		KEY_F
	)
	_keys[KEY_F] = _zoom_to_part
	_show_alone = add_button(
		content,
		"Show alone",
		"Hide the other parts, to get at one that is behind them.",
		_toggle_alone,
		KEY_H
	)
	_show_alone.toggle_mode = true
	_keys[KEY_H] = _show_alone
	_bones = CheckBox.new()
	_bones.text = "Bones"
	_bones.tooltip_text = "Show the bones over the character while it moves."
	_bones.toggled.connect(func(on: bool) -> void: preview.show_bones = on)
	content.add_child(_bones)


## Zooms to [param part] from now on, or to nothing for null.
func set_part(part: BodyPart) -> void:
	_part = part
	_sync()


func _toggle_alone() -> void:
	preview.show_alone = not preview.show_alone
	if preview.show_alone and not preview.edit_mode:
		preview.edit_mode = true


func _on_key_pressed(key: Key) -> void:
	if _keys.has(key) and not _keys[key].disabled:
		_keys[key].pressed.emit()


func _sync() -> void:
	_zoom_to_part.disabled = _part == null
	_show_alone.disabled = _part == null and not preview.show_alone
	_show_alone.set_pressed_no_signal(preview.show_alone)
	_bones.set_pressed_no_signal(preview.show_bones)
	# Edit mode has its own handles on the bones.
	_bones.disabled = preview.edit_mode
