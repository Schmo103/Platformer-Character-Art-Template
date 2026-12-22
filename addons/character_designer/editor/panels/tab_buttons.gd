@tool
extends HFlowContainer
## Buttons for the tabs of a TabContainer, on as many rows as they need. All of them stay in
## view, where a row of tabs would hide the ones that don't fit.

const BUTTON_WIDTH: float = 72.0

var _tabs: TabContainer


## Makes a button for each tab of [param tabs]: its title and its tooltip.
func set_tabs(tabs: TabContainer, titles: Dictionary[String, String]) -> void:
	_tabs = tabs
	_tabs.tabs_visible = false
	for title: String in titles:
		var button: Button = Button.new()
		button.text = title
		button.tooltip_text = titles[title]
		button.toggle_mode = true
		button.custom_minimum_size.x = BUTTON_WIDTH
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_open.bind(get_child_count()))
		add_child(button)
	_tabs.tab_changed.connect(_mark)
	_mark(_tabs.current_tab)


func _open(tab: int) -> void:
	_tabs.current_tab = tab
	_mark(tab)


func _mark(tab: int) -> void:
	for index: int in get_child_count():
		(get_child(index) as Button).set_pressed_no_signal(index == tab)
