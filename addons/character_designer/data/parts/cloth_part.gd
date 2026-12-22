@tool
class_name ClothPart
extends FilledPart
## A sheet of cloth that hangs from a bone and moves with physics: capes, cloaks,
## skirts, coat tails, banners.
##
## The cloth is pinned along a line from [member pin_start] to [member pin_end] and hangs
## [member length] pixels in [member hang_direction]. Each column of the sheet swings like
## a rope, the way a scarf does, while the columns stay loosely joined, so it is drawn as
## one smooth shape that can fold and flutter.
## Columns are kept on their own side of the bones in [member collide_with], so a cape
## stays behind the legs and a skirt wraps around them instead of passing through.
## With [member front_share] above 0 the cloth wraps around the body: the part nearest
## [member pin_start] is drawn over the body and the rest behind it.

## Spots across and down the sheet that [member reshape] moves.
const RESHAPE_GRID: Vector2i = Vector2i(5, 8)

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

## Width of the last fitted row compared to the pinned edge, for a garment that is taken in
## at the waist and flares below it. 0 keeps the sides straight from the pinned edge to the
## hem. Needs [member fitted_rows] above 1.
@export_range(0.0, 3.0, 0.05) var waist_width: float = 0.0:
	set(value):
		waist_width = value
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

## Rows, from the pinned edge down, that stay fitted to the bone and do not swing. Use
## it for the fitted top of a garment, such as a coat's bodice above a swinging skirt.
@export_range(1, 23) var fitted_rows: int = 1:
	set(value):
		fitted_rows = value
		emit_changed()

## The line the bottom edge is cut along, from the [member pin_start] side to the other,
## in shares of the sheet like [member PartDetail.points]: (0.5, 0.9) is the middle, a tenth
## short of the full length. Use it for worn, pointed or rounded hems. Empty is straight.
@export var hem_cut: PackedVector2Array = []:
	set(value):
		hem_cut = value
		emit_changed()

## How far spots of the cloth are pushed from where the settings above put them, in pixels:
## [constant RESHAPE_GRID] spots spread over the sheet, row by row from the pinned edge.
## The designer's Push and New outline tools set it. Empty leaves the cloth as it is.
@export var reshape: PackedVector2Array = []:
	set(value):
		reshape = value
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
## 1 (full real-world inertia, like a scarf). Lower it for heavy or tight clothing.
@export_range(0.0, 1.0, 0.01) var inertia: float = 0.9:
	set(value):
		inertia = value
		emit_changed()

## Share of speed lost per 1/60 of a second, from 0 (floaty silk) to 1 (no swing).
@export_range(0.0, 1.0, 0.005) var drag: float = 0.08:
	set(value):
		drag = value
		emit_changed()

## How strongly the cloth returns to its rest shape, from 0 (limp) to 1 (rigid).
## Thin capes want almost none; stiff skirts and coats a little.
@export_range(0.0, 1.0, 0.005) var stiffness: float = 0.02:
	set(value):
		stiffness = value
		emit_changed()

## Largest bend between two rows of the cloth away from its rest shape. Low values keep
## the cloth in soft curves; high values let it whip and crumple.
@export_range(0.0, 180.0, 0.5, "radians_as_degrees") var max_bend: float = deg_to_rad(70.0):
	set(value):
		max_bend = value
		emit_changed()

## If the pinned edge moves this far in one frame, in world pixels, the cloth snaps into
## place instead of flying after it.
@export_range(10.0, 2000.0, 1.0, "suffix:px") var snap_distance: float = 300.0:
	set(value):
		snap_distance = value
		emit_changed()

@export_group("Layering")
## Share of the cloth's width, counted from [member pin_start], drawn over the body at
## [member front_z_index]. The rest is drawn at the part's own z index. Above 0 lets a
## cloak wrap over the shoulders and hang down the chest, or a skirt or sash go around
## the waist.
@export_range(0.0, 1.0, 0.05) var front_share: float = 0.0:
	set(value):
		front_share = value
		emit_changed()

## Draw order of the part drawn over the body. Above the torso, and below the front arm
## so the arm can swing over it.
@export_range(-100, 100) var front_z_index: int = 2:
	set(value):
		front_z_index = value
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

## For capes: limbs push the cloth back but never forward, so a raised leg does not drag it
## around to the front.
@export var stays_behind: bool = false:
	set(value):
		stays_behind = value
		emit_changed()

## Limbs that come out in front of this cloth while they are raised, like
## [code]upper_arm_front[/code] from under a mantle.
@export var lets_out: Array[StringName] = []:
	set(value):
		lets_out = value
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
	for row: int in rows:
		for column: int in columns:
			grid.append(point_at(Vector2(float(column) / (columns - 1), float(row) / (rows - 1))))
	return grid


## Returns where the [param share] of the sheet is with the cloth at rest, in the bone's
## space: the opposite of [method share_at].
func point_at(share: Vector2) -> Vector2:
	return straight_point_at(share) + _pushed_at(share)


## Like [method point_at], but without [member reshape].
func straight_point_at(share: Vector2) -> Vector2:
	var middle: Vector2 = (pin_start + pin_end) * 0.5
	var top: Vector2 = pin_start.lerp(pin_end, share.x)
	return middle + (top - middle) * _width_at(share.y) + _get_down() * length * share.y


## Returns the share of the sheet at [param point], in the bone's space, with the cloth at
## rest: the opposite of looking a share up on the sheet. See [member PartDetail.points].
func share_at(point: Vector2) -> Vector2:
	var share: Vector2 = _straight_share_at(point)
	if reshape.size() == RESHAPE_GRID.x * RESHAPE_GRID.y:
		# Every round takes the push at the last guess away, which closes in on the spot.
		for step: int in 12:
			share = _straight_share_at(point - _pushed_at(share)).lerp(share, 0.3)
	return share


func _straight_share_at(point: Vector2) -> Vector2:
	var pinned: Vector2 = pin_end - pin_start
	var down: Vector2 = _get_down() * length
	var from_middle: Vector2 = point - (pin_start + pin_end) * 0.5
	var area: float = pinned.cross(down)
	if is_zero_approx(area):
		return Vector2.ZERO
	var along: float = from_middle.cross(pinned) / -area
	var across: float = from_middle.cross(down) / area
	return Vector2(0.5 + across / _width_at(clampf(along, 0.0, 1.0)), along)


## Returns how far [member reshape] pushes the [param share] of the sheet.
func _pushed_at(share: Vector2) -> Vector2:
	if reshape.size() != RESHAPE_GRID.x * RESHAPE_GRID.y:
		return Vector2.ZERO
	var last: Vector2i = RESHAPE_GRID - Vector2i.ONE
	var at: Vector2 = share.clampf(0.0, 1.0) * Vector2(last)
	var corner: Vector2i = Vector2i(at).min(last - Vector2i.ONE)
	var part: Vector2 = at - Vector2(corner)
	var index: int = corner.y * RESHAPE_GRID.x + corner.x
	var below: int = index + RESHAPE_GRID.x
	var upper: Vector2 = reshape[index].lerp(reshape[index + 1], part.x)
	return upper.lerp(reshape[below].lerp(reshape[below + 1], part.x), part.y)


func _get_down() -> Vector2:
	return hang_direction.normalized() if hang_direction != Vector2.ZERO else Vector2.DOWN


## Returns the width [param along] the length of the cloth, from 0 at the pinned edge to 1
## at the hem, compared to the pinned edge.
func _width_at(along: float) -> float:
	var waist: float = float(fitted_rows - 1) / (rows - 1)
	if waist_width <= 0.0 or waist <= 0.0 or waist >= 1.0:
		return lerpf(1.0, hem_width, along)
	if along < waist:
		return lerpf(1.0, waist_width, along / waist)
	return lerpf(waist_width, hem_width, (along - waist) / (1.0 - waist))


## Returns the column where the cloth passes from over the body to behind it: columns
## up to it are drawn in front, columns from it on behind. Returns 0 if the whole cloth
## is behind, and [code]columns - 1[/code] if it is all in front.
func get_wrap_column() -> int:
	if front_share <= 0.0:
		return 0
	return clampi(roundi(front_share * (columns - 1)), 1, columns - 1)
