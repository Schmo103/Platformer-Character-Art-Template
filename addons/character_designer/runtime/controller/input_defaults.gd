class_name InputDefaults
extends RefCounted
## Default keys and buttons for actions that a game has not put in its Input Map, so that the
## controls work out of the box. An action that is in the Input Map is left as it is.


## Adds [param action] with [param events] if the Input Map does not have it.
static func add(action: StringName, events: Array[InputEvent], deadzone: float = 0.2) -> void:
	if action.is_empty() or InputMap.has_action(action):
		return
	InputMap.add_action(action, deadzone)
	for event: InputEvent in events:
		InputMap.action_add_event(action, event)


## Returns the key at the place that [param code] has on a US keyboard.
static func key(code: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = code
	return event


static func mouse(button: MouseButton) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	return event


## Returns a button of a gamepad.
static func pad(button: JoyButton) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	return event


## Returns a stick or trigger of a gamepad, pushed toward [param direction].
static func stick(axis: JoyAxis, direction: float) -> InputEventJoypadMotion:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = direction
	return event
