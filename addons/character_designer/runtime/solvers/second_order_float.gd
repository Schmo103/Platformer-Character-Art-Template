class_name SecondOrderFloat
extends RefCounted
## A springy follower for one number: it chases a target with overshoot and settling
## controlled by three artist-friendly settings.
##
## [b]Frequency[/b] is how fast it responds (cycles per second). [b]Damping[/b] below 1
## wobbles, 1 settles smoothly, above 1 is sluggish. [b]Response[/b] above 1 overshoots
## on the way in, below 0 starts by moving the wrong way (anticipation).

var value: float = 0.0
var _velocity: float = 0.0
var _previous_target: float = 0.0
var _k1: float = 0.0
var _k2: float = 0.0
var _k3: float = 0.0


func _init(frequency: float, damping: float, response: float, start: float = 0.0) -> void:
	configure(frequency, damping, response)
	value = start
	_previous_target = start


## Changes the settings without resetting the current value.
func configure(frequency: float, damping: float, response: float) -> void:
	var omega: float = TAU * maxf(frequency, 0.001)
	_k1 = damping / (PI * maxf(frequency, 0.001))
	_k2 = 1.0 / (omega * omega)
	_k3 = response * damping / omega


## Adds [param speed] to the current speed, for impacts. The value then swings out and
## settles back on its own, without jumping.
func kick(speed: float) -> void:
	_velocity += speed


## Moves toward [param target] over [param delta] seconds and returns the new value.
func update(delta: float, target: float) -> float:
	if delta <= 0.0:
		return value
	var target_velocity: float = (target - _previous_target) / delta
	_previous_target = target
	var stable_k2: float = maxf(_k2, maxf(delta * delta / 2.0 + delta * _k1 / 2.0, delta * _k1))
	value += delta * _velocity
	_velocity += delta * (target + _k3 * target_velocity - value - _k1 * _velocity) / stable_k2
	return value
