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

var _rig_scale: float = 1.0
## Goes from -1 (facing left) to 1 (facing right) during a turn.
var _turn: float = 1.0
var _head_turn: float = 1.0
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


## Turns toward the way the body moves. The rig flips halfway through the turn, when the
## body is seen side-on. See [TurnView] for how the turn is drawn.
func _update_facing(motion_set: MotionSet, rig_scale: float) -> void:
	var wanted: float = signf(_turn)
	# A body that is rolled or stepping back by a clip keeps facing the same way.
	var led: bool = (
		action.is_moving_character() or (action.clip != null and action.clip.leaves_ground())
	)
	if not led and absf(input.velocity.x) > motion_set.turn_threshold * rig_scale:
		wanted = signf(input.velocity.x)
		turn_target = 0.0
	elif turn_target != 0.0:
		wanted = turn_target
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


## Returns the distance travelled along the ground this frame, in character pixels.
func ground_distance() -> float:
	return rig_velocity.length() * delta if input.on_floor else 0.0
