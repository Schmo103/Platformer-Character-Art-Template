class_name ActionCurve
extends RefCounted
## Draws a smooth path through the keys of an [ActionClip].
##
## The path passes through a key at speed when the movement goes on, and slows to a stop only
## where it turns back. That is how real limbs move; easing in and out of every key makes a
## body look like a machine going from pose to pose.

## How long before the hands each part of the body moves, in seconds. A blow starts in the
## legs and hips and reaches the weapon last.
const HIPS_LEAD: float = 0.03
const CHEST_LEAD: float = 0.015
const WEAPON_LAG: float = 0.014

var _times: PackedFloat32Array = []
var _values: Array[PackedFloat32Array] = []
var _slopes: Array[PackedFloat32Array] = []
var _leads: PackedFloat32Array = []


func _init(clip: ActionClip) -> void:
	for key: ActionKey in clip.keys:
		if key != null and (_times.is_empty() or key.time > _times[-1]):
			_times.append(key.time)
			_values.append(ActionFrame.read_key(key))
	for index: int in _times.size():
		_slopes.append(_slopes_at(index))
	_leads.resize(ActionFrame.COUNT)
	# Hands that hold on to something cannot trail behind the body.
	var spread: float = 0.0 if clip.handholds else clip.follow_through
	for channel: int in [ActionFrame.HIPS_X, ActionFrame.HIPS_Y, ActionFrame.HIPS_TURN]:
		_leads[channel] = HIPS_LEAD * spread
	for channel: int in [ActionFrame.TORSO, ActionFrame.CHEST_TURN]:
		_leads[channel] = CHEST_LEAD * spread
	for channel: int in [ActionFrame.WEAPON_ANGLE, ActionFrame.WEAPON_TILT]:
		_leads[channel] = -WEAPON_LAG * spread


func is_empty() -> bool:
	return _times.is_empty()


## Returns every number of the clip at [param time].
func sample(time: float) -> PackedFloat32Array:
	var frame: PackedFloat32Array = []
	frame.resize(ActionFrame.COUNT)
	for channel: int in ActionFrame.COUNT:
		frame[channel] = sample_channel(channel, time + _leads[channel])
	return frame


## Returns one number of the clip at exactly [param time].
func sample_channel(channel: int, time: float) -> float:
	var last: int = _times.size() - 1
	if time <= _times[0]:
		return _values[0][channel]
	if time >= _times[last]:
		return _values[last][channel]
	var index: int = clampi(_times.bsearch(time, false) - 1, 0, last - 1)
	var span: float = _times[index + 1] - _times[index]
	var t: float = (time - _times[index]) / span
	return cubic_interpolate_slopes(
		_values[index][channel],
		_values[index + 1][channel],
		_slopes[index][channel] * span,
		_slopes[index + 1][channel] * span,
		t
	)


## Returns the point [param t] of the way from [param from] to [param to] on a curve that
## leaves with [param slope_from] and arrives with [param slope_to].
static func cubic_interpolate_slopes(
	from: float, to: float, slope_from: float, slope_to: float, t: float
) -> float:
	var t2: float = t * t
	var t3: float = t2 * t
	return (
		from * (2.0 * t3 - 3.0 * t2 + 1.0)
		+ slope_from * (t3 - 2.0 * t2 + t)
		+ to * (3.0 * t2 - 2.0 * t3)
		+ slope_to * (t3 - t2)
	)


## Returns the speed of every number at a key: none where the movement turns back, and never
## so fast that the path would swing past the keys.
func _slopes_at(index: int) -> PackedFloat32Array:
	var slopes: PackedFloat32Array = []
	slopes.resize(ActionFrame.COUNT)
	if index == 0 or index == _times.size() - 1:
		return slopes
	var before: float = _times[index] - _times[index - 1]
	var after: float = _times[index + 1] - _times[index]
	for channel: int in ActionFrame.COUNT:
		var here: float = _values[index][channel]
		var arriving: float = (here - _values[index - 1][channel]) / before
		var leaving: float = (_values[index + 1][channel] - here) / after
		if arriving * leaving <= 0.0:
			continue
		var slope: float = (arriving * after + leaving * before) / (before + after)
		var limit: float = 3.0 * minf(absf(arriving), absf(leaving))
		slopes[channel] = clampf(slope, -limit, limit)
	return slopes
