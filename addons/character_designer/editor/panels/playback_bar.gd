@tool
extends "res://addons/character_designer/editor/panels/labeled_panel.gd"
## The bar under the preview that plays, stops and slows down whatever the character does.
## What it plays is picked in the Animations tab.

const PreviewPanel: GDScript = preload(
	"res://addons/character_designer/editor/preview/preview_panel.gd"
)

## The preview these controls drive.
var preview: SubViewportContainer
## The list the animations are picked in, a node with panels/animations_panel.gd.
var animations: VBoxContainer

## Goes on to a second line when there is little room.
var _row: HFlowContainer
var _play: Button
var _stop: Button
var _step: Button
var _repeat: CheckBox
var _play_all: Button
var _slow_motion: HSlider
var _face_left: CheckBox


func _init() -> void:
	super("Playback", true)
	_row = HFlowContainer.new()
	_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(_row)
	_play = add_button(
		_row, "Pause", "Play or pause the animation picked in Motion > Animations.", _toggle_play
	)
	_play.custom_minimum_size.x = 64.0
	_stop = add_button(_row, "Stop", "End the animation.", _stop_playing)
	_step = add_button(_row, "Step", "Go one frame further.", func() -> void: preview.step_frame())
	_play_all = add_button(
		_row,
		"Play all",
		"Show every animation that is on, one after the other.",
		func() -> void: animations.show_all()
	)
	_play_all.toggle_mode = true
	_repeat = _add_check("Repeat", "Start the animation over when it ends.")
	_repeat.button_pressed = true
	_repeat.toggled.connect(func(on: bool) -> void: animations.repeat = on)
	_face_left = _add_check("Face left", "Show the character walking the other way.")
	_face_left.toggled.connect(func(on: bool) -> void: preview.puppet.face_left = on)
	_add_slow_motion()


func _process(_delta: float) -> void:
	if preview != null and animations != null and is_visible_in_tree():
		_sync()


func _add_check(text: String, hint: String) -> CheckBox:
	var check: CheckBox = CheckBox.new()
	check.text = text
	check.tooltip_text = hint
	_row.add_child(check)
	return check


func _add_slow_motion() -> void:
	var label: Label = Label.new()
	label.text = "Slow motion"
	_row.add_child(label)
	_slow_motion = HSlider.new()
	_slow_motion.min_value = 0.1
	_slow_motion.max_value = 1.0
	_slow_motion.step = 0.05
	_slow_motion.value = 1.0
	_slow_motion.tooltip_text = "How fast time goes here. The game is not changed."
	_slow_motion.custom_minimum_size.x = 60.0
	_slow_motion.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slow_motion.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_row.add_child(_slow_motion)
	var percent: Label = Label.new()
	percent.text = "100%"
	percent.custom_minimum_size.x = 44.0
	_row.add_child(percent)
	_slow_motion.value_changed.connect(
		func(value: float) -> void:
			preview.playback_speed = value
			percent.text = "%d%%" % roundi(value * 100.0)
	)


## Whether something is moving that can be paused.
func _is_playing() -> bool:
	return not preview.edit_mode and not preview.paused and not animations.is_over()


func _toggle_play() -> void:
	if _is_playing():
		preview.paused = true
	elif preview.edit_mode or animations.is_over():
		preview.edit_mode = false
		preview.paused = false
		animations.play_selected()
	else:
		preview.paused = false


func _stop_playing() -> void:
	animations.stop()
	preview.paused = false


func _sync() -> void:
	var is_editing: bool = preview.edit_mode
	_play.text = "Pause" if _is_playing() else "Play"
	_stop.disabled = preview.get_clip() == null
	_step.disabled = is_editing or not preview.paused
	_play_all.set_pressed_no_signal(animations.is_showing_all())
	_face_left.disabled = is_editing or preview.mode == PreviewPanel.Mode.PLAYGROUND
