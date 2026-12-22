extends GutTest
## Checks that panels do not make their lists anew for every small change of the character.

const PanelRefresh: GDScript = preload(
	"res://addons/character_designer/editor/panels/panel_refresh.gd"
)
const SCREEN: PackedScene = preload("res://addons/character_designer/editor/designer_screen.tscn")

var _count: int = 0


func before_each() -> void:
	_count = 0


func _count_up() -> void:
	_count += 1


func test_many_changes_update_a_panel_once() -> void:
	var panel: Control = add_child_autofree(Control.new())
	var refresh: PanelRefresh = PanelRefresh.new(panel, _count_up)
	for change: int in 100:
		refresh.queue()
	assert_eq(_count, 0, "It waits for the end of the frame.")
	await wait_process_frames(2)
	assert_eq(_count, 1)
	refresh.queue()
	await wait_process_frames(2)
	assert_eq(_count, 2, "A later change updates it again.")


func test_a_hidden_panel_updates_when_shown() -> void:
	var panel: Control = add_child_autofree(Control.new())
	var refresh: PanelRefresh = PanelRefresh.new(panel, _count_up)
	panel.hide()
	refresh.queue()
	await wait_process_frames(2)
	assert_eq(_count, 0)
	panel.show()
	await wait_process_frames(2)
	assert_eq(_count, 1)
	panel.hide()
	panel.show()
	await wait_process_frames(2)
	assert_eq(_count, 1, "Nothing changed since.")


func test_a_proportion_slider_leaves_the_style_list_alone() -> void:
	var screen: Control = SCREEN.instantiate()
	add_child_autofree(screen)
	await wait_process_frames(2)
	var build: VBoxContainer = screen.get_node("%BuildPanel")
	var style: VBoxContainer = screen.get_node("%StylePanel")
	(screen.get_node("%SideTabs") as TabContainer).current_tab = build.get_index()
	await wait_process_frames(2)
	var button: Node = style._list.get_child(0)
	(build._sliders.values()[0] as HSlider).value = 120.0
	await wait_process_frames(2)
	assert_same(style._list.get_child(0), button)
