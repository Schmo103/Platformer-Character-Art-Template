class_name SheetPoints
extends RefCounted
## Spots on a sheet of cloth that move along with it. Where they are on the sheet is worked
## out once, so that placing them every frame is quick.

## The point of the cloth above and to the left of each spot.
var _corners: PackedInt32Array = []
## How far each spot is from there to the next column and row, from 0 to 1.
var _within: PackedVector2Array = []
var _columns: int


## [param shares] is where the spots are across and down the sheet, from 0 to 1. The cloth
## has [param columns] points in each of its [param rows].
func _init(shares: PackedVector2Array, columns: int, rows: int) -> void:
	_columns = columns
	for share: Vector2 in shares:
		var across: float = clampf(share.x, 0.0, 1.0) * (columns - 1)
		var down: float = clampf(share.y, 0.0, 1.0) * (rows - 1)
		var column: int = mini(int(across), columns - 2)
		var row: int = mini(int(down), rows - 2)
		_corners.append(row * columns + column)
		_within.append(Vector2(across - column, down - row))


## Returns four numbers for each spot, from which sheet_points.gdshaderinc places it just as
## [method placed] does.
func for_shader() -> PackedFloat32Array:
	var numbers: PackedFloat32Array = []
	for index: int in _corners.size():
		numbers.append_array([_corners[index], _within[index].x, _within[index].y, 0.0])
	return numbers


## Returns where the spots are on the cloth whose points are [param grid], row by row.
func placed(grid: PackedVector2Array) -> PackedVector2Array:
	var spots: PackedVector2Array = []
	spots.resize(_corners.size())
	for index: int in _corners.size():
		var corner: int = _corners[index]
		var within: Vector2 = _within[index]
		var upper: Vector2 = grid[corner].lerp(grid[corner + 1], within.x)
		corner += _columns
		spots[index] = upper.lerp(grid[corner].lerp(grid[corner + 1], within.x), within.y)
	return spots
