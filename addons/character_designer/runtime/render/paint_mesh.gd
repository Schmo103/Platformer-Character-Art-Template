class_name PaintMesh
extends RefCounted
## Colored triangles collected from [SoftBrush] and drawn in one go. Later ones cover
## earlier ones.

var points: PackedVector2Array = []
var tints: PackedColorArray = []
var triangles: PackedInt32Array = []


## Draws the triangles on [param canvas]. [param moved_points] says where each of
## [member points] is now. [param painted_points] says where they were when the part was
## painted, so that an [ArtStyle]'s grit sticks to them; left out, [member points] is used.
func draw(
	canvas: CanvasItem,
	moved_points: PackedVector2Array = points,
	painted_points: PackedVector2Array = points
) -> void:
	if not triangles.is_empty():
		RenderingServer.canvas_item_add_triangle_array(
			canvas.get_canvas_item(), triangles, moved_points, tints, painted_points
		)


## Returns the triangles whose middle passes [param test], a function that takes a point and
## returns whether to keep it.
func filtered(test: Callable) -> PaintMesh:
	var kept: PaintMesh = PaintMesh.new()
	kept.points = points
	kept.tints = tints
	for index: int in range(0, triangles.size(), 3):
		var corners: PackedInt32Array = triangles.slice(index, index + 3)
		if test.call((points[corners[0]] + points[corners[1]] + points[corners[2]]) / 3.0):
			kept.triangles.append_array(corners)
	return kept
