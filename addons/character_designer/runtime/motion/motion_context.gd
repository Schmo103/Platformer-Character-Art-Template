class_name MotionContext
extends RefCounted
## Everything a [MotionLayer] can read while it builds a pose.
##
## "Rig space" is the character's own space: unflipped, in the character's own pixels,
## +x is the facing direction and +y is down. The owning [ProceduralCharacter2D] keeps
## this object between frames so smoothed values carry over.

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
## Velocity in rig space (facing-relative, in character pixels per second).
var rig_velocity: Vector2 = Vector2.ZERO
## Smoothed 0 to 1: 0 standing still, 1 at walk speed or faster.
var move_amount: float = 0.0
## Smoothed 0 to 1: 0 at walk speed or slower, 1 at run speed or faster.
var run_amount: float = 0.0
## Smoothed 0 to 1: 0 on the ground, 1 in the air.
var air_amount: float = 0.0
## Transform from rig space to world space.
var rig_to_world: Transform2D = Transform2D.IDENTITY
## Finds ground between two world points. Called as
## [code]ground_probe.call(from, to, collision_mask)[/code] and returns a [Dictionary] with
## [code]position[/code] and [code]normal[/code], or an empty one if nothing was hit.
## Not valid when ground cannot be checked, for example while editing a scene.
var ground_probe: Callable

var _rig_scale: float = 1.0


## Updates the derived values from [member input]. [param rig_scale] is the character's
## world scale, used to convert world speeds into character pixels.
func update(
	motion_set: MotionSet, new_delta: float, rig_scale: float, new_rig_to_world: Transform2D
) -> void:
	delta = new_delta
	_rig_scale = rig_scale
	rig_to_world = new_rig_to_world
	if absf(input.velocity.x) > motion_set.turn_threshold * rig_scale:
		facing = 1 if input.velocity.x > 0.0 else -1
	rig_velocity = Vector2(input.velocity.x * facing, input.velocity.y) / maxf(rig_scale, 0.001)
	var speed: float = rig_velocity.length() if input.on_floor else 0.0
	var target_move: float = clampf(speed / maxf(motion_set.walk_speed, 1.0), 0.0, 1.0)
	var run_range: float = maxf(motion_set.run_speed - motion_set.walk_speed, 1.0)
	var target_run: float = clampf((speed - motion_set.walk_speed) / run_range, 0.0, 1.0)
	var blend: float = 1.0 - exp(-motion_set.speed_smoothing * delta)
	move_amount = lerpf(move_amount, target_move, blend)
	run_amount = lerpf(run_amount, target_run, blend)
	var air_blend: float = 1.0 - exp(-motion_set.air_smoothing * delta)
	air_amount = lerpf(air_amount, 0.0 if input.on_floor else 1.0, air_blend)


## Returns [param rig_length] in character pixels converted to world pixels.
func to_world_length(rig_length: float) -> float:
	return rig_length * _rig_scale


## Returns [param world_speed] converted to character pixels per second.
func to_rig_speed(world_speed: float) -> float:
	return world_speed / maxf(_rig_scale, 0.001)


## Returns the distance travelled along the ground this frame, in character pixels.
func ground_distance() -> float:
	return rig_velocity.length() * delta if input.on_floor else 0.0
