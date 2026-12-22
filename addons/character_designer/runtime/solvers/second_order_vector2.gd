class_name SecondOrderVector2
extends RefCounted
## The two-dimensional version of [SecondOrderFloat]: a springy follower for a point.

var value: Vector2 = Vector2.ZERO
var _velocity: Vector2 = Vector2.ZERO
var _previous_target: Vector2 = Vector2.ZERO
var _k1: float = 0.0
var _k2: float = 0.0
var _k3: float = 0.0


func _init(
	frequency: float, damping: float, response: float, start: Vector2 = Vector2.ZERO
) -> void:
	configure(frequency, damping, response)
	reset(start)


## Changes the settings without resetting the current value.
func configure(frequency: float, damping: float, response: float) -> void:
	var omega: float = TAU * maxf(frequency, 0.001)
	_k1 = damping / (PI * maxf(frequency, 0.001))
	_k2 = 1.0 / (omega * omega)
	_k3 = response * damping / omega


## Jumps to [param position] and stops moving.
func reset(position: Vector2) -> void:
	value = position
	_previous_target = position
	_velocity = Vector2.ZERO


## Moves toward [param target] over [param delta] seconds and returns the new value.
func update(delta: float, target: Vector2) -> Vector2:
	if delta <= 0.0:
		return value
	var target_velocity: Vector2 = (target - _previous_target) / delta
	_previous_target = target
	var stable_k2: float = maxf(_k2, maxf(delta * delta / 2.0 + delta * _k1 / 2.0, delta * _k1))
	value += delta * _velocity
	_velocity += delta * (target + _k3 * target_velocity - value - _k1 * _velocity) / stable_k2
	return value
