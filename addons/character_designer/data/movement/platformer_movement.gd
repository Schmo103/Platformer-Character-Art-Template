@tool
class_name PlatformerMovement
extends Resource
## How a [PlatformerController2D] moves: speeds, jump shape and the small assists that
## make a platformer feel responsive. Save it as a .tres to share one feel between characters.
##
## The jump is set by its height and the time it takes to reach the top, and gravity is
## worked out from those, so the jump can be tuned without guessing at forces.
## All distances are world pixels and all times are seconds.

@export_group("Ground")
## Top speed while walking.
@export_range(1.0, 2000.0, 1.0, "suffix:px/s") var walk_speed: float = 220.0
## Top speed while the run button is held.
@export_range(1.0, 3000.0, 1.0, "suffix:px/s") var run_speed: float = 430.0
## Time to reach top speed from standing still on the ground.
@export_range(0.0, 2.0, 0.005, "suffix:s") var ground_accel_time: float = 0.09
## Time to stop from top speed on the ground after letting go.
@export_range(0.0, 2.0, 0.005, "suffix:s") var ground_decel_time: float = 0.06
## How much faster the character changes direction than it speeds up. Higher feels snappier.
@export_range(1.0, 6.0, 0.05) var turn_boost: float = 2.0

@export_group("Air")
## Time to reach top speed in the air. Longer gives less air control.
@export_range(0.0, 2.0, 0.005, "suffix:s") var air_accel_time: float = 0.14
## Time to stop in the air after letting go. Longer keeps more momentum.
@export_range(0.0, 2.0, 0.005, "suffix:s") var air_decel_time: float = 0.3

## How often a dash or backstep can be used in the air before touching the ground again.
@export_range(0, 10, 1) var air_dashes: int = 1

@export_group("Jump")
## Height of a full jump, with the jump button held to the top.
@export_range(1.0, 1000.0, 1.0, "suffix:px") var jump_height: float = 190.0
## Time to reach the top of a full jump.
@export_range(0.05, 2.0, 0.005, "suffix:s") var time_to_apex: float = 0.38
## Gravity multiplier while rising after the jump button is let go. Higher makes short hops
## shorter, so tapping and holding jump give clearly different heights.
@export_range(1.0, 10.0, 0.05) var release_gravity_scale: float = 3.0
## Gravity multiplier while falling. Above 1 makes falls faster than rises, which reads as
## weighty instead of floaty.
@export_range(0.5, 5.0, 0.05) var fall_gravity_scale: float = 1.7
## Fastest the character can fall.
@export_range(1.0, 5000.0, 1.0, "suffix:px/s") var max_fall_speed: float = 1000.0

@export_group("Apex hang")
## Vertical speed below which the character counts as at the top of a jump.
@export_range(0.0, 1000.0, 1.0, "suffix:px/s") var apex_speed: float = 110.0
## Gravity multiplier at the top of a jump while jump is held. Below 1 adds a short hang
## that makes jumps easier to aim.
@export_range(0.0, 1.0, 0.01) var apex_gravity_scale: float = 0.5
## Extra air control at the top of a jump. 1.5 means 50 percent more.
@export_range(1.0, 3.0, 0.05) var apex_control_boost: float = 1.4

@export_group("Fast fall")
## Gravity multiplier while falling with down held.
@export_range(1.0, 5.0, 0.05) var fast_fall_gravity_scale: float = 2.2
## Fastest fall while down is held.
@export_range(1.0, 5000.0, 1.0, "suffix:px/s") var fast_fall_max_speed: float = 1400.0

@export_group("Glide")
## Fastest fall of a character with wings while jump is held.
@export_range(1.0, 2000.0, 1.0, "suffix:px/s") var glide_fall_speed: float = 120.0
## How strongly the wings bring a fall to that speed, compared to gravity. Higher catches a
## fast fall sooner.
@export_range(0.05, 5.0, 0.05) var glide_strength: float = 0.7

@export_group("Assists")
## Time after walking off a ledge during which a jump still works ("coyote time").
@export_range(0.0, 0.5, 0.005, "suffix:s") var coyote_time: float = 0.1
## Time a jump pressed just before landing is remembered and done on landing.
@export_range(0.0, 0.5, 0.005, "suffix:s") var jump_buffer_time: float = 0.12
## How far the character is nudged sideways around a ceiling corner it clips while rising.
## 0 turns it off.
@export_range(0.0, 32.0, 0.5, "suffix:px") var corner_correction: float = 10.0


## Gravity for a full jump, worked out from [member jump_height] and [member time_to_apex].
func base_gravity() -> float:
	return 2.0 * jump_height / (time_to_apex * time_to_apex)


## Upward speed given at the start of a jump.
func jump_speed() -> float:
	return 2.0 * jump_height / time_to_apex


## Returns the gravity to use for vertical speed [param velocity_y] (+y is down).
func gravity_for(velocity_y: float, jump_held: bool, down_held: bool) -> float:
	var gravity: float = base_gravity()
	if velocity_y > 0.0 and down_held:
		return gravity * fast_fall_gravity_scale
	if jump_held and absf(velocity_y) < apex_speed:
		return gravity * apex_gravity_scale
	if velocity_y < 0.0:
		return gravity if jump_held else gravity * release_gravity_scale
	return gravity * fall_gravity_scale


## Returns the vertical speed of a character that falls at [param velocity_y] on spread wings
## for [param delta] seconds.
func glide_speed(velocity_y: float, delta: float) -> float:
	return move_toward(velocity_y, glide_fall_speed, base_gravity() * glide_strength * delta)


## Fastest fall allowed, depending on whether down is held.
func fall_speed_limit(down_held: bool) -> float:
	return fast_fall_max_speed if down_held else max_fall_speed


## Returns the next horizontal speed when moving from [param speed] toward
## [param input] times the top speed for [param delta] seconds.
func next_speed(
	speed: float, input: float, running: bool, on_floor: bool, at_apex: bool, delta: float
) -> float:
	var top_speed: float = run_speed if running else walk_speed
	var target: float = input * top_speed
	var rate: float
	if is_zero_approx(input):
		rate = top_speed / maxf(ground_decel_time if on_floor else air_decel_time, 0.001)
	else:
		rate = top_speed / maxf(ground_accel_time if on_floor else air_accel_time, 0.001)
		if signf(speed) != signf(input) and not is_zero_approx(speed):
			rate *= turn_boost
		if absf(speed) > top_speed and signf(speed) == signf(input):
			# Faster than this top speed (for example after letting go of run): ease down.
			rate = top_speed / maxf(ground_decel_time if on_floor else air_decel_time, 0.001)
	if at_apex and not on_floor:
		rate *= apex_control_boost
	return move_toward(speed, target, rate * delta)
