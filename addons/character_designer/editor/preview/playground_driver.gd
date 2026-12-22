extends RefCounted
## A tiny platformer controller for the designer's playground mode.
## Moves along the preview terrain with no physics engine, so it works inside the editor.

const ACCELERATION: float = 1200.0
const GRAVITY: float = 1000.0
const JUMP_SPEED: float = 380.0

var position: Vector2 = Vector2.ZERO
var velocity: Vector2 = Vector2.ZERO
var on_floor: bool = true


## Puts the character back on the ground at [param x].
func reset(x: float, terrain: Node2D) -> void:
	position = Vector2(x, terrain.height_at(x))
	velocity = Vector2.ZERO
	on_floor = true


## Advances one frame in which an action clip moves the character at [param speed]. With
## [param flies] it leaves the ground.
func carry(delta: float, terrain: Node2D, speed: Vector2, flies: bool, motion: MotionInput) -> void:
	var limits: Vector2 = terrain.get_x_range()
	position.x = clampf(position.x + speed.x * delta, limits.x + 20.0, limits.y - 20.0)
	var ground: float = terrain.height_at(position.x)
	position.y = minf(position.y + speed.y * delta, ground) if flies else ground
	on_floor = not flies
	velocity = speed if flies else Vector2(speed.x, 0.0)
	motion.set_state(speed, on_floor, terrain.normal_at(position.x) if on_floor else Vector2.UP)


## Advances one frame. [param direction] is -1, 0 or 1.
func update(
	delta: float,
	terrain: Node2D,
	motion_set: MotionSet,
	direction: float,
	run: bool,
	jump: bool,
	motion: MotionInput
) -> void:
	var top_speed: float = motion_set.run_speed if run else motion_set.walk_speed
	velocity.x = move_toward(velocity.x, direction * top_speed, ACCELERATION * delta)
	var limits: Vector2 = terrain.get_x_range()
	var next_x: float = clampf(position.x + velocity.x * delta, limits.x + 20.0, limits.y - 20.0)
	if absf(terrain.height_at(next_x) - position.y) > 30.0 and on_floor:
		next_x = position.x
		velocity.x = 0.0
	var ground: float = terrain.height_at(next_x)
	if on_floor:
		var old_y: float = position.y
		position = Vector2(next_x, ground)
		velocity.y = (position.y - old_y) / maxf(delta, 0.0001)
		if jump:
			velocity.y = -JUMP_SPEED
			on_floor = false
		elif ground > old_y + 6.0:
			on_floor = false
	else:
		velocity.y += GRAVITY * delta
		position = Vector2(next_x, position.y + velocity.y * delta)
		if position.y >= ground and velocity.y >= 0.0:
			position.y = ground
			on_floor = true
	var normal: Vector2 = terrain.normal_at(position.x) if on_floor else Vector2.UP
	motion.set_state(velocity, on_floor, normal)
	if on_floor:
		velocity.y = 0.0
