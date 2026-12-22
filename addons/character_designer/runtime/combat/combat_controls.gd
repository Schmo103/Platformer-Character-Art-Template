class_name CombatControls
extends Node
## Plays attacks, guards, rolls and the like of a [ProceduralCharacter2D] when their buttons
## are pressed.
##
## Put it beside the character, under the [CharacterBody2D]. Pressing attack again goes on to
## the next blow, a press during a blow is remembered for a moment, and guards and crouches
## last as long as their button is held.
##
## It works best with a [PlatformerController2D]. Your own controller has to move the body
## itself during rolls and dashes, see [method ProceduralCharacter2D.is_action_moving_body].
##
## An action that is not in the Input Map gets default keys and gamepad buttons when the game
## starts. Add it in Project Settings to choose your own.

## Emitted just before a clip is started from here.
signal about_to_play(clip: ActionClip)

## Clips of the shared motion set that are chosen by what the character is doing.
const CROUCH_CLIP: StringName = &"crouch"
const SLIDE_CLIP: StringName = &"slide"
const DASH_CLIP: StringName = &"dash"
const BACKSTEP_CLIP: StringName = &"backstep"
## Slower than this, in pixels per second, a body counts as standing still.
const STANDING_SPEED: float = 10.0

## The character to play the clips on. Left empty, the parent or one of the nodes beside this
## one is used.
@export var character: ProceduralCharacter2D

## When false, buttons are ignored, as if none were pressed.
@export var input_enabled: bool = true

## How long a pressed button is remembered while another clip is still going.
@export_range(0.0, 2.0, 0.01, "suffix:s") var remember_time: float = 0.35

## Crouching slides when the body goes forward faster than this. With a
## [PlatformerController2D], it slides whenever it is faster than a walk.
@export_range(0.0, 2000.0, 1.0, "suffix:px/s") var slide_from_speed: float = 250.0

@export_group("Input actions")
@export var attack_action: StringName = &"attack"
@export var heavy_attack_action: StringName = &"heavy_attack"
@export var guard_action: StringName = &"guard"
## Crouches, or slides while running.
@export var crouch_action: StringName = &"crouch"
## Dashes, or steps back while walking backward.
@export var dash_action: StringName = &"dash"
## More actions, each with the id of the clip it plays. Add your own here.
@export var clip_actions: Dictionary[StringName, StringName] = {
	&"roll": &"roll",
	&"kick": &"kick",
	&"throw": &"throw",
}

var _next_attack: int = 0
var _waiting: ActionClip
var _waiting_time: float = 0.0
## True if the waiting clip breaks off the one that is playing.
var _waiting_breaks_off: bool = false
## The guard, crouch or slide being held, and the action that holds it.
var _held_clip: ActionClip
var _held_action: StringName


func _ready() -> void:
	_add_default_bindings()
	if character == null:
		character = ProceduralCharacter2D.find_near(self)
	if character == null:
		push_warning("%s: no ProceduralCharacter2D found. Set Character." % name)
		return
	character.rebuilt.connect(reset)


func _physics_process(delta: float) -> void:
	if character == null or character.definition == null:
		return
	_follow_held_button()
	_waiting_time -= delta
	if _waiting_time <= 0.0:
		_waiting = null
	if _waiting == null or not (character.can_act() or _waiting_breaks_off):
		return
	if _has_footing(_waiting):
		play(_waiting)


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or character == null or character.definition == null or event.is_echo():
		return
	for action: StringName in get_actions():
		if InputMap.has_action(action) and event.is_action_pressed(action):
			_press(action)
			return


## Returns the Input Map actions that this node listens to.
func get_actions() -> Array[StringName]:
	var actions: Array[StringName] = [
		attack_action, heavy_attack_action, guard_action, crouch_action, dash_action
	]
	actions.append_array(clip_actions.keys())
	return actions


## Plays [param clip] now, toward where the player steers if it is a roll, dash or slide.
func play(clip: ActionClip) -> void:
	_waiting = null
	about_to_play.emit(clip)
	character.play_action(clip, _side_for(clip))


## Plays [param clip] as soon as the character is free to, or gives up after
## [param patience] seconds. With [param breaks_off], it only waits for the ground, not for the
## clip that is playing.
func play_when_possible(clip: ActionClip, patience: float, breaks_off: bool = false) -> void:
	_held_clip = null
	_waiting = clip
	_waiting_time = patience
	_waiting_breaks_off = breaks_off


## Forgets every button that was pressed. Called when the character is rebuilt.
func reset() -> void:
	_waiting = null
	_held_clip = null
	_next_attack = 0


func _press(action: StringName) -> void:
	var clip: ActionClip = _clip_for(action)
	if clip == null:
		return
	play_when_possible(clip, remember_time)
	if action == guard_action or action == crouch_action:
		_held_clip = clip
		_held_action = action


## Keeps a guard or crouch up for exactly as long as its button is held.
func _follow_held_button() -> void:
	if _held_clip == null:
		_hold_again()
		return
	var is_playing: bool = character.get_action() == _held_clip
	if not _is_held(_held_action):
		if _waiting == _held_clip:
			_waiting = null
		if is_playing:
			character.stop_action()
		_held_clip = null
	elif _waiting == _held_clip:
		_waiting_time = remember_time
	elif not is_playing:
		_held_clip = null
	elif _held_clip.id == SLIDE_CLIP and character.can_act():
		# The slide has run out, so stay down.
		_press(crouch_action)


## Goes back to guarding or crouching after something else, if the button is still held.
func _hold_again() -> void:
	if character.get_action() != null or _waiting != null:
		return
	if _is_held(guard_action):
		_press(guard_action)
	elif _is_held(crouch_action):
		_press(crouch_action)


func _is_held(action: StringName) -> bool:
	return input_enabled and InputMap.has_action(action) and Input.is_action_pressed(action)


## Returns the clip that [param action] plays right now, or null.
func _clip_for(action: StringName) -> ActionClip:
	var definition: CharacterDefinition = character.definition
	if action == crouch_action:
		return _find_clip(SLIDE_CLIP if _can_slide() else CROUCH_CLIP, CROUCH_CLIP)
	if action == dash_action:
		return _find_clip(BACKSTEP_CLIP if _is_backing_away() else DASH_CLIP, DASH_CLIP)
	if clip_actions.has(action):
		return definition.find_action(clip_actions[action])
	var with_weapon: Array[ActionClip] = definition.get_weapon_actions()
	var with_shield: Array[ActionClip] = definition.get_shield_actions()
	if action == guard_action:
		return _guard_clip(with_shield + with_weapon)
	# From behind a raised shield, the shield is what hits.
	if _is_held(guard_action) and not with_shield.is_empty():
		return _attack_clip(action, _shield_attacks(with_shield))
	return _attack_clip(action, with_weapon)


## Returns the clip called [param id], or [param otherwise] if the character does not have it.
func _find_clip(id: StringName, otherwise: StringName) -> ActionClip:
	var clip: ActionClip = character.definition.find_action(id)
	return clip if clip != null else character.definition.find_action(otherwise)


## Returns the first defense among [param usable], or null.
func _guard_clip(usable: Array[ActionClip]) -> ActionClip:
	for clip: ActionClip in usable:
		if clip.kind == ActionClip.Kind.DEFENSE:
			return clip
	return null


## Returns what a raised shield can hit with now: the rush while running forward behind it, and
## otherwise the blows that stay in place.
func _shield_attacks(usable: Array[ActionClip]) -> Array[ActionClip]:
	var is_running: bool = _is_running_forward()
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
	if action == heavy_attack_action:
		return attacks[-1]
	# Pressing again during a blow goes on to the next one.
	if character.get_action() == null:
		_next_attack = 0
	_next_attack += 1
	return attacks[(_next_attack - 1) % attacks.size()]


## Returns the side to play [param clip] toward: rolls, dashes and slides go where the player
## steers. The others, for which this is 0, go where the character faces.
func _side_for(clip: ActionClip) -> float:
	if clip.kind != ActionClip.Kind.MOVEMENT or clip.id == BACKSTEP_CLIP:
		return 0.0
	var controller: PlatformerController2D = _get_controller()
	if controller != null:
		return controller.get_move_direction()
	var speed: float = _get_speed()
	return signf(speed) if absf(speed) > STANDING_SPEED else 0.0


## Returns whether [param clip] can start here: slides, leaps and the like need a floor.
func _has_footing(clip: ActionClip) -> bool:
	var controller: PlatformerController2D = _get_controller()
	if controller != null:
		return controller.can_start(clip)
	return _is_on_floor() or not clip.needs_ground()


func _can_slide() -> bool:
	var controller: PlatformerController2D = _get_controller()
	var fastest_walk: float = slide_from_speed
	if controller != null and controller.movement != null:
		fastest_walk = controller.movement.walk_speed
	return _is_on_floor() and not _is_backing_away() and absf(_get_speed()) > fastest_walk


func _is_running_forward() -> bool:
	var controller: PlatformerController2D = _get_controller()
	return controller.is_running_forward() if controller != null else _can_slide()


## Returns whether the body goes away from the side the character is made to face.
func _is_backing_away() -> bool:
	var controller: PlatformerController2D = _get_controller()
	if controller != null:
		return controller.is_backing_away()
	return _get_speed() * character.aim < 0.0


func _is_on_floor() -> bool:
	return character.body == null or character.body.is_on_floor()


func _get_speed() -> float:
	return character.body.velocity.x if character.body != null else 0.0


func _get_controller() -> PlatformerController2D:
	return character.body as PlatformerController2D


func _add_default_bindings() -> void:
	var defaults: Dictionary[StringName, Array] = {
		attack_action: [InputDefaults.mouse(MOUSE_BUTTON_LEFT), InputDefaults.pad(JOY_BUTTON_X)],
		heavy_attack_action:
		[
			InputDefaults.mouse(MOUSE_BUTTON_MIDDLE),
			InputDefaults.key(KEY_R),
			InputDefaults.pad(JOY_BUTTON_Y),
		],
		guard_action:
		[InputDefaults.mouse(MOUSE_BUTTON_RIGHT), InputDefaults.pad(JOY_BUTTON_LEFT_SHOULDER)],
		crouch_action:
		[
			InputDefaults.key(KEY_CTRL),
			InputDefaults.key(KEY_C),
			InputDefaults.pad(JOY_BUTTON_LEFT_STICK),
		],
		dash_action: [InputDefaults.key(KEY_E), InputDefaults.pad(JOY_BUTTON_RIGHT_SHOULDER)],
		&"roll": [InputDefaults.key(KEY_Q), InputDefaults.pad(JOY_BUTTON_B)],
		&"kick": [InputDefaults.key(KEY_F), InputDefaults.pad(JOY_BUTTON_RIGHT_STICK)],
		&"throw": [InputDefaults.key(KEY_G), InputDefaults.pad(JOY_BUTTON_DPAD_UP)],
	}
	for action: StringName in get_actions():
		if defaults.has(action):
			var events: Array[InputEvent] = []
			events.assign(defaults[action])
			InputDefaults.add(action, events)
