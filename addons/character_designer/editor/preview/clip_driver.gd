@tool
extends RefCounted
## Plays one [ActionClip] on the preview character: goes where the clip takes it, puts up the
## ladder or ledge it needs, and starts over or ends after a short rest.

## Emitted when a clip that does not repeat is over, after the rest.
signal finished(clip: ActionClip)

## Pause after a clip, in seconds.
const REST_TIME: float = 0.45
## How long a looping clip is kept up when it is played once, in seconds.
const HOLD_TIME: float = 1.6
const GRAVITY: float = 1000.0

var character: ProceduralCharacter2D
## The clip being shown, also while resting after it, or null.
var clip: ActionClip
## Where the clip has taken the character, from where it stood.
var offset: Vector2 = Vector2.ZERO

var _repeat: bool = false
var _played: float = 0.0
var _rested: float = 0.0
var _fall_speed: float = 0.0
var _prop: StageProp
## Whether the character was put back to where it stood since [method take_put_back].
var _was_put_back: bool = false


## Starts [param new_clip]. Its ladder or ledge is put up at [param place].
func start(new_clip: ActionClip, repeat: bool, place: Vector2 = Vector2.ZERO) -> void:
	_clear()
	clip = new_clip
	_repeat = repeat
	var unit: float = character.get_leg_length() / 100.0
	offset.y = -StageProp.START_HEIGHTS.get(clip.id, 0.0) * unit
	_prop = StageProp.create_for(clip)
	if _prop != null:
		_prop.position = place
		_prop.scale = Vector2(unit * character.get_facing(), unit)
		character.get_parent().add_child(_prop)
	character.play_action(clip)


## Leaves the clip and puts the character back where it stood.
func stop() -> void:
	if clip != null:
		_clear()
		character.stop_action()


## Returns whether the clip moves the legs even while walking, so that the character should
## not walk by itself.
func needs_whole_body() -> bool:
	return clip != null and clip.legs == ActionClip.Legs.ALWAYS


## Returns true once after the character was put back to where it stood.
func take_put_back() -> bool:
	var was_put_back: bool = _was_put_back
	_was_put_back = false
	return was_put_back


## Advances by [param delta] seconds, moving the [member offset] as the clip wants.
func update(delta: float) -> void:
	update_time(delta)
	if clip == null:
		return
	if character.is_action_moving_body():
		var velocity: Vector2 = character.plan_action_velocity(delta)
		offset += velocity * delta
		_fall_speed = 0.0
		character.motion.set_state(velocity, not character.is_action_airborne(), Vector2.UP)
	elif character.get_action() == null:
		_fall(delta)


## Advances only the time: lets go of loops, rests, and starts over or ends.
func update_time(delta: float) -> void:
	if clip == null:
		return
	if character.get_action() == clip:
		_played += delta
		if clip.loops and not _repeat and _played >= HOLD_TIME:
			character.release_action()
		return
	_rested += delta
	if _rested < REST_TIME:
		return
	if _repeat:
		start(clip, true, _prop.position if _prop != null else Vector2.ZERO)
		return
	var ended: ActionClip = clip
	_clear()
	finished.emit(ended)


## Drops the character to the ground, or to the top of the ledge it climbed.
func _fall(delta: float) -> void:
	var ground: float = 0.0
	if _prop != null:
		ground = _prop.get_end_height() * character.get_leg_length() / 100.0
	if offset.y >= ground - 1.0:
		return
	_fall_speed += GRAVITY * delta
	offset.y = minf(offset.y + _fall_speed * delta, ground)
	character.motion.set_state(Vector2(0.0, _fall_speed), false, Vector2.UP)


func _clear() -> void:
	if offset != Vector2.ZERO:
		character.settle_chains()
	if is_instance_valid(_prop):
		_prop.queue_free()
	_prop = null
	clip = null
	offset = Vector2.ZERO
	_played = 0.0
	_rested = 0.0
	_fall_speed = 0.0
	_was_put_back = true
