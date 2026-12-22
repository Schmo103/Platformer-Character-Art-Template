extends GutTest
## Presses the mouse and keys in the real test level and checks what the character does.

const DEMO: String = "res://demo/demo.tscn"
const WANDERER: String = "res://characters/wanderer.tres"

var _level: Node2D
var _player: PlatformerController2D
var _character: ProceduralCharacter2D


func before_each() -> void:
	_level = (load(DEMO) as PackedScene).instantiate()
	_level.set("start_character", load(WANDERER))
	add_child_autofree(_level)
	_player = _level.get_node("Player")
	_character = _level.get_node("Player/Character")
	await wait_physics_frames(2)
	_player.position = Vector2(450.0, 640.0)
	await wait_physics_frames(20)


func after_each() -> void:
	for key: Key in [KEY_A, KEY_D, KEY_SHIFT, KEY_CTRL, KEY_Q, KEY_E, KEY_SPACE]:
		_press_key(key, false)
	for button: MouseButton in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		_press_mouse(button, false)
	await wait_physics_frames(2)


func _press_key(key: Key, pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)


## Presses [param button] with the pointer [param side] world pixels beside the character.
func _press_mouse(button: MouseButton, pressed: bool, side: float = 100.0) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	var place: Vector2 = _player.global_position + Vector2(side, -90.0)
	# Events come in window pixels.
	event.position = get_viewport().get_screen_transform() * _player.get_canvas_transform() * place
	Input.parse_input_event(event)


## Moves the pointer to [param side] world pixels beside the character.
func _point(side: float) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	var place: Vector2 = _player.global_position + Vector2(side, -90.0)
	event.position = get_viewport().get_screen_transform() * _player.get_canvas_transform() * place
	Input.parse_input_event(event)


func _playing() -> StringName:
	var clip: ActionClip = _character.get_action()
	return clip.id if clip != null else &""


func test_left_click_attacks_toward_the_pointer() -> void:
	assert_eq(_character.get_facing(), 1)
	_press_mouse(MOUSE_BUTTON_LEFT, true, -200.0)
	await wait_physics_frames(3)
	assert_not_null(_character.get_action())
	assert_eq(_character.get_action().kind, ActionClip.Kind.ATTACK)
	await wait_physics_frames(20)
	assert_eq(_character.get_facing(), -1)


func test_guard_lasts_as_long_as_right_click() -> void:
	_press_mouse(MOUSE_BUTTON_RIGHT, true)
	await wait_physics_frames(90)
	assert_eq(_character.get_action().kind, ActionClip.Kind.DEFENSE)
	_press_mouse(MOUSE_BUTTON_RIGHT, false)
	await wait_physics_frames(14)
	assert_null(_character.get_action(), "The guard drops at once.")


func test_guard_held_during_an_attack_comes_up_after_it() -> void:
	_press_mouse(MOUSE_BUTTON_LEFT, true)
	await wait_physics_frames(3)
	_press_mouse(MOUSE_BUTTON_RIGHT, true)
	await wait_physics_frames(120)
	assert_eq(_character.get_action().kind, ActionClip.Kind.DEFENSE)


func test_guard_tapped_during_an_attack_does_not_stick() -> void:
	_press_mouse(MOUSE_BUTTON_LEFT, true)
	await wait_physics_frames(3)
	_press_mouse(MOUSE_BUTTON_RIGHT, true)
	await wait_physics_frames(3)
	_press_mouse(MOUSE_BUTTON_RIGHT, false)
	await wait_physics_frames(120)
	assert_null(_character.get_action())


func test_ctrl_crouches_standing_and_slides_running() -> void:
	_press_key(KEY_CTRL, true)
	await wait_physics_frames(5)
	assert_eq(_playing(), &"crouch")
	_press_key(KEY_CTRL, false)
	await wait_physics_frames(60)
	_press_key(KEY_SHIFT, true)
	_press_key(KEY_D, true)
	await wait_physics_frames(40)
	_press_key(KEY_CTRL, true)
	await wait_physics_frames(5)
	assert_eq(_playing(), &"slide")


func test_a_held_slide_ends_in_a_crouch() -> void:
	_press_key(KEY_SHIFT, true)
	_press_key(KEY_D, true)
	await wait_physics_frames(20)
	_press_key(KEY_CTRL, true)
	await wait_physics_frames(5)
	assert_eq(_playing(), &"slide")
	await wait_physics_frames(90)
	assert_eq(_playing(), &"crouch")


func test_q_rolls() -> void:
	_press_key(KEY_Q, true)
	await wait_physics_frames(5)
	assert_eq(_playing(), &"roll")


func test_clicking_the_panel_does_not_attack() -> void:
	var panel: Control = _level.get_node("Interface/AnimationPanel")
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	# On the title, where there is no button.
	event.position = (
		get_viewport().get_screen_transform() * (panel.global_position + Vector2(60, 12))
	)
	Input.parse_input_event(event)
	await wait_physics_frames(5)
	assert_null(_character.get_action())


func test_clicking_behind_a_shield_hits_with_it_and_guards_again() -> void:
	_character.definition = load("res://characters/oathkeeper.tres")
	_level.get_node("Interface/AnimationPanel").call("show_character", _character)
	await wait_physics_frames(3)
	_press_mouse(MOUSE_BUTTON_RIGHT, true)
	await wait_physics_frames(15)
	assert_eq(_playing(), &"shield_guard")
	_press_mouse(MOUSE_BUTTON_LEFT, true)
	await wait_physics_frames(3)
	assert_eq(_playing(), &"shield_bash")
	await wait_physics_frames(55)
	assert_eq(_playing(), &"shield_guard")


func test_faces_the_pointer_while_walking_away_from_it() -> void:
	_point(200.0)
	_press_key(KEY_A, true)
	await wait_physics_frames(30)
	assert_lt(_player.velocity.x, -100.0)
	assert_eq(_character.get_facing(), 1)
	_point(-200.0)
	await wait_physics_frames(20)
	assert_eq(_character.get_facing(), -1)


func test_e_dashes_forward_and_steps_back_going_backward() -> void:
	_point(200.0)
	_press_key(KEY_E, true)
	await wait_physics_frames(5)
	assert_eq(_playing(), &"dash")
	_press_key(KEY_E, false)
	await wait_physics_frames(60)
	_press_key(KEY_A, true)
	await wait_physics_frames(10)
	var start: float = _player.position.x
	_press_key(KEY_E, true)
	await wait_physics_frames(15)
	assert_eq(_playing(), &"backstep")
	assert_lt(_player.position.x, start)
	assert_eq(_character.get_facing(), 1)


func test_a_roll_goes_where_the_player_steers() -> void:
	_point(200.0)
	_press_key(KEY_A, true)
	await wait_physics_frames(10)
	_press_key(KEY_Q, true)
	await wait_physics_frames(20)
	assert_eq(_playing(), &"roll")
	assert_eq(_character.get_facing(), -1)
	assert_lt(_player.velocity.x, 0.0)


func test_attacks_and_rolls_work_in_the_air() -> void:
	for id: StringName in [&"attack", &"roll"]:
		_press_key(KEY_SPACE, true)
		await wait_physics_frames(10)
		if id == &"roll":
			_press_key(KEY_Q, true)
		else:
			_press_mouse(MOUSE_BUTTON_LEFT, true)
		await wait_physics_frames(4)
		assert_false(_player.is_on_floor())
		assert_not_null(_character.get_action(), "%s starts in the air" % id)
		_press_key(KEY_SPACE, false)
		await wait_physics_frames(90)


func test_one_dash_in_the_air_holds_the_height() -> void:
	_point(200.0)
	_press_key(KEY_SPACE, true)
	await wait_physics_frames(15)
	_press_key(KEY_E, true)
	await wait_physics_frames(4)
	assert_eq(_playing(), &"dash")
	var height: float = _player.position.y
	await wait_physics_frames(15)
	assert_almost_eq(_player.position.y, height, 0.5)
	_press_key(KEY_E, false)
	while _playing() == &"dash":
		await wait_physics_frames(1)
	assert_false(_player.is_on_floor())
	_press_key(KEY_E, true)
	await wait_physics_frames(3)
	assert_eq(_playing(), &"", "The second dash has to wait for the ground.")


func test_crouch_lasts_exactly_as_long_as_ctrl() -> void:
	_press_key(KEY_CTRL, true)
	await wait_physics_frames(200)
	assert_eq(_playing(), &"crouch")
	_press_key(KEY_CTRL, false)
	await wait_physics_frames(3)
	assert_false(_character.is_action_using_legs(), "Free to walk at once.")
	await wait_physics_frames(11)
	assert_eq(_playing(), &"")


func test_feet_stay_under_a_guard_that_walked() -> void:
	_press_mouse(MOUSE_BUTTON_RIGHT, true)
	_press_key(KEY_D, true)
	await wait_physics_frames(50)
	_press_key(KEY_D, false)
	await wait_physics_frames(40)
	for foot: StringName in [&"foot_front", &"foot_back"]:
		var spot: Vector2 = _character.get_bone(foot).global_position - _player.global_position
		assert_lt(absf(spot.x), 60.0, "%s is under the body" % foot)
		assert_gt(spot.y, -30.0, "%s is on the ground" % foot)
