class_name PlatformerController2D
extends CharacterBody2D
## A ready-made platformer controller tuned to feel responsive: quick acceleration,
## a jump set by height and time, variable jump height, a hang at the top of the jump,
## heavier falls, coyote time, jump buffering and ceiling corner correction.
##
## All the tuning lives in a [PlatformerMovement] resource. Put a [ProceduralCharacter2D]
## under it and the character animates from this body automatically.
##
## Inputs are read from the Input Map actions named below. If an action is missing,
## default keys and gamepad buttons are added for it when the game starts, so it works
## out of the box. Add the actions in Project Settings to choose your own bindings.

## Emitted when a jump starts.
signal jumped
## Emitted on the frame the body touches the floor. [param impact_speed] is the downward
## speed just before landing.
signal landed(impact_speed: float)

## How this body moves.
@export var movement: PlatformerMovement = PlatformerMovement.new()

## When false, input is ignored, as if no buttons were pressed. Gravity still applies.
@export var input_enabled: bool = true

## The character that shows this body. Clips such as rolls move the body through it. Left
## empty, a child is used.
@export var character: ProceduralCharacter2D

@export_group("Input actions")
@export var move_left_action: StringName = &"move_left"
@export var move_right_action: StringName = &"move_right"
@export var move_down_action: StringName = &"move_down"
@export var jump_action: StringName = &"jump"
@export var run_action: StringName = &"run"

var _coyote_left: float = 0.0
var _buffer_left: float = 0.0
## True from a jump until the jump button is let go or the jump ends.
var _jump_held: bool = false
var _was_on_floor: bool = true


func _ready() -> void:
	_add_default_bindings()
	_was_on_floor = is_on_floor()
	if character == null:
		for child: Node in get_children():
			if child is ProceduralCharacter2D:
				character = child as ProceduralCharacter2D


func _physics_process(delta: float) -> void:
	if movement == null:
		return
	var direction: float = _axis()
	var down_held: bool = _pressed(move_down_action)
	var jump_down: bool = _pressed(jump_action)
	var on_floor: bool = is_on_floor()

	_update_timers(delta, on_floor)
	_jump_held = _jump_held and jump_down
	var at_apex: bool = _jump_held and absf(velocity.y) < movement.apex_speed

	velocity.x = movement.next_speed(
		velocity.x, direction, _pressed(run_action), on_floor, at_apex, delta
	)
	if character != null and character.is_action_moving_body():
		var led: Vector2 = character.plan_action_velocity(delta)
		velocity.x = led.x
		if character.get_action().flies:
			velocity.y = led.y
			move_and_slide()
			_was_on_floor = is_on_floor()
			return
	# Gravity is applied in two halves around the move so the arc is exact at any frame
	# rate and a full jump reaches exactly the jump height.
	if not on_floor:
		_fall(delta * 0.5, down_held)
	if _buffer_left > 0.0 and _coyote_left > 0.0:
		jump()
	if velocity.y < 0.0:
		_correct_ceiling_corner(delta)

	var falling_speed: float = maxf(velocity.y, 0.0)
	move_and_slide()
	if not is_on_floor():
		_fall(delta * 0.5, down_held)
	if is_on_ceiling() and velocity.y < 0.0:
		velocity.y = 0.0
	var now_on_floor: bool = is_on_floor()
	if now_on_floor and not _was_on_floor:
		_jump_held = false
		landed.emit(falling_speed)
	_was_on_floor = now_on_floor


func _fall(time: float, down_held: bool) -> void:
	velocity.y += movement.gravity_for(velocity.y, _jump_held, down_held) * time
	velocity.y = minf(velocity.y, movement.fall_speed_limit(down_held))


## Starts a jump right now, whether or not the body is on the floor.
func jump() -> void:
	velocity.y = -movement.jump_speed()
	_buffer_left = 0.0
	_coyote_left = 0.0
	_jump_held = true
	jumped.emit()


func _update_timers(delta: float, on_floor: bool) -> void:
	if on_floor:
		_coyote_left = movement.coyote_time
	else:
		_coyote_left -= delta
	if _just_pressed(jump_action):
		_buffer_left = movement.jump_buffer_time
	else:
		_buffer_left -= delta


## When the head is about to clip a ceiling corner, slides the body sideways around it
## instead of stopping the jump dead.
func _correct_ceiling_corner(delta: float) -> void:
	var motion: Vector2 = Vector2(0.0, velocity.y * delta)
	if not test_move(global_transform, motion):
		return
	for step: int in range(1, int(movement.corner_correction) + 1):
		for side: float in [-1.0, 1.0]:
			var shifted: Transform2D = global_transform.translated(Vector2(side * step, 0.0))
			if (
				not test_move(global_transform, Vector2(side * step, 0.0))
				and not test_move(shifted, motion)
			):
				global_position.x += side * step
				return


func _axis() -> float:
	if not input_enabled:
		return 0.0
	return clampf(_strength(move_right_action) - _strength(move_left_action), -1.0, 1.0)


func _strength(action: StringName) -> float:
	return Input.get_action_strength(action) if _has(action) else 0.0


func _pressed(action: StringName) -> bool:
	return input_enabled and _has(action) and Input.is_action_pressed(action)


func _just_pressed(action: StringName) -> bool:
	return input_enabled and _has(action) and Input.is_action_just_pressed(action)


func _has(action: StringName) -> bool:
	return not action.is_empty() and InputMap.has_action(action)


func _add_default_bindings() -> void:
	_bind(move_left_action, [KEY_A, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT], -1.0)
	_bind(move_right_action, [KEY_D, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT], 1.0)
	_bind(move_down_action, [KEY_S, KEY_DOWN], [JOY_BUTTON_DPAD_DOWN], 0.0)
	_bind(jump_action, [KEY_SPACE, KEY_W, KEY_UP], [JOY_BUTTON_A], 0.0)
	_bind(run_action, [KEY_SHIFT], [JOY_BUTTON_X], 0.0)


## Adds [param action] with the given keys and buttons if the Input Map does not have it.
## A non-zero [param stick_direction] also binds the left stick's horizontal axis.
func _bind(
	action: StringName, keys: Array[Key], buttons: Array[JoyButton], stick_direction: float
) -> void:
	if action.is_empty() or InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.2)
	for key: Key in keys:
		var key_event: InputEventKey = InputEventKey.new()
		key_event.physical_keycode = key
		InputMap.action_add_event(action, key_event)
	for button: JoyButton in buttons:
		var button_event: InputEventJoypadButton = InputEventJoypadButton.new()
		button_event.button_index = button
		InputMap.action_add_event(action, button_event)
	if stick_direction != 0.0:
		var stick_event: InputEventJoypadMotion = InputEventJoypadMotion.new()
		stick_event.axis = JOY_AXIS_LEFT_X
		stick_event.axis_value = stick_direction
		InputMap.action_add_event(action, stick_event)
