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
## How much faster the rest of a jump's poses are played once it has landed early.
const LANDING_RUSH: float = 3.0
## Part of a jump that is kept for the moment of landing, in seconds.
const LANDING_MARGIN: float = 0.02
## How quickly the feet come back under a body that has moved while a clip such as a guard or
## a crouch is held.
const FEET_RETURN_SPEED: float = 10.0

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
## Seconds until a jump lands, as told by [method guide_flight]. Negative when nobody tells,
## and the clip then flies the path it was drawn with.
var _until_landing: float = -1.0
var _has_landed: bool = false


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
	_until_landing = -1.0
	_has_landed = false
	_weight_at_start = weight if previous != null else 0.0
	frame.values = _curve.sample(0.0)
	_leftover.clear()
	if previous != null:
		_leftover = _difference(old_values, frame.values, old_moved)
	if previous != null:
		finished.emit(previous)
	started.emit(clip)


## Ends a looping clip: right away, or by its last poses if it
## [member ActionClip.finishes_when_released] or [param plays_out] is true.
func release(plays_out: bool = false) -> void:
	if clip == null or not clip.loops:
		return
	if plays_out or clip.finishes_when_released:
		_released = true
	else:
		stop()


## Leaves the clip right away, wherever it is.
func stop() -> void:
	if clip != null and _stopping < 0.0:
		_stopping = STOP_TIME


## Holds the clip still for [param seconds], for example when a blow lands.
func pause(seconds: float) -> void:
	_pause = maxf(_pause, seconds)


## Returns true from the moment another clip may follow.
func can_follow() -> bool:
	return clip == null or _stopping >= 0.0 or (clip.next_from > 0.0 and time >= clip.next_from)


## Returns true while the body goes back to its stance after the last pose of the clip.
func is_leaving() -> bool:
	return clip != null and (time >= clip.lead_out() or _stopping >= 0.0)


## Returns true while the clip needs both feet for itself.
func is_using_legs() -> bool:
	return clip != null and clip.uses_legs() and not is_leaving()


## Returns true while the character has to keep facing the side the clip was started toward.
func is_holding_side() -> bool:
	if clip == null or is_leaving():
		return false
	return clip.kind == ActionClip.Kind.ATTACK or clip.leaves_ground() or is_moving_character()


## Returns true while the clip, and not gravity or the player, moves the character.
func is_moving_character() -> bool:
	return clip != null and _stopping < 0.0 and clip.travels() and time < clip.lead_out()


## Returns true while the clip has the character off the ground: climbing, or between the
## take-off and the landing of a jump.
func is_airborne() -> bool:
	if clip == null or _stopping >= 0.0:
		return false
	return (clip.flies and clip.travels()) or (is_jumping() and not _has_landed)


## Returns true between the take-off and the landing pose of a jump.
func is_jumping() -> bool:
	return clip != null and clip.jumps() and time >= clip.takes_off_at and time < clip.lands_at


## Returns true while the clip has the body turned over, as in a roll.
func is_spinning() -> bool:
	return clip != null and not is_zero_approx(frame.at(ActionFrame.SPIN))


## Tells how many seconds the jump still has to go until it lands. Call it every frame of a
## jump that is moved by gravity, with 0 once the character is on the ground.
func guide_flight(seconds: float) -> void:
	_until_landing = maxf(seconds, 0.0)
	_has_landed = _has_landed or seconds <= 0.0


## Works out [member velocity] for the coming frame of [param delta] seconds.
## [param leg_length] is in character pixels.
func plan(delta: float, leg_length: float) -> void:
	velocity = Vector2.ZERO
	if not is_moving_character() or delta <= 0.0 or _pause > 0.0:
		return
	var next: float = _next_time(delta)
	var step: Vector2 = Vector2.ZERO
	if clip.loops and not _released and next > clip.loop_to:
		step = _travel_at(clip.loop_to) - _travel_at(time)
		step += _travel_at(next - clip.loop_to + clip.loop_from) - _travel_at(clip.loop_from)
	else:
		step = _travel_at(next) - _travel_at(time)
	velocity = step * leg_length / 100.0 / delta
	if is_jumping() and _until_landing >= 0.0:
		# A thrown body keeps its speed over the ground.
		var distance: Vector2 = _travel_at(clip.lands_at) - _travel_at(clip.takes_off_at)
		var speed: float = distance.x * leg_length / 100.0 / get_flight_time()
		velocity = Vector2(speed, 0.0)


## Returns how many seconds the jump of the clip lasts over level ground.
func get_flight_time() -> float:
	return maxf((clip.lands_at - clip.takes_off_at) / clip.speed, 0.01)


## Returns the moment of the clip that comes [param delta] seconds from now.
func _next_time(delta: float) -> float:
	var next: float = time + delta * clip.speed
	if not is_jumping() or _until_landing < 0.0:
		return next
	if _has_landed:
		return minf(time + delta * clip.speed * LANDING_RUSH, clip.lands_at)
	# Spread what is left of the jump over the time it still takes.
	var last: float = clip.lands_at - LANDING_MARGIN
	return move_toward(time, last, (last - time) * delta / maxf(_until_landing, delta))


## Moves on by [param delta] seconds. [param step] is how far the character really moved
## meanwhile, in character pixels, facing right. [param walking] is how much of a walk or run
## the legs are in, from 0 to 1.
func advance(
	delta: float, step: Vector2, leg_length: float, on_floor: bool = true, walking: float = 0.0
) -> void:
	if clip == null:
		return
	if _pause > 0.0:
		_pause -= delta
		return
	var before: float = time
	var was_jumping: bool = is_jumping() and _until_landing >= 0.0
	time = _next_time(delta)
	if was_jumping or not (on_floor or clip.flies):
		# The body flies as gravity has it. The feet stay with it as they were drawn.
		moved = _travel_at(time)
	else:
		# On the ground only the way along it counts. Going up or down a slope does not lift
		# or lower the feet of the clip.
		var way: Vector2 = Vector2(signf(step.x) * step.length(), 0.0)
		var own_step: Vector2 = step if is_airborne() else way
		moved += own_step * 100.0 / leg_length
	if clip.loops and not _released and time >= clip.loop_to and clip.loop_to > clip.loop_from:
		time -= clip.loop_to - clip.loop_from
		moved -= _travel_at(clip.loop_to) - _travel_at(clip.loop_from)
	_bring_feet_along(delta, walking)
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


## Forgets the way that was walked during a clip. Without this, the feet of a guard that is
## held while walking would be drawn back to where it was first raised.
func _bring_feet_along(delta: float, walking: float) -> void:
	var share: float = 0.0 if clip.uses_legs() else walking
	if clip.loops and not clip.travels():
		share = maxf(share, 1.0 - exp(-FEET_RETURN_SPEED * delta))
	moved = moved.lerp(_travel_at(time), share)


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
