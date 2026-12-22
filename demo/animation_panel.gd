class_name AnimationPanel
extends PanelContainer
## Lists every animation of the character on screen, by kind, and plays them.
##
## Click a button or press the key in its name. Animations that repeat, such as guards, go on
## until clicked again, or until the key is let go.

## Emitted just before an animation is started from here.
signal about_to_play(clip: ActionClip)

const KIND_NAMES: Dictionary[ActionClip.Kind, String] = {
	ActionClip.Kind.ATTACK: "Attacks",
	ActionClip.Kind.DEFENSE: "Guard",
	ActionClip.Kind.MOVEMENT: "Movement",
	ActionClip.Kind.CLIMBING: "Climbing",
	ActionClip.Kind.REACTION: "Getting hit",
	ActionClip.Kind.EMOTE: "Gestures",
}
## Keys for the animations every character has.
const KEYS: Dictionary[StringName, Key] = {
	&"roll": KEY_R,
	&"backstep": KEY_B,
	&"dash": KEY_E,
	&"slide": KEY_X,
	&"leap": KEY_G,
	&"front_flip": KEY_H,
	&"crouch": KEY_C,
	&"vault": KEY_V,
	&"kick": KEY_I,
	&"throw": KEY_T,
}
const ATTACK_KEY: Key = KEY_J
const HEAVY_KEY: Key = KEY_K
const GUARD_KEY: Key = KEY_L
## How long a pressed attack is remembered while another one is still going, in seconds.
const REMEMBER_TIME: float = 0.35
## How long a clicked animation waits for the character to land, in seconds.
const LANDING_WAIT: float = 3.0
## Pause between two animations of Play all, in seconds.
const SHOW_PAUSE: float = 0.45
## How long Play all keeps up a repeating animation, in seconds.
const SHOW_LOOP_TIME: float = 1.6

var character: ProceduralCharacter2D

var _list: VBoxContainer
var _buttons: Dictionary[ActionClip, Button] = {}
var _next_attack: int = 0
var _waiting: ActionClip
var _waiting_time: float = 0.0
## True if the waiting animation was clicked, which breaks off the one that is playing.
var _is_clicked: bool = false
## Animations left to show, while Play all is on.
var _show_queue: Array[ActionClip] = []
var _show_wait: float = 0.0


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


## Lists the animations of [param shown], which is now being played.
func show_character(shown: ProceduralCharacter2D) -> void:
	character = shown
	_buttons.clear()
	_show_queue.clear()
	_waiting = null
	_next_attack = 0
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
				clip.display_name + _key_hint(clip), _click.bind(clip)
			)
			_buttons[clip] = button
			_list.add_child(button)


func _physics_process(delta: float) -> void:
	if character == null:
		return
	for clip: ActionClip in _buttons:
		var playing: bool = character.get_action() == clip
		_buttons[clip].modulate = Color(1.0, 0.82, 0.4) if playing else Color.WHITE
	_waiting_time -= delta
	if _waiting_time <= 0.0:
		_waiting = null
	if _waiting != null and (character.can_act() or _is_clicked) and _has_footing(_waiting):
		_play(_waiting)
		_waiting = null
	_continue_show(delta)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or key.echo or character == null:
		return
	if key.keycode == KEY_P and key.pressed:
		visible = not visible
		return
	var clip: ActionClip = _clip_for_key(key.keycode, key.pressed)
	if clip == null:
		return
	if key.pressed:
		_show_queue.clear()
		_waiting = clip
		_waiting_time = REMEMBER_TIME
		_is_clicked = false
	elif clip.loops and character.get_action() == clip:
		character.release_action()


func _clip_for_key(keycode: Key, pressed: bool) -> ActionClip:
	if keycode in [ATTACK_KEY, HEAVY_KEY, GUARD_KEY]:
		var usable: Array[ActionClip] = character.definition.get_weapon_actions()
		var attacks: Array[ActionClip] = usable.filter(
			func(clip: ActionClip) -> bool: return clip.kind == ActionClip.Kind.ATTACK
		)
		if keycode == GUARD_KEY:
			for clip: ActionClip in usable:
				if clip.kind == ActionClip.Kind.DEFENSE:
					return clip
		elif attacks.is_empty() or not pressed:
			return null
		elif keycode == HEAVY_KEY:
			return attacks[-1]
		else:
			# Pressing again during a blow goes on to the next one.
			if character.get_action() == null:
				_next_attack = 0
			_next_attack += 1
			return attacks[(_next_attack - 1) % attacks.size()]
	for id: StringName in KEYS:
		if KEYS[id] == keycode:
			return character.definition.find_action(id)
	return null


func _click(clip: ActionClip) -> void:
	_show_queue.clear()
	if clip.loops and character.get_action() == clip:
		character.release_action()
	else:
		# Starts right away, or as soon as the character has landed.
		_waiting = clip
		_waiting_time = LANDING_WAIT
		_is_clicked = true


## Returns whether [param clip] can start here: rolls, jumps and the like need a floor.
func _has_footing(clip: ActionClip) -> bool:
	return not clip.needs_ground() or character.body == null or character.body.is_on_floor()


func _play(clip: ActionClip) -> void:
	about_to_play.emit(clip)
	character.play_action(clip)


func _show_all() -> void:
	_show_queue.assign(_buttons.keys())
	_show_wait = 0.0


## Plays the animations one after the other, letting go of repeating ones after a while.
func _continue_show(delta: float) -> void:
	_show_wait -= delta
	if character.get_action() != null:
		if _show_wait <= 0.0 and character.get_action().loops:
			character.release_action()
		return
	if _show_queue.is_empty() or _show_wait > -SHOW_PAUSE:
		return
	if character.body != null and not character.body.is_on_floor():
		return
	var clip: ActionClip = _show_queue.pop_front()
	_play(clip)
	_show_wait = SHOW_LOOP_TIME


func _key_hint(clip: ActionClip) -> String:
	if KEYS.has(clip.id):
		return "  (%s)" % OS.get_keycode_string(KEYS[clip.id])
	if clip.kind == ActionClip.Kind.DEFENSE:
		return "  (%s)" % OS.get_keycode_string(GUARD_KEY)
	return ""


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
