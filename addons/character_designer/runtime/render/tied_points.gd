class_name TiedPoints
extends RefCounted
## Points tied to the bones around them. Points near a joint turn around it, instead of
## going straight from where one bone has them to where the other has them. That way a knee or
## elbow stays as thick when it is folded.
##
## The graphics card moves the points, see bend_points.gdshaderinc: each frame it only needs to
## know how the bones moved, from [method bends] and [method stretches]. [method placed] does
## the same here.

## A point that follows one bone at least this much is left to that bone alone.
const OWNED: float = 0.995
## Most bones a point follows. Any others have next to no share.
const MOST_FOLLOWED: int = 8
## Most bones a part can have. Same as in bend_points.gdshaderinc.
const MOST_BONES: int = 16
## Bones a point follows less than this don't count for [method reach].
const LITTLE: float = 0.05

## Where the points are at rest.
var places: PackedVector2Array = []
## For each point, the [constant MOST_FOLLOWED] bones it follows most, and its share of each.
var _followed: PackedInt32Array = []
var _shares: PackedFloat32Array = []

## Where the bones are at rest, and what leads from rig space to there.
var _rest: Array[Transform2D] = []
var _rest_turns: PackedFloat32Array = []
var _to_bones: Array[Transform2D] = []
## The room that the points of each bone take up around it at rest. Empty for none.
var _rooms: Array[Rect2] = []


## [param rest] holds where the bones are at rest.
func _init(rest: Array[Transform2D]) -> void:
	_rest = rest
	for bone: Transform2D in rest:
		_to_bones.append(bone.affine_inverse())
		_rest_turns.append(bone.get_rotation())
		_rooms.append(Rect2())


## Adds a point at [param place] at rest. [param weights] is how much it follows each bone.
func add(place: Vector2, weights: PackedFloat32Array) -> void:
	places.append(place)
	var order: Array = range(weights.size())
	order.sort_custom(func(a: int, b: int) -> bool: return weights[a] > weights[b])
	order.resize(mini(order.size(), 1 if weights[order[0]] >= OWNED else MOST_FOLLOWED))
	var total: float = 0.0
	for bone: int in order:
		total += weights[bone]
	for index: int in MOST_FOLLOWED:
		var bone: int = order[index] if index < order.size() else 0
		var share: float = weights[bone] / total if index < order.size() else 0.0
		_followed.append(bone)
		_shares.append(share)
		if share > LITTLE:
			_make_room(bone, _to_bones[bone] * place)


func _make_room(bone: int, spot: Vector2) -> void:
	if _rooms[bone].has_area():
		_rooms[bone] = _rooms[bone].expand(spot)
	else:
		_rooms[bone] = Rect2(spot, Vector2.ZERO).grow(0.01)


## Returns four numbers for each point that the shader finds in CUSTOM0, or in CUSTOM1 for the
## [param second] four. Each stands for a bone and, behind the decimal point, half its share.
func for_shader(second: bool) -> PackedFloat32Array:
	var numbers: PackedFloat32Array = []
	for start: int in range(4 if second else 0, _followed.size(), MOST_FOLLOWED):
		for next: int in range(start, start + 4):
			numbers.append(_followed[next] + _shares[next] * 0.5)
	return numbers


## Returns a rectangle that all points are in with the bones at [param transforms].
func reach(transforms: Array[Transform2D]) -> Rect2:
	var room: Rect2 = Rect2()
	for bone: int in transforms.size():
		if _rooms[bone].has_area():
			var moved: Rect2 = transforms[bone] * _rooms[bone]
			room = room.merge(moved) if room.has_area() else moved
	return room.grow(1.0)


## Returns how each bone moves the points from their rest places, as a planar dual
## quaternion: x and y turn, z and w move. A mix of two of these turns around the joint
## the bones share.
func bends(transforms: Array[Transform2D]) -> PackedVector4Array:
	var result: PackedVector4Array = []
	for bone: int in transforms.size():
		var at: Transform2D = transforms[bone]
		var turn: float = at.get_rotation() - _rest_turns[bone]
		var half: Vector2 = Vector2.from_angle(wrapf(turn, -PI, PI) / 2.0)
		var shift: Vector2 = at.origin - _rest[bone].origin.rotated(turn)
		var bend: Vector4 = Vector4(
			half.x,
			half.y,
			(shift.x * half.x + shift.y * half.y) / 2.0,
			(shift.y * half.x - shift.x * half.y) / 2.0
		)
		# The same turn can be written in two ways. Take the one nearest to the first bone.
		if bone > 0 and bend.x * result[0].x + bend.y * result[0].y < 0.0:
			bend = -bend
		result.append(bend)
	return result


## Returns what the size of each bone adds to its points, from their rest places. Returns
## nothing when all bones have their own size, which is most of the time.
func stretches(transforms: Array[Transform2D]) -> Array[Transform2D]:
	var result: Array[Transform2D] = []
	if transforms.all(_has_own_size):
		return result
	for bone: int in transforms.size():
		var at: Transform2D = transforms[bone]
		var turn: Transform2D = Transform2D(at.get_rotation(), Vector2.ZERO)
		var stretch: Transform2D = Transform2D(at.x - turn.x, at.y - turn.y, Vector2.ZERO)
		result.append(stretch * _to_bones[bone])
	return result


static func _has_own_size(at: Transform2D) -> bool:
	return at.y.is_equal_approx(-at.x.orthogonal()) and is_equal_approx(at.x.length_squared(), 1.0)


## Returns where the points are with the bones at [param transforms].
func placed(transforms: Array[Transform2D]) -> PackedVector2Array:
	var turns: PackedVector4Array = bends(transforms)
	var sizes: Array[Transform2D] = stretches(transforms)
	var result: PackedVector2Array = []
	for index: int in places.size():
		var bend: Vector4 = Vector4.ZERO
		var stretch: Vector2 = Vector2.ZERO
		for next: int in range(index * MOST_FOLLOWED, (index + 1) * MOST_FOLLOWED):
			bend += turns[_followed[next]] * _shares[next]
			if not sizes.is_empty():
				stretch += sizes[_followed[next]] * places[index] * _shares[next]
		var size: float = maxf(bend.x * bend.x + bend.y * bend.y, 0.000001)
		var across: Vector2 = Vector2(bend.x * bend.x - bend.y * bend.y, 2.0 * bend.x * bend.y)
		var turn: Transform2D = Transform2D(
			across / size,
			across.orthogonal() * -1.0 / size,
			(
				Vector2(bend.x * bend.z - bend.y * bend.w, bend.x * bend.w + bend.y * bend.z)
				* 2.0
				/ size
			)
		)
		result.append(turn * places[index] + stretch)
	return result
