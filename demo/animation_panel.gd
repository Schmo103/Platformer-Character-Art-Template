class_name AnimationPanel
extends PanelContainer
## Lists every animation of the character on screen, by kind, and plays them.
##
## Click a button or press the button in its name. Animations that repeat, such as guards, go on
## until clicked again. Guarding, crouching and sliding last as long as their button is held.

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
## Actions of the Input Map (Project > Project Settings > Input Map), where the buttons are set.
const ATTACK: StringName = &"attack"
const HEAVY_ATTACK: StringName = &"heavy_attack"
const GUARD: StringName = &"guard"
const CROUCH: StringName = &"crouch"
const DASH: StringName = &"dash"
## Actions that play the same animation for every character, and the id of that animation.
const CLIPS: Dictionary[StringName, StringName] = {
	&"roll": &"roll",
	DASH: &"dash",
	CROUCH: &"crouch",
	&"kick": &"kick",
	&"throw": &"throw",
}
## Played by [constant CROUCH] while running.
const SLIDE_CLIP: StringName = &"slide"
## Played by [constant DASH] while walking backward.
const BACKSTEP_CLIP: StringName = &"backstep"
const MOUSE_NAMES: Dictionary[MouseButton, String] = {
	MOUSE_BUTTON_LEFT: "left click",
	MOUSE_BUTTON_RIGHT: "right click",
	MOUSE_BUTTON_MIDDLE: "middle click",
}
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
## The guard, crouch or slide being held, and the action that holds it.
var _held_clip: ActionClip
var _held_action: StringName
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


## Lists the animations of [param shown], which is now being played.
func show_character(shown: ProceduralCharacter2D) -> void:
	character = shown
	_buttons.clear()
	_show_queue.clear()
	_waiting = null
	_held_clip = null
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
	_follow_held_button()
	_waiting_time -= delta
	if _waiting_time <= 0.0:
		_waiting = null
	if _waiting != null and (character.can_act() or _is_clicked) and _has_footing(_waiting):
		_play(_waiting)
		_waiting = null
	_continue_show(delta)


func _unhandled_input(event: InputEvent) -> void:
	if character == null or event.is_echo():
		return
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and key.keycode == KEY_P:
		visible = not visible
		return
	for action: StringName in _all_actions():
		if event.is_action_pressed(action):
			_start(action, _clip_for_action(action))
			return


## Starts [param clip] for [param action], or remembers it until the character is free to.
func _start(action: StringName, clip: ActionClip) -> void:
	if clip == null:
		return
	_show_queue.clear()
	_waiting = clip
	_waiting_time = REMEMBER_TIME
	_is_clicked = false
	_held_clip = clip if action == GUARD or action == CROUCH else null
	_held_action = action


## Keeps a guard or crouch up for exactly as long as its button is held.
func _follow_held_button() -> void:
	if _held_clip == null:
		_hold_again()
		return
	var is_playing: bool = character.get_action() == _held_clip
	if not Input.is_action_pressed(_held_action):
		if _waiting == _held_clip:
			_waiting = null
		if is_playing:
			character.stop_action()
		_held_clip = null
	elif _waiting == _held_clip:
		_waiting_time = REMEMBER_TIME
	elif not is_playing:
		_held_clip = null
	elif _held_clip.id == SLIDE_CLIP and character.can_act():
		# The slide has run out, so stay down.
		_start(CROUCH, character.definition.find_action(CLIPS[CROUCH]))


## Goes back to guarding or crouching after something else, if the button is still held.
func _hold_again() -> void:
	if character.get_action() != null or _waiting != null:
		return
	if Input.is_action_pressed(GUARD):
		_start(GUARD, _clip_for_action(GUARD))
	elif Input.is_action_pressed(CROUCH):
		_start(CROUCH, character.definition.find_action(CLIPS[CROUCH]))


func _all_actions() -> Array[StringName]:
	var actions: Array[StringName] = [ATTACK, HEAVY_ATTACK, GUARD]
	actions.append_array(CLIPS.keys())
	return actions


func _clip_for_action(action: StringName) -> ActionClip:
	if action == CROUCH and _is_running():
		var slide: ActionClip = character.definition.find_action(SLIDE_CLIP)
		if slide != null:
			return slide
	if action == DASH and _is_backing_away():
		var backstep: ActionClip = character.definition.find_action(BACKSTEP_CLIP)
		if backstep != null:
			return backstep
	if CLIPS.has(action):
		return character.definition.find_action(CLIPS[action])
	var with_weapon: Array[ActionClip] = character.definition.get_weapon_actions()
	var with_shield: Array[ActionClip] = character.definition.get_shield_actions()
	if action == GUARD:
		return _guard_clip(with_shield + with_weapon)
	# From behind a raised shield, the shield is what hits.
	if Input.is_action_pressed(GUARD) and not with_shield.is_empty():
		return _attack_clip(action, _shield_attacks(with_shield))
	return _attack_clip(action, with_weapon)


## Returns the first defense among [param usable], or null.
func _guard_clip(usable: Array[ActionClip]) -> ActionClip:
	for clip: ActionClip in usable:
		if clip.kind == ActionClip.Kind.DEFENSE:
			return clip
	return null


## Returns what a raised shield can hit with now: the rush while running forward behind it, and
## otherwise the blows that stay in place.
func _shield_attacks(usable: Array[ActionClip]) -> Array[ActionClip]:
	var player: PlatformerController2D = _get_player()
	var is_running: bool = player != null and player.is_running_forward()
	var fitting: Array[ActionClip] = usable.filter(
		func(clip: ActionClip) -> bool:
			return clip.kind == ActionClip.Kind.ATTACK and clip.travels() == is_running
	)
	return fitting if not fitting.is_empty() else usable


## Returns the attack to play for [param action] among [param usable], or null.
func _attack_clip(action: StringName, usable: Array[ActionClip]) -> ActionClip:
	var attacks: Array[ActionClip] = usable.filter(
		func(clip: ActionClip) -> bool: return clip.kind == ActionClip.Kind.ATTACK
	)
	if attacks.is_empty():
		return null
	if action == HEAVY_ATTACK:
		return attacks[-1]
	# Pressing again during a blow goes on to the next one.
	if character.get_action() == null:
		_next_attack = 0
	_next_attack += 1
	return attacks[(_next_attack - 1) % attacks.size()]


func _is_running() -> bool:
	var player: PlatformerController2D = _get_player()
	return (
		player != null
		and not player.is_backing_away()
		and player.is_on_floor()
		and absf(player.velocity.x) > player.movement.walk_speed
	)


func _is_backing_away() -> bool:
	var player: PlatformerController2D = _get_player()
	return player != null and player.is_backing_away()


func _get_player() -> PlatformerController2D:
	return character.body as PlatformerController2D


func _click(clip: ActionClip) -> void:
	_show_queue.clear()
	if clip.loops and character.get_action() == clip:
		character.release_action()
	else:
		# Starts right away, or as soon as the character has landed.
		_waiting = clip
		_waiting_time = LANDING_WAIT
		_is_clicked = true


## Returns whether [param clip] can start here: slides, leaps and the like need a floor.
func _has_footing(clip: ActionClip) -> bool:
	var player: PlatformerController2D = _get_player()
	return player == null or player.can_start(clip)


func _play(clip: ActionClip) -> void:
	_shown_clip = null
	about_to_play.emit(clip)
	character.play_action(clip, _side_for(clip))


## Returns the side to play [param clip] toward: rolls, dashes and slides go where the player
## steers. The others, for which this is 0, go where the character faces.
func _side_for(clip: ActionClip) -> float:
	var player: PlatformerController2D = _get_player()
	if player == null or clip.kind != ActionClip.Kind.MOVEMENT or clip.id == BACKSTEP_CLIP:
		return 0.0
	return player.get_move_direction()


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
	_play(clip)
	_shown_clip = clip
	_show_wait = SHOW_LOOP_TIME


## Returns the button that plays [param clip], as set in the Input Map.
func _button_hint(clip: ActionClip) -> String:
	if clip.kind == ActionClip.Kind.DEFENSE:
		return "  (%s)" % _name_button(GUARD)
	if clip.id == SLIDE_CLIP:
		return "  (run + %s)" % _name_button(CROUCH)
	if clip.id == BACKSTEP_CLIP:
		return "  (backward + %s)" % _name_button(DASH)
	var action: Variant = CLIPS.find_key(clip.id)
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
