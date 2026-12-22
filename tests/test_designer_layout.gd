extends GutTest
## Checks that the Designer's tabs, mode buttons, keys and playback bar work together.

const SCREEN: PackedScene = preload("res://addons/character_designer/editor/designer_screen.tscn")
const PreviewPanel: GDScript = preload(
	"res://addons/character_designer/editor/preview/preview_panel.gd"
)
const PuppetDriver: GDScript = preload(
	"res://addons/character_designer/editor/preview/puppet_driver.gd"
)
const KNIGHT: String = "res://characters/grave_knight.tres"

var _definition: CharacterDefinition
var _screen: Control
var _preview: SubViewportContainer
var _tabs: TabContainer


func before_each() -> void:
	_definition = (load(KNIGHT) as CharacterDefinition).duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	_screen = SCREEN.instantiate()
	add_child_autofree(_screen)
	_screen.open_definition(_definition)
	_preview = _screen.get_node("%Preview")
	_tabs = _screen.get_node("%SideTabs")
	await wait_process_frames(2)


func _open(panel: String) -> void:
	var index: int = _screen.get_node(panel).get_index()
	(_screen.get_node("%TabButtons").get_child(index) as Button).pressed.emit()


func _some_shape() -> ShapePart:
	for part: BodyPart in _definition.parts:
		if part is ShapePart:
			return part
	return null


func test_tabs_bring_their_mode_and_tool() -> void:
	var tools: Dictionary[String, PreviewPanel.Tool] = {
		"%ShapePanel": PreviewPanel.Tool.SELECT,
		"%PaintPanel": PreviewPanel.Tool.PAINT,
		"%InkPanel": PreviewPanel.Tool.MARKS,
	}
	for panel: String in tools:
		_open("%MotionTabs")
		assert_false(_preview.edit_mode, "Motion shows the character moving")
		_open(panel)
		assert_eq(_tabs.get_current_tab_control(), _screen.get_node(panel))
		assert_true(_preview.edit_mode, panel)
		assert_eq(_preview.tool, tools[panel], panel)
	_open("%BuildPanel")
	assert_eq(_preview.tool, PreviewPanel.Tool.SELECT, "no brush is left on without its tab")


func test_tool_keys_open_the_tab_of_the_tool() -> void:
	_screen._on_part_clicked(_some_shape())
	_preview.tool_key_pressed.emit(KEY_E)
	assert_eq(_tabs.get_current_tab_control(), _screen.get_node("%PaintPanel"))
	assert_eq(_preview.tool, PreviewPanel.Tool.ERASE)
	_preview.tool_key_pressed.emit(KEY_X)
	assert_eq(_tabs.get_current_tab_control(), _screen.get_node("%ShapePanel"))
	assert_true(_preview.is_pen_held(), "ready to cut")
	_preview.tool_key_pressed.emit(KEY_G)
	assert_false(_preview.is_pen_held())
	assert_eq(_preview.tool, PreviewPanel.Tool.PUSH)


func test_drawing_a_part_on_the_selected_bone() -> void:
	var panel: VBoxContainer = _screen.get_node("%ShapePanel")
	var count: int = _definition.parts.size()
	_open("%ShapePanel")
	_preview.tool_key_pressed.emit(KEY_D)
	assert_false(_preview.is_pen_held(), "there is nothing to draw on yet")
	_screen._on_resource_selected(_definition.rig.find_bone(&"head"))
	_preview.tool_key_pressed.emit(KEY_D)
	assert_true(_preview.is_pen_held())
	panel.use_loop(PackedVector2Array([Vector2.ZERO, Vector2(9, 0), Vector2(0, 9)]), 0)
	assert_eq(_definition.parts.size(), count + 1)
	assert_eq(_definition.parts.back().bone_name, &"head")
	assert_false(_preview.is_pen_held())


func test_eraser_and_brush_keep_their_own_size() -> void:
	var panel: VBoxContainer = _screen.get_node("%PaintPanel")
	_open("%PaintPanel")
	panel._size.value = 10.0
	panel.choose_tool(PreviewPanel.Tool.ERASE)
	panel._size.value = 30.0
	assert_eq(_preview.get_brush().size, 30.0)
	panel.choose_tool(PreviewPanel.Tool.PAINT)
	assert_almost_eq(_preview.get_brush().size, 10.0, 0.05)


func test_playback_bar_plays_what_the_list_picked() -> void:
	var bar: PanelContainer = _screen.get_node("%PlaybackBar")
	var panel: VBoxContainer = _screen.get_node("%AnimationsPanel")
	_open("%MotionTabs")
	var clip: ActionClip = _definition.get_weapon_actions()[0]
	panel.show_clip(clip)
	bar._play.pressed.emit()
	assert_true(_preview.paused)
	bar._play.pressed.emit()
	assert_false(_preview.paused)
	assert_eq(_preview.get_clip(), clip)
	bar._stop.pressed.emit()
	assert_null(_preview.get_clip())
	bar._play.pressed.emit()
	assert_eq(_preview.get_clip(), clip, "plays it again")
	_preview.edit_mode = true
	bar._play.pressed.emit()
	assert_false(_preview.edit_mode)
	assert_eq(_preview.get_clip(), clip)


func test_walking_is_picked_in_the_list_and_stays_under_an_attack() -> void:
	var panel: VBoxContainer = _screen.get_node("%AnimationsPanel")
	_preview.mode = PreviewPanel.Mode.PLAYGROUND
	panel._tree.get_root().get_child(0).get_child(PuppetDriver.State.WALK).select(1)
	assert_eq(_preview.mode, PreviewPanel.Mode.PUPPET)
	assert_eq(_preview.puppet.state, PuppetDriver.State.WALK)
	assert_true(panel._pace_row.visible)
	panel.show_clip(_definition.get_weapon_actions()[0])
	assert_eq(_preview.puppet.state, PuppetDriver.State.WALK)
	assert_false(panel._basics.visible)
