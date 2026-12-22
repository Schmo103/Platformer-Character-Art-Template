class_name ActionPlayer
extends RefCounted
## Plays the [ActionClip]s of one character and works out their pose for each frame.
## [ActionLayer] puts that pose on the body.

## Emitted when a clip starts.
signal started(clip: ActionClip)
## Emitted when the strike of a clip begins.
signal struck(clip: ActionClip)
## Emitted when a clip has ended, or another took over.
signal finished(clip: ActionClip)

## Shortest time to move into a clip.
const SHORTEST_BLEND: float = 0.05
## Time to leave a clip that is stopped halfway.
const STOP_TIME: float = 0.16

## The clip that is playing, or null.
var clip: ActionClip
## Seconds into the clip.
var time: float = 0.0
## How much of the body the clip has right now, from 0 to 1.
var weight: float = 0.0
## The pose of the clip. Only valid while [member clip] is set.
var frame: ActionFrame = ActionFrame.new()
## How far the character has really moved since the start of the clip, in hundredths of a
## leg length.
var moved: Vector2 = Vector2.ZERO
## Speed the clip wants to move the character at, in character pixels per second, facing right.
var velocity: Vector2 = Vector2.ZERO

var _curve: ActionCurve
var _released: bool = false
## Counts down while a stopped clip fades out. Negative when it is not stopping.
var _stopping: float = -1.0
var _weight_at_start: float = 0.0
## What is left of the difference to the previous clip's pose.
var _leftover: PackedFloat32Array = []
var _pause: float = 0.0


## Starts [param new_clip], from the pose of the clip that is playing if there is one.
func play(new_clip: ActionClip) -> void:
	if new_clip == null or new_clip.keys.is_empty():
		return
	var previous: ActionClip = clip
	var old_values: PackedFloat32Array = frame.values.duplicate()
	var old_moved: Vector2 = moved
	clip = new_clip
	_curve = ActionCurve.new(clip)
	time = 0.0
	moved = Vector2.ZERO
	_released = false
	_stopping = -1.0
	_pause = 0.0
	_weight_at_start = weight if previous != null else 0.0
	frame.values = _curve.sample(0.0)
	_leftover.clear()
	if previous != null:
		_leftover = _difference(old_values, frame.values, old_moved)
	if previous != null:
		finished.emit(previous)
	started.emit(clip)


## Lets a looping clip go on to its end.
func release() -> void:
	_released = true


## Leaves the clip right away, wherever it is.
func stop() -> void:
	if clip != null and _stopping < 0.0:
		_stopping = STOP_TIME


## Holds the clip still for [param seconds], for example when a blow lands.
func pause(seconds: float) -> void:
	_pause = maxf(_pause, seconds)


## Returns true from the moment another clip may follow.
func can_follow() -> bool:
	return clip == null or (clip.next_from > 0.0 and time >= clip.next_from)


## Returns true while the clip, and not gravity or the player, moves the character.
func is_moving_character() -> bool:
	return clip != null and _stopping < 0.0 and clip.travels() and time < clip.lead_out()


## Works out [member velocity] for the coming frame of [param delta] seconds.
## [param leg_length] is in character pixels.
func plan(delta: float, leg_length: float) -> void:
	velocity = Vector2.ZERO
	if not is_moving_character() or delta <= 0.0 or _pause > 0.0:
		return
	var next: float = time + delta * clip.speed
	var step: Vector2 = Vector2.ZERO
	if clip.loops and not _released and next > clip.loop_to:
		step = _travel_at(clip.loop_to) - _travel_at(time)
		step += _travel_at(next - clip.loop_to + clip.loop_from) - _travel_at(clip.loop_from)
	else:
		step = _travel_at(next) - _travel_at(time)
	velocity = step * leg_length / 100.0 / delta


## Moves on by [param delta] seconds. [param step] is how far the character really moved
## meanwhile, in character pixels, facing right.
func advance(delta: float, step: Vector2, leg_length: float) -> void:
	if clip == null:
		return
	if _pause > 0.0:
		_pause -= delta
		return
	moved += step * 100.0 / leg_length
	var before: float = time
	time += delta * clip.speed
	if clip.loops and not _released and time >= clip.loop_to and clip.loop_to > clip.loop_from:
		time -= clip.loop_to - clip.loop_from
		moved -= _travel_at(clip.loop_to) - _travel_at(clip.loop_from)
	if clip.strikes() and before < clip.strike_from and time >= clip.strike_from:
		struck.emit(clip)
	var stopping: bool = _stopping >= 0.0
	_stopping -= delta if stopping else 0.0
	if time >= clip.length or (stopping and _stopping < 0.0):
		_end()
		return
	_update_weight()
	frame.values = _curve.sample(time)
	_fade_leftover()


func _update_weight() -> void:
	var lead_in: float = maxf(clip.lead_in(), SHORTEST_BLEND)
	var entered: float = smoothstep(0.0, 1.0, time / lead_in)
	weight = lerpf(_weight_at_start, 1.0, entered)
	if clip.then == null:
		weight *= 1.0 - smoothstep(clip.lead_out(), clip.length, time)
	if _stopping >= 0.0:
		weight *= smoothstep(0.0, STOP_TIME, _stopping)


func _end() -> void:
	var ended: ActionClip = clip
	if ended.then != null and time >= ended.length:
		play(ended.then)
		return
	clip = null
	weight = 0.0
	velocity = Vector2.ZERO
	finished.emit(ended)


## Fades out what is left of the previous clip's pose while moving into this one.
func _fade_leftover() -> void:
	if _leftover.is_empty():
		return
	var blend: float = maxf(clip.lead_in(), SHORTEST_BLEND * 2.0)
	if time >= blend:
		_leftover.clear()
		return
	var left: float = 1.0 - smoothstep(0.0, 1.0, time / blend)
	for channel: int in ActionFrame.TRAVEL_X:
		frame.values[channel] += _leftover[channel] * left


## Returns how far [param old_values] is from [param new_values]. Feet and handholds are
## compared by where they are on the ground.
func _difference(
	old_values: PackedFloat32Array, new_values: PackedFloat32Array, old_moved: Vector2
) -> PackedFloat32Array:
	var difference: PackedFloat32Array = []
	difference.resize(ActionFrame.COUNT)
	for channel: int in ActionFrame.COUNT:
		difference[channel] = old_values[channel] - new_values[channel]
	for channel: int in [
		ActionFrame.NEAR_FOOT_X,
		ActionFrame.FAR_FOOT_X,
		ActionFrame.NEAR_HANDHOLD_X,
		ActionFrame.FAR_HANDHOLD_X,
	]:
		difference[channel] -= old_moved.x
		difference[channel + 1] -= old_moved.y
	# A body that rolled all the way around is upright again.
	difference[ActionFrame.SPIN] = wrapf(difference[ActionFrame.SPIN], -180.0, 180.0)
	return difference


func _travel_at(moment: float) -> Vector2:
	return Vector2(
		_curve.sample_channel(ActionFrame.TRAVEL_X, moment),
		_curve.sample_channel(ActionFrame.TRAVEL_Y, moment)
	)
