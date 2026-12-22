extends GutTest

const STEP: float = 1.0 / 60.0


## Simulates a jump from the floor and returns the highest point reached (positive is up).
## The jump button is held for [param held_frames] frames.
func _jump_peak(movement: PlatformerMovement, held_frames: int) -> float:
	var height: float = 0.0
	var velocity_y: float = -movement.jump_speed()
	var peak: float = 0.0
	for frame: int in 600:
		# Same half-step gravity as PlatformerController2D.
		var held: bool = frame < held_frames
		velocity_y += movement.gravity_for(velocity_y, held, false) * STEP * 0.5
		height -= velocity_y * STEP
		velocity_y += movement.gravity_for(velocity_y, held, false) * STEP * 0.5
		peak = maxf(peak, height)
		if velocity_y > 0.0:
			break
	return peak


func test_full_jump_reaches_jump_height() -> void:
	var movement: PlatformerMovement = PlatformerMovement.new()
	movement.apex_gravity_scale = 1.0
	assert_almost_eq(_jump_peak(movement, 1000), movement.jump_height, movement.jump_height * 0.01)


func test_apex_hang_adds_only_a_little_height() -> void:
	var movement: PlatformerMovement = PlatformerMovement.new()
	assert_almost_eq(_jump_peak(movement, 1000), movement.jump_height, movement.jump_height * 0.06)


func test_tapping_jump_gives_a_short_hop() -> void:
	var movement: PlatformerMovement = PlatformerMovement.new()
	assert_lt(_jump_peak(movement, 2), movement.jump_height * 0.5)


func test_falling_is_heavier_than_rising() -> void:
	var movement: PlatformerMovement = PlatformerMovement.new()
	var rising: float = movement.gravity_for(-movement.apex_speed - 50.0, true, false)
	var falling: float = movement.gravity_for(movement.apex_speed + 50.0, true, false)
	assert_gt(falling, rising)


func test_holding_down_falls_faster() -> void:
	var movement: PlatformerMovement = PlatformerMovement.new()
	assert_gt(movement.gravity_for(500.0, false, true), movement.gravity_for(500.0, false, false))
	assert_gt(movement.fall_speed_limit(true), movement.fall_speed_limit(false))


func test_reaches_walk_speed_in_accel_time() -> void:
	var movement: PlatformerMovement = PlatformerMovement.new()
	var speed: float = 0.0
	var frames: int = ceili(movement.ground_accel_time / STEP)
	for frame: int in frames:
		speed = movement.next_speed(speed, 1.0, false, true, false, STEP)
	assert_almost_eq(speed, movement.walk_speed, 0.01)


func test_turning_is_quicker_than_starting() -> void:
	var movement: PlatformerMovement = PlatformerMovement.new()
	var started: float = movement.next_speed(0.0, 1.0, false, true, false, STEP)
	var turned: float = movement.next_speed(100.0, -1.0, false, true, false, STEP)
	assert_gt(100.0 - turned, started)


func test_air_control_is_weaker_than_ground() -> void:
	var movement: PlatformerMovement = PlatformerMovement.new()
	var ground: float = movement.next_speed(0.0, 1.0, false, true, false, STEP)
	var air: float = movement.next_speed(0.0, 1.0, false, false, false, STEP)
	assert_lt(air, ground)
