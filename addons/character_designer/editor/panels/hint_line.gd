@tool
extends Label
## The line under the preview that says how to use the mouse and keys right now.

const PreviewPanel: GDScript = preload(
	"res://addons/character_designer/editor/preview/preview_panel.gd"
)
const TOOL_HINTS: Dictionary[PreviewPanel.Tool, String] = {
	PreviewPanel.Tool.SELECT:
	(
		"Click a part to select it, then drag its blue points. Ctrl+click adds a point,"
		+ " Shift+click removes one. Circles and squares are bones"
	),
	PreviewPanel.Tool.MARKS:
	"Drag a mark or its points. Ctrl+click adds one, Shift+click removes one",
	PreviewPanel.Tool.PUSH:
	(
		"Drag the edge of a part to push it around like clay. Works on cloth too."
		+ " Shift+scroll changes the size"
	),
	PreviewPanel.Tool.PAINT:
	(
		"Paint on any part. Shift+scroll changes the brush size, scroll zooms, right-drag"
		+ " moves the view"
	),
	PreviewPanel.Tool.ERASE:
	"Rubs out paint, patterns and ink on the selected part. Shift+scroll changes the size",
}
const ANIMATE_HINT: String = "Pick what to play in the Motion tab. Scroll zooms, right-drag pans"
const PLAYGROUND_HINT: String = "Click the preview. Arrows move, Shift runs, Space jumps"

## The preview to describe.
var preview: SubViewportContainer:
	set(value):
		preview = value
		preview.state_changed.connect(_refresh)
		_refresh()


func _ready() -> void:
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	modulate.a = 0.75
	# Always room for two lines, so that the preview doesn't jump when the hint changes.
	custom_minimum_size.y = get_line_height() * 2.0


## Shows [param message] until the next change of tool or mode.
func show_message(message: String) -> void:
	text = message


func _refresh() -> void:
	if preview.is_pen_held():
		text = preview.get_pen_hint()
	elif preview.edit_mode:
		text = TOOL_HINTS[preview.tool]
	elif preview.mode == PreviewPanel.Mode.PLAYGROUND:
		text = PLAYGROUND_HINT
	else:
		text = ANIMATE_HINT
