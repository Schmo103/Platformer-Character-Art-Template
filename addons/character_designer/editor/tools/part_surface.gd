@tool
extends RefCounted
## Finds places on parts: which part is under the mouse, and where a share of a part is.
##
## A [PartDetail]'s points are pixels on shapes but shares of the sheet on cloth. The
## functions here hide that difference.


## Returns where [param part] is in the world.
static func transform_of(character: ProceduralCharacter2D, part: BodyPart) -> Transform2D:
	var node: Node2D = character.get_bone(part.bone_name)
	if node == null:
		return Transform2D.IDENTITY
	return node.global_transform * Transform2D(part.rotation, part.offset)


## Returns the outline of [param part] at rest, in its own space. Empty for sprites.
static func outline_of(part: BodyPart) -> PackedVector2Array:
	if part is ShapePart:
		var shape: ShapePart = part as ShapePart
		return ShapeSmoothing.smooth_closed(shape.points, shape.smoothing)
	if part is ClothPart:
		var cloth: ClothPart = part as ClothPart
		var grid: PackedVector2Array = cloth.get_rest_grid()
		var outline: PackedVector2Array = []
		for row: int in cloth.rows:
			outline.append(grid[row * cloth.columns])
		for row: int in range(cloth.rows - 1, -1, -1):
			outline.append(grid[row * cloth.columns + cloth.columns - 1])
		return outline
	return []


## Returns the front-most visible part under [param world], or null.
static func part_at(character: ProceduralCharacter2D, world: Vector2) -> BodyPart:
	var best: BodyPart = null
	for part: BodyPart in character.definition.parts:
		if part == null or not part.visible:
			continue
		if best != null and front_z_of(part) < front_z_of(best):
			continue
		var outline: PackedVector2Array = outline_of(part)
		var local: Vector2 = transform_of(character, part).affine_inverse() * world
		if outline.size() >= 3 and Geometry2D.is_point_in_polygon(local, outline):
			best = part
	return best


static func front_z_of(part: BodyPart) -> int:
	var cloth: ClothPart = part as ClothPart
	return cloth.front_z_index if cloth != null and cloth.front_share > 0.0 else part.z_index


## Returns a point in the part's space as a [PartDetail] point.
static func to_detail(part: FilledPart, point: Vector2) -> Vector2:
	return (part as ClothPart).share_at(point) if part is ClothPart else point


## Returns a [PartDetail] point in the part's space.
static func from_detail(part: FilledPart, point: Vector2) -> Vector2:
	return (part as ClothPart).point_at(point) if part is ClothPart else point


## Returns the size of the part at rest, in pixels.
static func size_of(part: FilledPart) -> Vector2:
	return bounds_of(outline_of(part)).size


static func bounds_of(points: PackedVector2Array) -> Rect2:
	if points.is_empty():
		return Rect2()
	var bounds: Rect2 = Rect2(points[0], Vector2.ZERO)
	for point: Vector2 in points:
		bounds = bounds.expand(point)
	return bounds


## Returns the [PartDetail] point at [param share] of the part: x goes from 0 at the front
## edge (the way the character faces) to 1 at the back edge, y from 0 at the top to 1 at the
## bottom. The edges are the part's own, so 0.5 is in the middle of a bent shape too.
static func spot(part: FilledPart, share: Vector2) -> Vector2:
	if part is ClothPart:
		return share
	var outline: PackedVector2Array = outline_of(part)
	var bounds: Rect2 = bounds_of(outline)
	# The very top and bottom may be a single point, which has no width.
	var y: float = bounds.position.y + bounds.size.y * clampf(share.y, 0.02, 0.98)
	var span: Vector2 = span_at(outline, y)
	return Vector2(lerpf(span.y, span.x, share.x), y)


## Returns how far [param outline] reaches at the height [param y]: x is its least and y its
## greatest x there. Both are in its middle if it isn't that high.
static func span_at(outline: PackedVector2Array, y: float) -> Vector2:
	var least: float = INF
	var greatest: float = -INF
	for index: int in outline.size():
		var a: Vector2 = outline[index]
		var b: Vector2 = outline[(index + 1) % outline.size()]
		if (a.y <= y) == (b.y <= y):
			continue
		var x: float = lerpf(a.x, b.x, (y - a.y) / (b.y - a.y))
		least = minf(least, x)
		greatest = maxf(greatest, x)
	if least > greatest:
		return Vector2.ONE * bounds_of(outline).get_center().x
	return Vector2(least, greatest)


## Returns the size of the area inside [param outline].
static func area_of(outline: PackedVector2Array) -> float:
	var twice: float = 0.0
	for index: int in outline.size():
		twice += outline[index - 1].cross(outline[index])
	return absf(twice) * 0.5


## Returns [param line] with only the corners needed to stay within [param tolerance] of it
## (the Ramer-Douglas-Peucker algorithm). Turns a line drawn by hand into a few handles.
static func simplified(line: PackedVector2Array, tolerance: float) -> PackedVector2Array:
	if line.size() < 3:
		return line
	var last: int = line.size() - 1
	var farthest: int = 0
	var distance: float = tolerance
	for index: int in range(1, last):
		var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(
			line[index], line[0], line[last]
		)
		if line[index].distance_to(nearest) > distance:
			distance = line[index].distance_to(nearest)
			farthest = index
	if farthest == 0:
		return PackedVector2Array([line[0], line[last]])
	var start: PackedVector2Array = simplified(line.slice(0, farthest + 1), tolerance)
	start.remove_at(start.size() - 1)
	return start + simplified(line.slice(farthest), tolerance)


## Like [method simplified], for a closed [param loop].
static func simplified_loop(loop: PackedVector2Array, tolerance: float) -> PackedVector2Array:
	# A loop starts and ends in the same place, so it is simplified in two halves.
	var half: int = loop.size() / 2
	if half < 2:
		return loop
	var first: PackedVector2Array = simplified(loop.slice(0, half + 1), tolerance)
	var second: PackedVector2Array = simplified(loop.slice(half), tolerance)
	second.remove_at(0)
	var corners: PackedVector2Array = first + second
	if corners.size() > 3 and corners[0].distance_to(corners[-1]) < tolerance * 3.0:
		corners.remove_at(corners.size() - 1)
	return corners
