class_name PaintMesh
extends RefCounted
## Colored triangles collected from [SoftBrush] and drawn in one go. Later ones cover
## earlier ones. Some may be textured, see [method use_texture].

## How often a triangle is cut in four to get around a hole inside it.
const MAX_SPLITS: int = 5


## Triangles that follow each other and have the same texture.
class Batch:
	extends RefCounted
	## Null for plain color.
	var texture: Texture2D
	var first_point: int = 0
	var first_index: int = 0
	## How many points it has. Only known in the result of [method PaintMesh.get_batches].
	var point_count: int = 0
	## The batch's part of [member PaintMesh.triangles], counted from its first point.
	var local_triangles: PackedInt32Array = []


var points: PackedVector2Array = []
var tints: PackedColorArray = []
var triangles: PackedInt32Array = []
## Where each point is on the texture. Only textured points are looked up, so this may be
## shorter than [member points].
var uvs: PackedVector2Array = []

## Empty while everything is plain color.
var _batches: Array[Batch] = []


## Draws the triangles added from now on with [param texture], or in plain color for null.
func use_texture(texture: Texture2D) -> void:
	var current: Texture2D = null if _batches.is_empty() else _batches[-1].texture
	if texture == current:
		return
	if _batches.is_empty() and not points.is_empty():
		_batches.append(Batch.new())
	var batch: Batch = Batch.new()
	batch.texture = texture
	batch.first_point = points.size()
	batch.first_index = triangles.size()
	_batches.append(batch)
	uvs.resize(points.size())


## Adds triangles between points that are about to be added, counted from the first of those.
func add_triangles(corners: PackedInt32Array) -> void:
	var first: int = points.size()
	if first == 0:
		triangles.append_array(corners)
		return
	var place: int = triangles.size()
	triangles.resize(place + corners.size())
	for corner: int in corners:
		triangles[place] = first + corner
		place += 1


## Draws the triangles on [param canvas]. [param moved_points] says where each of
## [member points] is now. [param painted_points] says where they were when the part was
## painted, so that an [ArtStyle]'s grit sticks to them; left out, [member points] is used.
func draw(
	canvas: CanvasItem,
	moved_points: PackedVector2Array = points,
	painted_points: PackedVector2Array = points
) -> void:
	if triangles.is_empty():
		return
	var item: RID = canvas.get_canvas_item()
	if _batches.is_empty():
		RenderingServer.canvas_item_add_triangle_array(
			item, triangles, moved_points, tints, painted_points
		)
		return
	for batch: Batch in get_batches():
		var from: int = batch.first_point
		var to: int = from + batch.point_count
		var places: PackedVector2Array = uvs if batch.texture != null else painted_points
		RenderingServer.canvas_item_add_triangle_array(
			item,
			batch.local_triangles,
			moved_points.slice(from, to),
			tints.slice(from, to),
			places.slice(from, to),
			[],
			[],
			batch.texture.get_rid() if batch.texture != null else RID()
		)


## Returns the parts that are drawn one by one, each with a single texture or none. Only call
## it once everything is painted.
func get_batches() -> Array[Batch]:
	var all: Array[Batch] = _batches
	if all.is_empty():
		all = [Batch.new()]
	var filled: Array[Batch] = []
	for index: int in all.size():
		var batch: Batch = all[index]
		var is_last: bool = index == all.size() - 1
		if batch.local_triangles.is_empty():
			var end: int = triangles.size() if is_last else all[index + 1].first_index
			for corner: int in range(batch.first_index, end):
				batch.local_triangles.append(triangles[corner] - batch.first_point)
			var last: int = points.size() if is_last else all[index + 1].first_point
			batch.point_count = last - batch.first_point
		if not batch.local_triangles.is_empty():
			filled.append(batch)
	return filled


## Returns the triangles whose middle passes [param test], a function that takes a point and
## returns whether to keep it.
func filtered(test: Callable) -> PaintMesh:
	var kept: PaintMesh = PaintMesh.new()
	kept.points = points
	kept.tints = tints
	kept.uvs = uvs
	var next: int = 0
	for index: int in range(0, triangles.size(), 3):
		while next < _batches.size() and _batches[next].first_index <= index:
			kept._continue_batch(_batches[next])
			next += 1
		var corners: PackedInt32Array = triangles.slice(index, index + 3)
		if test.call((points[corners[0]] + points[corners[1]] + points[corners[2]]) / 3.0):
			kept.triangles.append_array(corners)
	return kept


func _continue_batch(from: Batch) -> void:
	var batch: Batch = Batch.new()
	batch.texture = from.texture
	batch.first_point = from.first_point
	batch.first_index = triangles.size()
	_batches.append(batch)


## Cuts off what the triangles from [param first_index] on have outside [param area].
func keep_inside(first_index: int, area: PackedVector2Array) -> void:
	_clip(first_index, area, true)


## Cuts [param hole] out of the triangles from [param first_index] on.
func cut_out(first_index: int, hole: PackedVector2Array) -> void:
	_clip(first_index, hole, false)


func _clip(first_index: int, shape: PackedVector2Array, inside: bool) -> void:
	var old: PackedInt32Array = triangles.slice(first_index)
	triangles.resize(first_index)
	var bounds: Rect2 = Rect2(shape[0], Vector2.ZERO)
	for point: Vector2 in shape:
		bounds = bounds.expand(point)
	uvs.resize(points.size())
	for index: int in range(0, old.size(), 3):
		_clip_triangle(old.slice(index, index + 3), shape, bounds, inside, 0)
	uvs.resize(points.size())


func _clip_triangle(
	corners: PackedInt32Array, shape: PackedVector2Array, bounds: Rect2, inside: bool, split: int
) -> void:
	var triangle: PackedVector2Array = []
	for corner: int in corners:
		triangle.append(points[corner])
	var reach: Rect2 = Rect2(triangle[0], Vector2.ZERO).expand(triangle[1]).expand(triangle[2])
	if not bounds.intersects(reach, true):
		if not inside:
			triangles.append_array(corners)
		return
	var within: int = 0
	for point: Vector2 in triangle:
		within += 1 if Geometry2D.is_point_in_polygon(point, shape) else 0
	if within == 3:
		if inside:
			triangles.append_array(corners)
		return
	var pieces: Array[PackedVector2Array] = (
		Geometry2D.intersect_polygons(triangle, shape)
		if inside
		else Geometry2D.clip_polygons(triangle, shape)
	)
	for piece: PackedVector2Array in pieces:
		if Geometry2D.is_polygon_clockwise(piece):
			if split < MAX_SPLITS:
				_split_triangle(corners, shape, bounds, inside, split + 1)
				return
			continue
	for piece: PackedVector2Array in pieces:
		if not Geometry2D.is_polygon_clockwise(piece):
			_add_piece(piece, corners)


## Cuts a triangle in four and clips each. A piece with a hole in it can't be filled, but
## the hole soon crosses the edges of the smaller triangles.
func _split_triangle(
	corners: PackedInt32Array, shape: PackedVector2Array, bounds: Rect2, inside: bool, split: int
) -> void:
	var middles: PackedInt32Array = []
	for index: int in 3:
		var a: int = corners[index]
		var b: int = corners[(index + 1) % 3]
		middles.append(points.size())
		points.append((points[a] + points[b]) * 0.5)
		tints.append(tints[a].lerp(tints[b], 0.5))
		uvs.append((uvs[a] + uvs[b]) * 0.5)
	for smaller: PackedInt32Array in [
		PackedInt32Array([corners[0], middles[0], middles[2]]),
		PackedInt32Array([middles[0], corners[1], middles[1]]),
		PackedInt32Array([middles[2], middles[1], corners[2]]),
		middles,
	]:
		_clip_triangle(smaller, shape, bounds, inside, split)


## Adds [param piece] of the triangle [param corners], colored and textured as it was there.
func _add_piece(piece: PackedVector2Array, corners: PackedInt32Array) -> void:
	var origin: Vector2 = points[corners[0]]
	var right: Vector2 = points[corners[1]] - origin
	var down: Vector2 = points[corners[2]] - origin
	var area: float = right.cross(down)
	var filled: PackedInt32Array = Geometry2D.triangulate_polygon(piece)
	if absf(area) < 0.000001 or filled.is_empty():
		return
	var first: int = points.size()
	for point: Vector2 in piece:
		var b: float = (point - origin).cross(down) / area
		var c: float = right.cross(point - origin) / area
		var a: float = 1.0 - b - c
		points.append(point)
		tints.append(tints[corners[0]] * a + tints[corners[1]] * b + tints[corners[2]] * c)
		uvs.append(uvs[corners[0]] * a + uvs[corners[1]] * b + uvs[corners[2]] * c)
	for index: int in filled:
		triangles.append(first + index)
