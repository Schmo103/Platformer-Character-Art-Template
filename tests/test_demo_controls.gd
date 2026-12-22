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


## Moves the pointer to [param side] world pixels beside the character, and [param height]
## above its feet.
func _point(side: float, height: float = 90.0) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	var place: Vector2 = _player.global_position + Vector2(side, -height)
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


func _show(path: String) -> void:
	_character.definition = load(path)
	await wait_physics_frames(3)


func _turn_of(bone: StringName) -> float:
	return rad_to_deg(_character.get_bone(bone).global_rotation)


func test_head_and_torso_follow_the_pointer_a_little() -> void:
	_point(200.0, 170.0)
	await wait_physics_frames(60)
	var head: float = _turn_of(&"head")
	var torso: float = _turn_of(&"spine")
	_point(150.0, 500.0)
	await wait_physics_frames(60)
	assert_between(head - _turn_of(&"head"), 5.0, 20.0, "looks up")
	assert_between(torso - _turn_of(&"spine"), 1.0, 8.0, "torso helps")
	_point(150.0, -300.0)
	await wait_physics_frames(60)
	assert_between(_turn_of(&"head") - head, 6.0, 20.0, "looks down")


func test_attacks_go_toward_the_pointer() -> void:
	var tips: Array[float] = []
	for height: float in [400.0, 100.0, -150.0]:
		_point(150.0, height)
		_character.play_action_by_id(&"sword_thrust")
		var clip: ActionClip = _character.get_action()
		while _character.get_action_time() < clip.strike_to:
			await wait_physics_frames(1)
		tips.append(_character.get_bone(&"held_item").global_position.y - _player.position.y)
		await wait_physics_frames(60)
	assert_lt(tips[0], tips[1] - 8.0, "higher")
	assert_gt(tips[2], tips[1] + 5.0, "lower")


func test_shield_is_raised_toward_the_pointer() -> void:
	await _show("res://characters/oathkeeper.tres")
	_press_mouse(MOUSE_BUTTON_RIGHT, true)
	_point(150.0, 90.0)
	await wait_physics_frames(50)
	var level: float = _character.get_bone(&"shield").global_position.y
	_point(100.0, 400.0)
	await wait_physics_frames(50)
	assert_lt(_character.get_bone(&"shield").global_position.y, level - 8.0)


func test_shield_rushes_only_while_running_forward() -> void:
	await _show("res://characters/oathkeeper.tres")
	_point(300.0)
	_press_mouse(MOUSE_BUTTON_RIGHT, true)
	_press_key(KEY_D, true)
	await wait_physics_frames(10)
	var blows: Array[StringName] = []
	for click: int in 4:
		_player.position.x = 300.0
		_press_mouse(MOUSE_BUTTON_LEFT, true)
		_press_mouse(MOUSE_BUTTON_LEFT, false)
		await wait_physics_frames(30)
		blows.append(_playing())
	assert_has(blows, &"shield_bash")
	assert_does_not_have(blows, &"shield_rush")
	_player.position.x = 270.0
	_point(300.0)
	_press_key(KEY_SHIFT, true)
	await wait_physics_frames(25)
	assert_eq(_playing(), &"shield_guard", "Running alone does not rush.")
	_press_mouse(MOUSE_BUTTON_LEFT, true, 60.0)
	await wait_physics_frames(5)
	assert_eq(_playing(), &"shield_rush")


func test_wings_slow_the_fall_while_space_is_held() -> void:
	var speeds: Array[float] = []
	for path: String in [WANDERER, "res://characters/ash_drake.tres"]:
		await _show(path)
		_player.position = Vector2(450.0, 100.0)
		_player.velocity = Vector2.ZERO
		await wait_physics_frames(10)
		_press_key(KEY_SPACE, true)
		await wait_physics_frames(20)
		speeds.append(_player.velocity.y)
	assert_gt(speeds[0], 500.0, "no wings, no glide")
	assert_almost_eq(speeds[1], _player.movement.glide_fall_speed, 1.0)
	_press_key(KEY_SPACE, false)
	await wait_physics_frames(10)
	assert_gt(_player.velocity.y, 300.0, "falls again once let go")


func test_attacks_and_guards_go_straight_up_and_down() -> void:
	_player.set_physics_process(false)
	_character.auto_animate = false
	_character.aim = 1.0
	_character.motion.has_look_target = true
	for up: bool in [true, false]:
		var place: Vector2 = Vector2(0.0, -500.0 if up else 300.0)
		_character.motion.look_target = _character.global_position + place
		_character.stop_action()
		_float(40)
		_character.play_action_by_id(&"sword_thrust")
		var clip: ActionClip = _character.get_action()
		while _character.get_action_time() < clip.strike_to:
			_float(1)
		var line: PackedVector2Array = _character.get_striking_lines()[0]
		var way: Vector2 = line[0].direction_to(line[1])
		var aim: Vector2 = Vector2.UP if up else Vector2.DOWN
		assert_lt(absf(rad_to_deg(way.angle_to(aim))), 25.0, "hits along the aim, up: %s" % up)
		_float(60)


## Animates the character in the air for [param frames] frames.
func _float(frames: int) -> void:
	for frame: int in frames:
		_character.motion.set_state(Vector2.ZERO, false, Vector2.UP)
		_character.animate(1.0 / 60.0)
