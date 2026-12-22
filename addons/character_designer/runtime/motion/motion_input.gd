class_name MotionInput
extends RefCounted
## What the character's body is doing this frame. Motion layers read it to decide how to move.
##
## Fill it from a [CharacterBody2D] with [method read_body], or set the fields yourself
## (the designer's puppet mode does that).

## Velocity in world pixels per second.
var velocity: Vector2 = Vector2.ZERO
## True while standing on the floor.
var on_floor: bool = true
## True while touching a wall.
var on_wall: bool = false
## Floor normal while on the floor, in world space.
var floor_normal: Vector2 = Vector2.UP
## True only on the frame the body touched the floor.
var just_landed: bool = false
## True only on the frame the body left the floor.
var just_left_floor: bool = false
## Point to look at, in world space. Only used while [member has_look_target] is true.
var look_target: Vector2 = Vector2.ZERO
## Set to true to make the character look at [member look_target].
var has_look_target: bool = false
## True while the character holds its fall back with its wings.
var is_gliding: bool = false
## Downward speed, in world pixels per second, just before the last landing.
var impact_speed: float = 0.0


## Copies the state of [param body]. Call once per physics frame, after
## [method CharacterBody2D.move_and_slide].
func read_body(body: CharacterBody2D) -> void:
	set_state(
		body.get_real_velocity(),
		body.is_on_floor(),
		body.get_floor_normal() if body.is_on_floor() else Vector2.UP,
		body.is_on_wall()
	)


## Sets this frame's state by hand and works out the landing and take-off events.
## Use it when there is no [CharacterBody2D], for example in the designer's preview.
func set_state(
	new_velocity: Vector2, new_on_floor: bool, new_floor_normal: Vector2, new_on_wall: bool = false
) -> void:
	var was_on_floor: bool = on_floor
	var falling_speed: float = maxf(velocity.y, 0.0)
	velocity = new_velocity
	on_floor = new_on_floor
	on_wall = new_on_wall
	floor_normal = new_floor_normal
	just_landed = on_floor and not was_on_floor
	just_left_floor = was_on_floor and not on_floor
	if just_landed:
		impact_speed = falling_speed
