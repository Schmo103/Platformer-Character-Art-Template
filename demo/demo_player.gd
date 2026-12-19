extends CharacterBody2D
## Minimal platformer controller for trying characters out.
## Arrow keys or A/D to move, hold Shift to run, Space or Up to jump.

@export var walk_speed: float = 200.0
@export var run_speed: float = 440.0
@export var acceleration: float = 1800.0
@export var jump_speed: float = 650.0

var _gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")


func _physics_process(delta: float) -> void:
	var direction: float = Input.get_axis("ui_left", "ui_right")
	if Input.is_physical_key_pressed(KEY_A):
		direction -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		direction += 1.0
	direction = clampf(direction, -1.0, 1.0)
	var top_speed: float = run_speed if Input.is_physical_key_pressed(KEY_SHIFT) else walk_speed
	velocity.x = move_toward(velocity.x, direction * top_speed, acceleration * delta)
	if not is_on_floor():
		velocity.y += _gravity * delta
	elif Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("ui_up"):
		velocity.y = -jump_speed
	move_and_slide()
