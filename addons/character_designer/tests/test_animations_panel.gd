extends GutTest
## Drives the Designer's Animations tab the way a user would, without the editor around it.

const SCREEN: PackedScene = preload("res://addons/character_designer/editor/designer_screen.tscn")
const KNIGHT: String = "res://characters/grave_knight.tres"

var _definition: CharacterDefinition
var _panel: VBoxContainer
var _preview: SubViewportContainer


func before_each() -> void:
	_definition = (load(KNIGHT) as CharacterDefinition).duplicate()
	_definition.disabled_actions = []
	_definition.own_actions = []
	var screen: Control = SCREEN.instantiate()
	add_child_autofree(screen)
	screen.open_definition(_definition)
	_panel = screen.get_node("%AnimationsPanel")
	_preview = screen.get_node("%Preview")
	# The character is built at the end of the frame.
	await wait_process_frames(2)


func _select(id: StringName) -> ActionClip:
	var clip: ActionClip = _definition.find_action(id)
	_panel.show_clip(clip)
	return clip


## Runs the preview until its clip is over, for [param seconds] at most.
func _run(seconds: float) -> void:
	for frame: int in int(seconds * 60.0):
		if _preview.get_clip() == null:
			return
		_preview.step_frame()


func test_a_clip_that_is_ticked_off_is_gone_from_the_game_but_not_the_list() -> void:
	var roll: ActionClip = _definition.find_action(&"roll")
	var only_roll: Array[ActionClip] = [roll]
	_panel.set_enabled(only_roll, false)
	assert_null(_definition.find_action(&"roll"))
	assert_true(_definition.get_actions(false).has(roll))
	_panel.set_enabled(only_roll, true)
	assert_eq(_definition.find_action(&"roll"), roll)


func test_turning_clips_off_does_not_rebuild_the_character() -> void:
	watch_signals(_definition)
	var only_first: Array[ActionClip] = [_definition.get_actions()[0]]
	_panel.set_enabled(only_first, false)
	assert_signal_not_emitted(_definition, "changed")
	assert_signal_emitted(_definition, "actions_changed")


func test_tuning_gives_the_character_its_own_version() -> void:
	var shared: ActionClip = _select(&"roll")
	var speed: float = shared.speed
	_panel.change_setting(&"speed", 2.0)
	_panel.change_setting(&"follow_through", 0.5)
	var own: ActionClip = _definition.find_action(&"roll")
	assert_ne(own, shared)
	assert_eq(own.speed, 2.0)
	assert_eq(own.follow_through, 0.5)
	assert_eq(shared.speed, speed, "other characters keep theirs")
	assert_eq(_definition.own_actions.size(), 1)
	_panel.reset_selected()
	assert_eq(_definition.find_action(&"roll"), shared)


func test_own_attacks_stay_attacks_of_the_weapon() -> void:
	var attack: ActionClip = _definition.weapon.actions[0]
	_select(attack.id)
	_panel.change_setting(&"speed", 0.5)
	assert_eq(_definition.get_weapon_actions()[0], _definition.find_own_action(attack.id))
	_definition.weapon = null
	assert_null(_definition.find_action(attack.id), "an own version goes with its weapon")


func test_saving_keeps_what_is_off_and_what_was_changed() -> void:
	_select(&"roll")
	_panel.change_setting(&"speed", 1.5)
	var only_kick: Array[ActionClip] = [_definition.find_action(&"kick")]
	_panel.set_enabled(only_kick, false)
	var path: String = "user://saved_character.tres"
	ResourceSaver.save(_definition, path)
	var loaded: CharacterDefinition = ResourceLoader.load(
		path, "", ResourceLoader.CACHE_MODE_IGNORE
	)
	DirAccess.remove_absolute(path)
	assert_eq(loaded.find_action(&"roll").speed, 1.5)
	assert_null(loaded.find_action(&"kick"))


func test_every_clip_plays_and_brings_the_character_home() -> void:
	watch_signals(_preview)
	var clips: Array[ActionClip] = _definition.get_actions()
	for clip: ActionClip in clips:
		_preview.play_clip(clip)
		_run(clip.length / clip.speed + 4.0)
		assert_null(_preview.get_clip(), "%s ends" % clip.id)
		assert_eq(_preview.get_character().position, Vector2.ZERO, clip.id)
	assert_signal_emit_count(_preview, "clip_finished", clips.size())


func test_any_moment_can_be_shown_forward_and_back() -> void:
	var roll: ActionClip = _definition.find_action(&"roll")
	for time: float in [0.5, 0.2, 0.6]:
		_preview.show_moment(roll, time)
		assert_true(_preview.paused)
		assert_almost_eq(_preview.get_character().get_action_time(), time, 0.02)


func test_tuning_a_paused_clip_stays_at_the_same_moment() -> void:
	var attack: ActionClip = _definition.weapon.actions[0]
	# Changes are shown only while the tab is open.
	_panel.get_parent().get_parent().current_tab = _panel.get_parent().get_index()
	_select(attack.id)
	_preview.show_moment(attack, 0.4)
	_panel.change_setting(&"follow_through", 0.3)
	await wait_seconds(0.6)
	assert_eq(_preview.get_clip(), _definition.find_own_action(attack.id))
	assert_almost_eq(_preview.get_character().get_action_time(), 0.4, 0.04)


func test_new_characters_share_animations_but_not_layers() -> void:
	var screen: Control = SCREEN.instantiate()
	add_child_autofree(screen)
	var made: CharacterDefinition = screen._definition
	var preset: CharacterDefinition = load(screen.STARTING_PRESET)
	assert_eq(made.motion_set.actions, preset.motion_set.actions)
	assert_ne(made.motion_set, preset.motion_set)
