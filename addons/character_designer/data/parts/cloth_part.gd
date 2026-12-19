@tool
class_name ClothPart
extends FilledPart
## A sheet of cloth that hangs from a bone and moves with physics: capes, cloaks,
## skirts, coat tails, banners.
##
## The cloth is pinned along a line from [member pin_start] to [member pin_end] and hangs
## [member length] pixels in [member hang_direction]. It is simulated as one connected
## sheet and drawn as one smooth shape, so it never splits into pieces.
## Its two side edges are kept on their own side of the bones in [member collide_with],
## so a cape stays behind the legs and a skirt wraps around them instead of passing
## through.

@export_group("Shape")
## One end of the pinned edge, in the bone's space.
@export var pin_start: Vector2 = Vector2(-4, -20):
	set(value):
		pin_start = value
		emit_changed()

## The other end of the pinned edge, in the bone's space.
@export var pin_end: Vector2 = Vector2(2, -20):
	set(value):
		pin_end = value
		emit_changed()

## Which way the cloth hangs at rest, in the bone's space. (0, 1) is straight down the
## bone; a little negative x lets a cape fall behind the back.
@export var hang_direction: Vector2 = Vector2(-0.2, 1.0):
	set(value):
		hang_direction = value
		emit_changed()

## How far the cloth hangs, in pixels.
@export_range(1.0, 500.0, 0.5, "suffix:px") var length: float = 40.0:
	set(value):
		length = value
		emit_changed()

## Width of the bottom edge compared to the pinned edge. Above 1 flares out like a skirt.
@export_range(0.1, 6.0, 0.05) var hem_width: float = 1.6:
	set(value):
		hem_width = value
		emit_changed()

## Points across the cloth. More gives softer folds.
@export_range(2, 12) var columns: int = 4:
	set(value):
		columns = value
		emit_changed()

## Points down the cloth. More gives smoother swinging.
@export_range(2, 24) var rows: int = 8:
	set(value):
		rows = value
		emit_changed()

## Draws soft fold lines down the cloth.
@export var folds: bool = true:
	set(value):
		folds = value
		emit_changed()

@export_group("Motion")
## Pull of gravity, in character pixels per second squared.
@export_range(0.0, 5000.0, 1.0, "suffix:px/s²") var gravity: float = 900.0:
	set(value):
		gravity = value
		emit_changed()

## How much the cloth feels the character's movement, from 0 (moves as if glued on) to
## 1 (full real-world inertia). Platformer characters move and fall much faster than
## real people, so a little under half looks natural.
@export_range(0.0, 1.0, 0.01) var inertia: float = 0.4:
	set(value):
		inertia = value
		emit_changed()

## Share of speed lost per 1/60 of a second, from 0 (floaty silk) to 1 (no swing).
@export_range(0.0, 1.0, 0.005) var drag: float = 0.05:
	set(value):
		drag = value
		emit_changed()

## How strongly the cloth returns to its rest shape, from 0 (limp) to 1 (rigid).
## Thin capes want almost none; stiff skirts and coats a little.
@export_range(0.0, 1.0, 0.005) var stiffness: float = 0.01:
	set(value):
		stiffness = value
		emit_changed()

## How much the cloth may stretch, from 0 (not at all) to 0.5.
@export_range(0.0, 0.5, 0.01) var stretch: float = 0.02:
	set(value):
		stretch = value
		emit_changed()

## If the pinned edge moves this far in one frame, in world pixels, the cloth snaps into
## place instead of flying after it.
@export_range(10.0, 2000.0, 1.0, "suffix:px") var snap_distance: float = 300.0:
	set(value):
		snap_distance = value
		emit_changed()

@export_group("Collision")
## Bones the cloth's side edges must not pass through. Each bone is treated as a rounded
## stick as thick as the shapes drawn on it.
@export var collide_with: Array[StringName] = []:
	set(value):
		collide_with = value
		emit_changed()

## Extra gap kept between the cloth and the bones, in pixels.
@export_range(0.0, 10.0, 0.1, "suffix:px") var collision_margin: float = 1.0:
	set(value):
		collision_margin = value
		emit_changed()

## Keeps the cloth above the ground under the feet while standing.
@export var collide_with_ground: bool = true:
	set(value):
		collide_with_ground = value
		emit_changed()


## Returns the cloth's rest shape in the bone's space, row by row from the pinned edge,
## [member columns] points per row.
func get_rest_grid() -> PackedVector2Array:
	var grid: PackedVector2Array = []
	var down: Vector2 = (
		hang_direction.normalized() if hang_direction != Vector2.ZERO else Vector2.DOWN
	)
	var middle: Vector2 = (pin_start + pin_end) * 0.5
	for row: int in rows:
		var along: float = float(row) / (rows - 1)
		var spread: float = lerpf(1.0, hem_width, along)
		for column: int in columns:
			var top: Vector2 = pin_start.lerp(pin_end, float(column) / (columns - 1))
			grid.append(middle + (top - middle) * spread + down * length * along)
	return grid
