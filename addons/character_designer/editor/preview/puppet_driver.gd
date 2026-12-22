extends RefCounted
## Makes the preview character perform one state in place: idle, walk, run, jump or fall.

enum State { IDLE, WALK, RUN, JUMP, FALL }

const JUMP_SPEED: float = 300.0
const FALL_SPEED: float = 350.0
const GROUND_TIME: float = 0.5
const AIR_TIME: float = 0.9

## The state to perform.
var state: State = State.IDLE
## Multiplies the walk and run speeds.
var speed_scale: float = 1.0
## Face left instead of right.
var face_left: bool = false

var _time: float = 0.0


## Fills [param motion] for this frame.
func update(delta: float, motion: MotionInput, motion_set: MotionSet) -> void:
	_time += delta
	var direction: float = -1.0 if face_left else 1.0
	match state:
		State.IDLE:
			motion.set_state(Vector2(direction * 0.01, 0.0), true, Vector2.UP)
		State.WALK:
			motion.set_state(
				Vector2(direction * motion_set.walk_speed * speed_scale, 0.0), true, Vector2.UP
			)
		State.RUN:
			motion.set_state(
				Vector2(direction * motion_set.run_speed * speed_scale, 0.0), true, Vector2.UP
			)
		State.FALL:
			motion.set_state(Vector2(direction * 0.01, FALL_SPEED), false, Vector2.UP)
		State.JUMP:
			_update_jump(motion, direction)


## Makes the character stand still for this frame, whatever the [member state].
func stand(motion: MotionInput) -> void:
	motion.set_state(Vector2(-0.01 if face_left else 0.01, 0.0), true, Vector2.UP)


## Height of the character above the ground, for the jump loop.
func get_height() -> float:
	if state != State.JUMP:
		return 0.0
	var t: float = fmod(_time, GROUND_TIME + AIR_TIME) - GROUND_TIME
	if t <= 0.0:
		return 0.0
	return JUMP_SPEED * t - JUMP_SPEED / AIR_TIME * t * t


func _update_jump(motion: MotionInput, direction: float) -> void:
	var t: float = fmod(_time, GROUND_TIME + AIR_TIME) - GROUND_TIME
	if t <= 0.0:
		motion.set_state(Vector2(direction * 0.01, 0.0), true, Vector2.UP)
		return
	var vertical: float = -JUMP_SPEED + 2.0 * JUMP_SPEED * t / AIR_TIME
	motion.set_state(Vector2(direction * 0.01, vertical), false, Vector2.UP)
