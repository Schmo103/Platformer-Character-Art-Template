class_name MotionContext
extends RefCounted
## Everything a [MotionLayer] can read while it builds a pose.
##
## "Rig space" is the character's own space: unflipped, in the character's own pixels,
## +x is the facing direction and +y is down. The owning [ProceduralCharacter2D] keeps
## this object between frames so smoothed values carry over.

## How much sooner than the body the head finishes a turn.
const HEAD_LEAD: float = 1.7

## Raw body state for this frame.
var input: MotionInput = MotionInput.new()
## The character's skeleton.
var rig: RigDefinition
## Bones sorted parents first, for [method RigKinematics.global_transforms].
var bones_parent_first: Array[BoneDefinition] = []
## Seconds since the last frame.
var delta: float = 0.0
## 1 when facing right, -1 when facing left.
var facing: int = 1
## True only on the frame the character flipped to face the other way.
var just_turned: bool = false
## How far the body faces [member facing]: 1 normally, 0 side-on at the middle of a turn.
var body_turn: float = 1.0
## The same for the head, which turns first. Negative while it already looks the other way.
var head_turn: float = 1.0
## Velocity in rig space (facing-relative, in character pixels per second).
var rig_velocity: Vector2 = Vector2.ZERO
## Smoothed 0 to 1: 0 standing still, 1 at walk speed or faster. In the air it follows the
## sideways speed, so a running jump lands back in the run.
var move_amount: float = 0.0
## Smoothed 0 to 1: 0 at walk speed or slower, 1 at run speed or faster.
var run_amount: float = 0.0
## Smoothed 0 to 1: 0 on the ground, 1 in the air.
var air_amount: float = 0.0
## Transform from rig space to world space.
var rig_to_world: Transform2D = Transform2D.IDENTITY
## How the character's weapon is held, or null without a weapon.
var weapon: WeaponStyle
## How the character's shield is held, or null without a shield.
var shield: ShieldStyle
## The clip the character is playing, if any.
var action: ActionPlayer = ActionPlayer.new()
## Length of a leg, in character pixels.
var leg_length: float = 1.0
## Where each elbow was last frame, from its shoulder, by forearm. See
## [method ArmSolver.settle_elbow].
var elbows: Dictionary[StringName, Vector2] = {}
## Finds ground between two world points. Called as
## [code]ground_probe.call(from, to, collision_mask)[/code] and returns a [Dictionary] with
## [code]position[/code] and [code]normal[/code], or an empty one if nothing was hit.
## Not valid when ground cannot be checked, for example while editing a scene.
var ground_probe: Callable
## The ground around the character as it was last seen, or null if it is never looked at.
var ground: GroundProfile

## Side to turn to while standing still, 1 for right and -1 for left. 0 once turned.
var turn_target: float = 0.0
## Side to face whichever way the body moves, 1 for right and -1 for left. 0 faces the way it
## moves.
var aim: float = 0.0
## Side the clip that is playing was started toward, 1 or -1.
var clip_side: int = 1

var _rig_scale: float = 1.0
## Goes from -1 (facing left) to 1 (facing right) during a turn.
var _turn: float = 1.0
var _head_turn: float = 1.0
var _wanted_side: float = 0.0
var _move: SecondOrderFloat = SecondOrderFloat.new(1.0, 1.0, 0.0)
var _run: SecondOrderFloat = SecondOrderFloat.new(1.0, 1.0, 0.0)
var _air: SecondOrderFloat = SecondOrderFloat.new(1.0, 1.0, 0.0)


## Updates the derived values from [member input]. [param rig_scale] is the character's
## world scale, used to convert world speeds into character pixels.
func update(
	motion_set: MotionSet, new_delta: float, rig_scale: float, new_rig_to_world: Transform2D
) -> void:
	delta = new_delta
	_rig_scale = rig_scale
	rig_to_world = new_rig_to_world
	_update_facing(motion_set, rig_scale)
	rig_velocity = Vector2(input.velocity.x * facing, input.velocity.y) / maxf(rig_scale, 0.001)
	var speed: float = rig_velocity.length() if input.on_floor else absf(rig_velocity.x)
	var target_move: float = clampf(speed / maxf(motion_set.walk_speed, 1.0), 0.0, 1.0)
	var run_range: float = maxf(motion_set.run_speed - motion_set.walk_speed, 1.0)
	var target_run: float = clampf((speed - motion_set.walk_speed) / run_range, 0.0, 1.0)
	move_amount = _ease(_move, target_move, motion_set.speed_smoothing)
	run_amount = _ease(_run, target_run, motion_set.speed_smoothing)
	air_amount = _ease(_air, 0.0 if input.on_floor else 1.0, motion_set.air_smoothing)


## Remembers which way a clip that starts now goes: to [param direction], or if that is 0 to
## the side the character faces or is turning to.
func choose_clip_side(direction: float) -> void:
	for side: float in [direction, aim, turn_target, _wanted_side, float(facing)]:
		if side != 0.0:
			clip_side = int(signf(side))
			return


## Returns how far the body moves this frame along the way of the clip that is playing, in
## character pixels.
func clip_step() -> Vector2:
	var side: int = clip_side if action.is_holding_side() else facing
	return Vector2(rig_velocity.x * facing * side, rig_velocity.y) * delta


## Turns toward the aim, or else the way the body moves. The rig flips halfway through
## the turn, when the body is seen side-on. See [TurnView] for how the turn is drawn.
func _update_facing(motion_set: MotionSet, rig_scale: float) -> void:
	var wanted: float = signf(_turn)
	if action.is_holding_side():
		# A body that strikes, rolls or steps back keeps facing the same way.
		wanted = float(clip_side)
	elif aim != 0.0:
		wanted = signf(aim)
	elif absf(input.velocity.x) > motion_set.turn_threshold * rig_scale:
		wanted = signf(input.velocity.x)
		turn_target = 0.0
	elif turn_target != 0.0:
		wanted = turn_target
	_wanted_side = wanted
	if motion_set.turn_time > 0.0:
		_turn = move_toward(_turn, wanted, 2.0 * delta / motion_set.turn_time)
		_head_turn = move_toward(_head_turn, wanted, 2.0 * HEAD_LEAD * delta / motion_set.turn_time)
	else:
		_turn = wanted
		_head_turn = wanted
	if _turn == turn_target:
		turn_target = 0.0
	var new_facing: int = facing if is_zero_approx(_turn) else int(signf(_turn))
	just_turned = new_facing != facing
	facing = new_facing
	body_turn = sin(_turn * facing * PI / 2.0)
	head_turn = sin(_head_turn * facing * PI / 2.0)


## Returns true while the character is partway through turning around.
func is_turning() -> bool:
	return absf(_turn) < 1.0 or absf(_head_turn) < 1.0


## Returns how far below straight ahead the look target is, seen from [param eye] in rig space,
## in radians. Above is negative. It fades to 0 for a target right on top of the character.
func angle_to_target(eye: Vector2) -> float:
	if not input.has_look_target:
		return 0.0
	var way: Vector2 = rig_to_world.affine_inverse() * input.look_target - eye
	return atan2(way.y, absf(way.x)) * smoothstep(0.0, leg_length * 0.5, way.length())


## Moves [param follower] toward [param target], starting and stopping gently.
func _ease(follower: SecondOrderFloat, target: float, smoothing: float) -> float:
	# A critically damped spring that settles about as fast as a plain blend of this speed.
	follower.configure(smoothing / PI, 1.0, 0.0)
	return clampf(follower.update(delta, target), 0.0, 1.0)


## Returns [param rig_length] in character pixels converted to world pixels.
func to_world_length(rig_length: float) -> float:
	return rig_length * _rig_scale


## Returns [param world_speed] converted to character pixels per second.
func to_rig_speed(world_speed: float) -> float:
	return world_speed / maxf(_rig_scale, 0.001)


## Returns the distance travelled along the ground this frame, in character pixels. Negative
## while walking backward, away from the [member aim].
func ground_distance() -> float:
	if not input.on_floor:
		return 0.0
	var is_backward: bool = aim != 0.0 and rig_velocity.x < 0.0
	return rig_velocity.length() * delta * (-1.0 if is_backward else 1.0)
