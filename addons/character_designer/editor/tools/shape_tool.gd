@tool
extends RefCounted
## Reshapes parts by hand: pushes their outline around like clay, replaces it with a newly
## drawn one, or adds to it and cuts from it. What is painted on a part moves along.
##
## The functions return changes for [EditHistory]. All points are in the part's own space.

const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)
## Corners kept in a joined or cut outline stray at most this far from it, in pixels.
const TOLERANCE: float = 0.25


## Moves the points of [param part] near [param center] by [param step]: all the way in the
## middle of the brush and less toward [param radius]. What is painted there goes along.
static func pushed(part: FilledPart, center: Vector2, radius: float, step: Vector2) -> Array[Array]:
	if part is ClothPart:
		var cloth: ClothPart = part as ClothPart
		var grid: PackedVector2Array = _reshape_of(cloth)
		for index: int in grid.size():
			var place: Vector2 = cloth.straight_point_at(_reshape_share(index)) + grid[index]
			grid[index] += step * _push_at(place, center, radius)
		return [[cloth, &"reshape", grid]]
	var changes: Array[Array] = []
	if part is ShapePart:
		changes.append([part, &"points", _moved((part as ShapePart).points, center, radius, step)])
	for detail: PartDetail in part.details:
		if detail == null:
			continue
		if not detail.points.is_empty():
			changes.append([detail, &"points", _moved(detail.points, center, radius, step)])
		if not detail.erased.is_empty():
			var holes: Array[PackedVector2Array] = []
			for hole: PackedVector2Array in detail.erased:
				holes.append(_moved(hole, center, radius, step))
			changes.append([detail, &"erased", holes])
	return changes


## Returns the corners of [param shape] with one more where its outline passes nearest to
## [param at], unless there already is one close by, so that every stretch can be pushed.
static func with_corner_near(shape: ShapePart, at: Vector2, radius: float) -> PackedVector2Array:
	var corners: PackedVector2Array = shape.points
	var curve: PackedVector2Array = PartSurface.outline_of(shape)
	var nearest: int = -1
	var distance: float = radius
	for index: int in curve.size():
		if curve[index].distance_to(at) < distance:
			distance = curve[index].distance_to(at)
			nearest = index
	var spot: Vector2 = curve[nearest] if nearest >= 0 else at
	var after: int = nearest / (shape.smoothing + 1)
	if shape.smoothing == 0 or nearest < 0:
		# Straight edges have no points between their corners.
		for index: int in corners.size():
			var on_edge: Vector2 = Geometry2D.get_closest_point_to_segment(
				at, corners[index], corners[(index + 1) % corners.size()]
			)
			if on_edge.distance_to(at) < distance:
				distance = on_edge.distance_to(at)
				spot = on_edge
				after = index
				nearest = index
	if nearest < 0:
		return corners
	for corner: Vector2 in corners:
		if corner.distance_to(spot) < radius * 0.5:
			return corners
	var more: PackedVector2Array = corners.duplicate()
	more.insert(after + 1, spot)
	return more


## Gives [param part] the outline [param loop]. Cloth is stretched to fill it.
static func redrawn(part: FilledPart, loop: PackedVector2Array) -> Array[Array]:
	if part is ClothPart:
		return _fitted(part as ClothPart, loop)
	return [[part, &"points", _rounded(loop)], [part, &"smoothing", 1]]


## Adds the area of [param loop] to [param shape], or cuts it away. Returns no changes if
## that would leave nothing, or if the loop doesn't touch the shape.
static func joined(shape: ShapePart, loop: PackedVector2Array, cutting: bool) -> Array[Array]:
	var outline: PackedVector2Array = PartSurface.outline_of(shape)
	var drawn: PackedVector2Array = ShapeSmoothing.smooth_closed(loop, 1)
	if Geometry2D.intersect_polygons(outline, drawn).is_empty():
		return []
	var pieces: Array[PackedVector2Array] = (
		Geometry2D.clip_polygons(outline, drawn)
		if cutting
		else Geometry2D.merge_polygons(outline, drawn)
	)
	var biggest: PackedVector2Array = []
	for piece: PackedVector2Array in pieces:
		if Geometry2D.is_polygon_clockwise(piece):
			if cutting:
				return []
			continue
		if PartSurface.area_of(piece) > PartSurface.area_of(biggest):
			biggest = piece
	if biggest.size() < 3:
		return []
	var corners: PackedVector2Array = PartSurface.simplified_loop(biggest, TOLERANCE)
	return [[shape, &"points", _rounded(corners)], [shape, &"smoothing", 0]]


static func _push_at(point: Vector2, center: Vector2, radius: float) -> float:
	return smoothstep(0.0, 1.0, 1.0 - point.distance_to(center) / maxf(radius, 0.01))


static func _moved(
	points: PackedVector2Array, center: Vector2, radius: float, step: Vector2
) -> PackedVector2Array:
	var moved: PackedVector2Array = points.duplicate()
	for index: int in moved.size():
		moved[index] += step * _push_at(moved[index], center, radius)
	return moved


static func _rounded(points: PackedVector2Array) -> PackedVector2Array:
	var rounded: PackedVector2Array = []
	for point: Vector2 in points:
		rounded.append(point.snappedf(0.01))
	return rounded


## Returns the spots of [member ClothPart.reshape], none of them moved if it was empty.
static func _reshape_of(cloth: ClothPart) -> PackedVector2Array:
	var count: int = ClothPart.RESHAPE_GRID.x * ClothPart.RESHAPE_GRID.y
	if cloth.reshape.size() == count:
		return cloth.reshape.duplicate()
	var grid: PackedVector2Array = []
	grid.resize(count)
	return grid


static func _reshape_share(index: int) -> Vector2:
	var grid: Vector2i = ClothPart.RESHAPE_GRID
	return Vector2(index % grid.x, index / grid.x) / Vector2(grid - Vector2i.ONE)


## Spreads the rows of [param cloth] over [param loop], from the side it is pinned at to the
## far end, each as wide as the loop is there.
static func _fitted(cloth: ClothPart, loop: PackedVector2Array) -> Array[Array]:
	var middle: Vector2 = (cloth.pin_start + cloth.pin_end) * 0.5
	var down: Vector2 = cloth.hang_direction.normalized()
	var across: Vector2 = cloth.pin_end - cloth.pin_start
	if down == Vector2.ZERO:
		down = Vector2.DOWN
	if absf(across.normalized().cross(down)) < 0.05:
		return []
	# In this space the pinned edge is level and the cloth hangs straight down.
	var hung: Transform2D = Transform2D(across.normalized(), down, middle)
	var drawn: PackedVector2Array = hung.affine_inverse() * loop
	var bounds: Rect2 = PartSurface.bounds_of(drawn)
	var rows: int = ClothPart.RESHAPE_GRID.y
	var grid: PackedVector2Array = []
	for row: int in rows:
		# The very ends may be a single point, which has no width.
		var share: float = clampf(float(row) / (rows - 1), 0.03, 0.97)
		var y: float = bounds.position.y + bounds.size.y * share
		var sides: Vector2 = PartSurface.span_at(drawn, y)
		for column: int in ClothPart.RESHAPE_GRID.x:
			var spot: Vector2 = _reshape_share(grid.size())
			var x: float = lerpf(sides.x, sides.y, float(column) / (ClothPart.RESHAPE_GRID.x - 1))
			var edge: float = bounds.position.y + bounds.size.y * spot.y
			grid.append(hung * Vector2(x, edge) - cloth.straight_point_at(spot))
	return [[cloth, &"reshape", _rounded(grid)]]
