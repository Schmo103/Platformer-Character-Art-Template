class_name TwoBoneIK
extends RefCounted
## Solves a two-bone chain such as thigh and shin, or upper arm and forearm.


## Returns where the middle joint (knee or elbow) goes so a chain starting at [param root]
## with segment lengths [param upper_length] and [param lower_length] reaches toward
## [param target]. The joint bends toward [param bend_toward]. If the target is out of
## reach the chain points straight at it.
static func solve_joint(
	root: Vector2, target: Vector2, upper_length: float, lower_length: float, bend_toward: Vector2
) -> Vector2:
	var to_target: Vector2 = target - root
	var direction: Vector2 = to_target.normalized() if to_target.length() > 0.0001 else Vector2.DOWN
	var min_reach: float = absf(upper_length - lower_length) + 0.001
	var max_reach: float = upper_length + lower_length - 0.001
	var distance: float = clampf(to_target.length(), min_reach, max_reach)
	var along: float = (
		(upper_length * upper_length + distance * distance - lower_length * lower_length)
		/ (2.0 * distance)
	)
	var height: float = sqrt(maxf(upper_length * upper_length - along * along, 0.0))
	var side: Vector2 = Vector2(-direction.y, direction.x)
	if side.dot(bend_toward) < 0.0:
		side = -side
	return root + direction * along + side * height
