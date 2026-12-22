class_name AnimationPanel
extends PanelContainer
## Lists every animation of the character on screen, by kind, and plays them.
##
## Click a button or press the button in its name. Animations that repeat, such as guards, go on
## until clicked again. The keys and mouse buttons are handled by [CombatControls].

const KIND_NAMES: Dictionary[ActionClip.Kind, String] = {
	ActionClip.Kind.ATTACK: "Attacks",
	ActionClip.Kind.DEFENSE: "Guard",
	ActionClip.Kind.MOVEMENT: "Movement",
	ActionClip.Kind.CLIMBING: "Climbing",
	ActionClip.Kind.REACTION: "Getting hit",
	ActionClip.Kind.EMOTE: "Gestures",
}
const MOUSE_NAMES: Dictionary[MouseButton, String] = {
	MOUSE_BUTTON_LEFT: "left click",
	MOUSE_BUTTON_RIGHT: "right click",
	MOUSE_BUTTON_MIDDLE: "middle click",
}
## How long a clicked animation waits for the character to land, in seconds.
const LANDING_WAIT: float = 3.0
## Pause between two animations of Play all, in seconds.
const SHOW_PAUSE: float = 0.45
## How long Play all keeps up a repeating animation, in seconds.
const SHOW_LOOP_TIME: float = 1.6

var character: ProceduralCharacter2D
var controls: CombatControls

var _list: VBoxContainer
var _buttons: Dictionary[ActionClip, Button] = {}
## Animations left to show, while Play all is on.
var _show_queue: Array[ActionClip] = []
var _show_wait: float = 0.0
## The animation Play all started last, or null if it was started by hand.
var _shown_clip: ActionClip


func _ready() -> void:
	custom_minimum_size = Vector2(212.0, 0.0)
	var column: VBoxContainer = VBoxContainer.new()
	add_child(column)
	var title: Label = Label.new()
	title.text = "Animations (P to hide)"
	column.add_child(title)
	column.add_child(_make_button("Play all", _show_all))
	column.add_child(_make_speed_row())
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)


## Lists the animations of [param shown], which [param played_by] plays.
func show_character(shown: ProceduralCharacter2D, played_by: CombatControls) -> void:
	character = shown
	controls = played_by
	if not controls.about_to_play.is_connected(_on_about_to_play):
		controls.about_to_play.connect(_on_about_to_play)
	_buttons.clear()
	_show_queue.clear()
	for child: Node in _list.get_children():
		child.queue_free()
	var weapon: WeaponStyle = character.definition.get_weapon_style()
	var known: Array[ActionClip] = character.definition.get_actions()
	for kind: ActionClip.Kind in KIND_NAMES:
		var clips: Array[ActionClip] = known.filter(
			func(clip: ActionClip) -> bool: return clip.kind == kind
		)
		if clips.is_empty():
			continue
		var heading: Label = Label.new()
		heading.text = KIND_NAMES[kind]
		if kind == ActionClip.Kind.ATTACK and weapon != null:
			heading.text = "%s: %s" % [KIND_NAMES[kind], weapon.display_name]
		heading.theme_type_variation = &"HeaderSmall"
		_list.add_child(heading)
		for clip: ActionClip in clips:
			var button: Button = _make_button(
				clip.display_name + _button_hint(clip), _click.bind(clip)
			)
			_buttons[clip] = button
			_list.add_child(button)


func _physics_process(delta: float) -> void:
	if character == null:
		return
	for clip: ActionClip in _buttons:
		var playing: bool = character.get_action() == clip
		_buttons[clip].modulate = Color(1.0, 0.82, 0.4) if playing else Color.WHITE
	_continue_show(delta)


func _unhandled_input(event: InputEvent) -> void:
	if character == null or event.is_echo():
		return
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and key.keycode == KEY_P:
		visible = not visible


func _click(clip: ActionClip) -> void:
	_show_queue.clear()
	_shown_clip = null
	if clip.loops and character.get_action() == clip:
		character.release_action()
	else:
		# Starts right away, or as soon as the character has landed.
		controls.play_when_possible(clip, LANDING_WAIT, true)


## Stops Play all when something else is started.
func _on_about_to_play(clip: ActionClip) -> void:
	if clip != _shown_clip:
		_show_queue.clear()
		_shown_clip = null


func _show_all() -> void:
	_show_queue.assign(_buttons.keys())
	_show_wait = 0.0


## Plays the animations one after the other, letting go of repeating ones after a while.
func _continue_show(delta: float) -> void:
	_show_wait -= delta
	if character.get_action() != null:
		if _show_wait <= 0.0 and _shown_clip != null and _shown_clip.loops:
			character.release_action()
		return
	if _show_queue.is_empty() or _show_wait > -SHOW_PAUSE:
		return
	if character.body != null and not character.body.is_on_floor():
		return
	var clip: ActionClip = _show_queue.pop_front()
	_shown_clip = clip
	controls.play(clip)
	_show_wait = SHOW_LOOP_TIME


## Returns the button that plays [param clip], as set in the Input Map.
func _button_hint(clip: ActionClip) -> String:
	if clip.kind == ActionClip.Kind.DEFENSE:
		return "  (%s)" % _name_button(controls.guard_action)
	if clip.id == CombatControls.SLIDE_CLIP:
		return "  (run + %s)" % _name_button(controls.crouch_action)
	if clip.id == CombatControls.BACKSTEP_CLIP:
		return "  (backward + %s)" % _name_button(controls.dash_action)
	if clip.id == CombatControls.CROUCH_CLIP:
		return "  (%s)" % _name_button(controls.crouch_action)
	if clip.id == CombatControls.DASH_CLIP:
		return "  (%s)" % _name_button(controls.dash_action)
	var action: Variant = controls.clip_actions.find_key(clip.id)
	return "  (%s)" % _name_button(action) if action != null else ""


## Returns the name of the first key or mouse button of [param action].
func _name_button(action: StringName) -> String:
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventMouseButton:
			var index: MouseButton = (event as InputEventMouseButton).button_index
			return MOUSE_NAMES.get(index, "mouse %d" % index)
		if event is InputEventKey:
			var key: InputEventKey = event as InputEventKey
			return OS.get_keycode_string(key.keycode if key.keycode else key.physical_keycode)
	return "not set"


func _make_button(text: String, pressed: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# Keeps the arrow keys and Space for the character.
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(pressed)
	return button


func _make_speed_row() -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	var label: Label = Label.new()
	label.text = "Speed"
	row.add_child(label)
	var slider: HSlider = HSlider.new()
	slider.min_value = 0.1
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = 1.0
	slider.focus_mode = Control.FOCUS_NONE
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(value: float) -> void: Engine.time_scale = value)
	row.add_child(slider)
	return row
