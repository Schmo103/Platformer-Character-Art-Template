extends GutTest
## Clicks the ticks in the Designer's lists with a real mouse press. Changing a list in the
## middle of a click makes Godot report errors, which fail these tests.

const SCREEN: PackedScene = preload("res://addons/character_designer/editor/designer_screen.tscn")
const KNIGHT: String = "res://characters/grave_knight.tres"
## Where the box of a tick is, from the left end of its row, in lists without and with groups.
const TICK_X: float = 10.0
const TICK_X_IN_GROUP: float = 34.0
const TICK_X_OF_GROUP: float = 24.0

var _definition: CharacterDefinition
var _screen: Control
var _window: SubViewport


func before_each() -> void:
	_definition = (load(KNIGHT) as CharacterDefinition).duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	_window = SubViewport.new()
	_window.size = Vector2i(1600, 1000)
	add_child_autofree(_window)
	_screen = SCREEN.instantiate()
	_window.add_child(_screen)
	_screen.open_definition(_definition)


func _open_motion_tab(tab: int) -> void:
	var tabs: TabContainer = _screen.get_node("%MotionTabs")
	(_screen.get_node("%SideTabs") as TabContainer).current_tab = tabs.get_index()
	tabs.current_tab = tab
	await wait_process_frames(3)


func _click_tick(tree: Tree, row: TreeItem, tick_x: float) -> void:
	tree.scroll_to_item(row)
	await wait_process_frames(1)
	var cell: Rect2 = tree.get_item_area_rect(row, 0)
	var at: Vector2 = cell.position + Vector2(tick_x, cell.size.y * 0.5) - tree.get_scroll()
	for pressed: bool in [true, false]:
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = tree.global_position + at
		click.global_position = click.position
		_window.push_input(click, true)
	await wait_process_frames(2)


func test_ticking_a_motion_layer_twice() -> void:
	await _open_motion_tab(1)
	var tree: Tree = _screen.get_node("%MotionStackPanel")._tree
	var layer: MotionLayer = _definition.motion_set.layers[0]
	for expected: bool in [false, true]:
		await _click_tick(tree, tree.get_root().get_child(1), TICK_X)
		assert_eq(layer.enabled, expected)
		assert_eq(tree.get_root().get_child_count(), _definition.motion_set.layers.size() + 1)


func test_ticking_an_animation_and_its_group() -> void:
	await _open_motion_tab(0)
	var panel: VBoxContainer = _screen.get_node("%AnimationsPanel")
	var clip: ActionClip = _definition.get_weapon_actions()[0]
	await _click_tick(panel._tree, panel._rows[clip.id], TICK_X_IN_GROUP)
	assert_false(_definition.is_action_enabled(clip))
	await _click_tick(panel._tree, panel._group_rows[clip.kind], TICK_X_OF_GROUP)
	assert_true(_definition.is_action_enabled(clip))
