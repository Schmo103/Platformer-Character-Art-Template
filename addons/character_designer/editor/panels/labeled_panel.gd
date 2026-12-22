@tool
extends PanelContainer
## A box with a title around controls that belong together. Every group of controls in the
## designer is one of these: tall ones with the title on top, and bars with it in front.

const FILL: Color = Color(1.0, 1.0, 1.0, 0.045)
const TITLE_COLOR: Color = Color(1.0, 1.0, 1.0, 0.6)
const CORNER: int = 4
const MARGIN: float = 6.0

## Where the controls go.
var content: BoxContainer


func _init(title: String = "", is_bar: bool = false) -> void:
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = FILL
	fill.set_corner_radius_all(CORNER)
	fill.set_content_margin_all(MARGIN)
	add_theme_stylebox_override(&"panel", fill)
	var label: Label = Label.new()
	label.text = title
	label.modulate = TITLE_COLOR
	if is_bar:
		content = HBoxContainer.new()
		content.add_child(label)
		add_child(content)
		return
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var column: VBoxContainer = VBoxContainer.new()
	add_child(column)
	column.add_child(label)
	content = VBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(content)


## Takes up the height that is left over, for lists that scroll.
func fill_height() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL


## Adds a button to [param parent], which calls [param handler] when pressed. With
## [param key] the tooltip names the key that does the same.
static func add_button(
	parent: Control, text: String, hint: String, handler: Callable, key: Key = KEY_NONE
) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.tooltip_text = hint
	if key != KEY_NONE:
		button.tooltip_text += "\nKey: %s" % OS.get_keycode_string(key)
	button.pressed.connect(handler)
	parent.add_child(button)
	return button
