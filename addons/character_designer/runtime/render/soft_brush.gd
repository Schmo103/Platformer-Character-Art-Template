class_name SoftBrush
extends RefCounted
## Paints filled areas and strokes of changing width with soft, smooth edges onto a
## [PaintMesh]. Godot's own polygons have jagged edges and its lines have one width.

## How far edges fade out, in screen pixels.
const FEATHER: float = 1.0
## How much a corner may lengthen the edge around it before it is cut short.
const MAX_MITER: float = 2.0

## The result of [method _edge_triangles] for every number of points it was asked for.
static var _known_edges: Dictionary[int, PackedInt32Array] = {}


## Fills [param area] with one color per point, or one color for all of it. Its edges fade
## out over [param feather] pixels. Returns false, having painted nothing, if the area can't
## be filled because its outline crosses itself.
static func fill(
	mesh: PaintMesh, area: PackedVector2Array, colors: PackedColorArray, feather: float
) -> bool:
	var inside: PackedInt32Array = Geometry2D.triangulate_polygon(area)
	if inside.is_empty():
		return false
	var count: int = area.size()
	var faded_edge: PackedVector2Array = outward_normals(area)
	for index: int in count:
		faded_edge[index] = area[index] + faded_edge[index] * feather
	inside.append_array(_edge_triangles(count))
	mesh.add_triangles(inside)
	mesh.points.append_array(area)
	mesh.points.append_array(faded_edge)
	mesh.tints.append_array(_tints_of(colors, count))
	mesh.tints.append_array(_tints_of(_see_through(colors), count))
	return true


## Returns one color for each of [param count] points. The last of [param colors] is used for
## all points that have none.
static func _tints_of(colors: PackedColorArray, count: int) -> PackedColorArray:
	var given: int = colors.size()
	if given >= count:
		return colors.slice(0, count)
	var tints: PackedColorArray = []
	tints.resize(count)
	tints.fill(colors[-1])
	for index: int in given:
		tints[index] = colors[index]
	return tints


static func _see_through(colors: PackedColorArray) -> PackedColorArray:
	var clear: PackedColorArray = colors.duplicate()
	for index: int in clear.size():
		clear[index].a = 0.0
	return clear


## Returns the triangles between an outline of [param count] points and its faded edge, whose
## points come right after it. They are the same for every outline with as many points, so
## they are only worked out once.
static func _edge_triangles(count: int) -> PackedInt32Array:
	if not _known_edges.has(count):
		var edge: PackedInt32Array = []
		var here: int = count - 1
		for next: int in count:
			edge.append_array([here, next, count + here, next, count + next, count + here])
			here = next
		_known_edges[count] = edge
	return _known_edges[count]


## Adds a stroke along [param line], [param widths] wide at each point. A [param closed]
## stroke joins its last point to its first.
static func stroke(
	mesh: PaintMesh,
	line: PackedVector2Array,
	widths: PackedFloat32Array,
	color: Color,
	feather: float,
	closed: bool = false
) -> void:
	var count: int = line.size()
	if count < 2:
		return
	var clear: Color = Color(color, 0.0)
	var normals: PackedVector2Array = line_normals(line, closed)
	var first: int = mesh.points.size()
	for index: int in count:
		var at: Vector2 = line[index]
		var half: float = widths[index] * 0.5
		# A stroke thinner than its soft edge fades instead of getting narrower.
		var ink: Color = color if half >= feather else clear.lerp(color, half / feather)
		var core: Vector2 = normals[index] * maxf(half - feather * 0.5, 0.0)
		var edge: Vector2 = normals[index] * (maxf(half, feather * 0.5) + feather * 0.5)
		mesh.points.append_array([at - edge, at - core, at + core, at + edge])
		mesh.tints.append_array([clear, ink, ink, clear])
	for index: int in count if closed else count - 1:
		var a: int = first + index * 4
		var b: int = first + (index + 1) % count * 4
		mesh.triangles.append_array(
			[
				a,
				a + 1,
				b,
				a + 1,
				b + 1,
				b,
				a + 1,
				a + 2,
				b + 1,
				a + 2,
				b + 2,
				b + 1,
				a + 2,
				a + 3,
				b + 2,
				a + 3,
				b + 3,
				b + 2
			]
		)


## Adds a textured stroke along [param line], [param widths] wide at each point. The top of
## [param mesh]'s texture runs along one side of the stroke and the bottom along the other,
## and it repeats every [param repeat] pixels. [param pressures], from 0 to 1, says how much
## of the texture shows at each point.
static func ribbon(
	mesh: PaintMesh,
	line: PackedVector2Array,
	widths: PackedFloat32Array,
	pressures: PackedFloat32Array,
	color: Color,
	repeat: float
) -> void:
	var count: int = line.size()
	if count < 2:
		return
	var normals: PackedVector2Array = line_normals(line, false)
	var first: int = mesh.points.size()
	# Strokes start at different places on the texture, so that no two look the same.
	var along: float = fposmod(line[0].x * 0.731 + line[0].y * 0.417, 1.0)
	for index: int in count:
		if index > 0:
			along += line[index].distance_to(line[index - 1]) / maxf(repeat, 0.01)
		var side: Vector2 = normals[index] * widths[index] * 0.5
		var ink: Color = Color(color, color.a * pressures[index])
		mesh.points.append_array([line[index] - side, line[index] + side])
		mesh.tints.append_array([ink, ink])
		mesh.uvs.append_array([Vector2(along, 0.0), Vector2(along, 1.0)])
	for a: int in range(first, first + (count - 1) * 2, 2):
		mesh.triangles.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])


## Fills [param area] with [param mesh]'s texture, repeated every [param repeat] pixels and
## turned by [param angle]. The area is cut into cells [param cell] pixels wide, so that the
## texture bends evenly when the part does.
static func pattern(
	mesh: PaintMesh,
	area: PackedVector2Array,
	color: Color,
	repeat: float,
	angle: float,
	cell: float
) -> void:
	var bounds: Rect2 = Rect2(area[0], Vector2.ZERO)
	for point: Vector2 in area:
		bounds = bounds.expand(point)
	var cells: Vector2i = Vector2i((bounds.size / cell).ceil()).max(Vector2i.ONE)
	var step: Vector2 = bounds.size / Vector2(cells)
	var to_texture: Transform2D = Transform2D(-angle, Vector2.ZERO).scaled(
		Vector2.ONE / maxf(repeat, 0.01)
	)
	for index: int in cells.x * cells.y:
		var corner: Vector2 = bounds.position + step * Vector2(index % cells.x, index / cells.x)
		var square: PackedVector2Array = [
			corner, corner + Vector2(step.x, 0.0), corner + step, corner + Vector2(0.0, step.y)
		]
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(area, square):
			var first: int = mesh.points.size()
			for triangle: int in Geometry2D.triangulate_polygon(piece):
				mesh.triangles.append(first + triangle)
			mesh.points.append_array(piece)
			mesh.uvs.append_array(to_texture * piece)
			for point: int in piece.size():
				mesh.tints.append(color)


## Returns how far edges fade out in the space of [param canvas], so that they look equally
## sharp on a small and a large character.
static func feather_on(canvas: CanvasItem) -> float:
	var size: Vector2 = canvas.get_global_transform_with_canvas().get_scale().abs()
	return FEATHER / maxf(minf(size.x, size.y), 0.1)


## Returns the direction out of the closed [param area] at each point, longer at corners so
## that an edge pushed along it keeps its thickness.
static func outward_normals(area: PackedVector2Array) -> PackedVector2Array:
	var normals: PackedVector2Array = line_normals(area, true)
	if Geometry2D.is_polygon_clockwise(area):
		return Transform2D(Vector2.LEFT, Vector2.UP, Vector2.ZERO) * normals
	return normals


## Returns the sideways direction of [param line] at each point, longer at corners.
static func line_normals(line: PackedVector2Array, closed: bool) -> PackedVector2Array:
	var count: int = line.size()
	var sides: PackedVector2Array = []
	sides.resize(count)
	var side: Vector2 = Vector2.UP
	for index: int in count - 1:
		var along: Vector2 = line[index + 1] - line[index]
		if along.length_squared() > 0.000001:
			side = along.normalized().orthogonal()
		sides[index] = side
	if closed and count > 0:
		var along: Vector2 = line[0] - line[-1]
		if along.length_squared() > 0.000001:
			side = along.normalized().orthogonal()
	if count > 0:
		sides[-1] = side
	var normals: PackedVector2Array = []
	normals.resize(count)
	var before: Vector2 = side if closed or count == 0 else sides[0]
	for index: int in count:
		side = sides[index]
		var middle: Vector2 = (before + side).normalized()
		if middle == Vector2.ZERO:
			middle = side
		normals[index] = middle * minf(1.0 / maxf(middle.dot(side), 0.001), MAX_MITER)
		before = side
	return normals


## Returns a stroke's width at each point of [param line]: [param width], growing from
## nothing over the first [param taper_start] of its length and thinning out over the last
## [param taper_end].
static func tapered_widths(
	line: PackedVector2Array, width: float, taper_start: float, taper_end: float
) -> PackedFloat32Array:
	var travelled: PackedFloat32Array = [0.0]
	for index: int in range(1, line.size()):
		travelled.append(travelled[index - 1] + line[index].distance_to(line[index - 1]))
	var total: float = maxf(travelled[-1], 0.001)
	var widths: PackedFloat32Array = []
	for distance: float in travelled:
		var along: float = distance / total
		var grown: float = 1.0 if taper_start <= 0.0 else minf(along / taper_start, 1.0)
		var left: float = 1.0 if taper_end <= 0.0 else minf((1.0 - along) / taper_end, 1.0)
		widths.append(width * sin(minf(grown, left) * PI * 0.5))
	return widths


## Cuts [param line] into dashes [param length] long with gaps of the same length.
static func dashes(line: PackedVector2Array, length: float) -> Array[PackedVector2Array]:
	var cut: Array[PackedVector2Array] = []
	var dash: PackedVector2Array = [line[0]]
	var drawing: bool = true
	var left: float = length
	for index: int in range(1, line.size()):
		var from: Vector2 = line[index - 1]
		while from.distance_to(line[index]) > left:
			from = from.move_toward(line[index], left)
			left = length
			if drawing:
				dash.append(from)
				cut.append(dash)
			dash = [from]
			drawing = not drawing
		left -= from.distance_to(line[index])
		if drawing:
			dash.append(line[index])
	if drawing and dash.size() > 1:
		cut.append(dash)
	return cut
