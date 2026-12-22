@tool
extends RefCounted
## Ready-made sets of ink marks that fit themselves to any part: folds down a coat, creases
## around an elbow, straps around a bracer. Each use with another seed gives a new variation.

const InkBrushes: GDScript = preload("res://addons/character_designer/editor/tools/ink_brushes.gd")
const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)
const FOLDS: StringName = &"folds"
const CREASES: StringName = &"creases"
const WRAPS: StringName = &"wraps"
const STRANDS: StringName = &"strands"
const HEM: StringName = &"hem"
const EDGE_GLINT: StringName = &"edge_glint"
const MAIL: StringName = &"mail"
const WEAR: StringName = &"wear"
const PATCH: StringName = &"patch"
const LABELS: Dictionary[StringName, Array] = {
	FOLDS: ["Folds", "Heavy folds running down the part. For coats, capes and loose sleeves."],
	CREASES: ["Creases", "Wrinkles around the joint. For sleeves, trousers and boots."],
	WRAPS: ["Wraps", "Bands wound around the part. For bracers, bandages and grips."],
	STRANDS: ["Strands", "Long dark and light strands. For hair, beards and fur."],
	HEM: ["Hem trim", "A trim and stitches along the bottom edge."],
	EDGE_GLINT: ["Edge glint", "Light along the lit edge. For blades, plate and buckles."],
	MAIL: ["Chain mail", "Rows of small rings."],
	WEAR: ["Wear", "A few scratches and nicks."],
	PATCH: ["Sewn patch", "One patch in a random spot."],
}
## Put before a mark's name to tell which stamp made it, so the stamp can replace it.
const NAME_FORMAT: String = "%s: %s"


## Returns [param part]'s details with the marks of [param stamp] put in. Marks the same
## stamp left before are replaced; everything else stays. [param size] is the width of the
## lines in pixels.
static func stamped(
	part: FilledPart, stamp: StringName, stamp_seed: int, size: float, slot: StringName = &""
) -> Array[PartDetail]:
	var title: String = LABELS[stamp][0]
	var details: Array[PartDetail] = []
	for detail: PartDetail in part.details:
		if detail != null and not detail.resource_name.begins_with(title + ":"):
			details.append(detail)
	for mark: PartDetail in _marks(part, stamp, stamp_seed, size, slot):
		mark.resource_name = NAME_FORMAT % [title, mark.resource_name]
		details.append(mark)
	return details


static func _marks(
	part: FilledPart, stamp: StringName, stamp_seed: int, size: float, slot: StringName
) -> Array[PartDetail]:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = stamp_seed
	var marks: Array[PartDetail] = []
	match stamp:
		FOLDS:
			marks = _folds(part, random, size, slot)
		CREASES:
			marks = _creases(part, random, size, slot)
		WRAPS:
			marks = _wraps(part, random, size, slot)
		STRANDS:
			marks = _strands(part, random, size, slot)
		HEM:
			marks = _hem(part, size, slot)
		EDGE_GLINT:
			marks = _edge_glint(part, size, slot)
		MAIL:
			marks = _mail(part, size, slot)
		WEAR:
			marks = _wear(part, random, size, slot)
		PATCH:
			marks = _patch(part, random, size, slot)
	return marks


static func _folds(
	part: FilledPart, random: RandomNumberGenerator, size: float, slot: StringName
) -> Array[PartDetail]:
	var marks: Array[PartDetail] = []
	var count: int = clampi(roundi(PartSurface.size_of(part).x / 4.2), 2, 9)
	var top: float = 0.12
	if part is ClothPart:
		var cloth: ClothPart = part as ClothPart
		top = maxf(float(cloth.fitted_rows - 1) / (cloth.rows - 1), 0.1)
	for index: int in count:
		var x: float = (index + 0.5 + random.randf_range(-0.22, 0.22)) / count
		var start: float = top + random.randf_range(0.02, 0.22) * (1.0 - top)
		var end: float = random.randf_range(0.84, 0.96)
		# Folds fan out toward the hem and waver a little on the way.
		var spread: float = (x - 0.5) * 0.06
		var bend: float = random.randf_range(-0.02, 0.02)
		var line: PackedVector2Array = _line(
			part,
			[
				Vector2(x, start),
				Vector2(x + spread * 0.5 + bend, lerpf(start, end, 0.5)),
				Vector2(x + spread, end)
			]
		)
		var width: float = size * random.randf_range(0.7, 1.35)
		marks.append_array(InkBrushes.paint(InkBrushes.FOLD, part, line, width, slot))
	return marks


static func _creases(
	part: FilledPart, random: RandomNumberGenerator, size: float, slot: StringName
) -> Array[PartDetail]:
	var marks: Array[PartDetail] = []
	var count: int = clampi(roundi(PartSurface.size_of(part).y / 7.0), 2, 4)
	var from_front: bool = random.randf() < 0.5
	for index: int in count:
		var y: float = lerpf(0.45, 0.85, (index + random.randf() * 0.6) / count)
		var reach: float = random.randf_range(0.55, 0.85)
		var shares: Array[Vector2] = [
			Vector2(0.06, y - 0.05), Vector2(reach * 0.55, y + 0.04), Vector2(reach, y)
		]
		if not from_front:
			for corner: int in shares.size():
				shares[corner].x = 1.0 - shares[corner].x
		from_front = not from_front
		var width: float = size * random.randf_range(0.75, 1.1)
		marks.append_array(
			InkBrushes.paint(InkBrushes.CREASE, part, _line(part, shares), width, slot)
		)
	return marks


static func _wraps(
	part: FilledPart, random: RandomNumberGenerator, size: float, slot: StringName
) -> Array[PartDetail]:
	var marks: Array[PartDetail] = []
	var count: int = clampi(roundi(PartSurface.size_of(part).y / 3.4), 2, 9)
	for index: int in count:
		var y: float = lerpf(0.08, 0.92, (index + 0.5) / count)
		var slant: float = 0.5 / count * random.randf_range(0.5, 1.0)
		var below: float = 0.2 / count
		var band: Array[Vector2] = [
			Vector2(0.03, y - slant), Vector2(0.5, y + below), Vector2(0.97, y + slant * 0.4)
		]
		var lit: Array[Vector2] = []
		for share: Vector2 in band.slice(0, 2):
			lit.append(Vector2(maxf(share.x, 0.14), share.y + 0.35 / count))
		marks.append_array(InkBrushes.paint(InkBrushes.GLINT, part, _line(part, lit), size * 1.2))
		marks.append_array(InkBrushes.paint(InkBrushes.CREASE, part, _line(part, band), size, slot))
	return marks


static func _strands(
	part: FilledPart, random: RandomNumberGenerator, size: float, slot: StringName
) -> Array[PartDetail]:
	var marks: Array[PartDetail] = []
	var count: int = clampi(roundi(PartSurface.size_of(part).x / 1.6), 3, 9)
	for index: int in count:
		var x: float = (index + 0.5 + random.randf_range(-0.2, 0.2)) / count
		var start: float = random.randf_range(0.06, 0.25)
		var end: float = random.randf_range(0.65, 0.92)
		var line: PackedVector2Array = _line(
			part,
			[
				Vector2(lerpf(x, 0.5, 0.25), start),
				Vector2(x, lerpf(start, end, 0.45)),
				Vector2(clampf(x + random.randf_range(-0.08, 0.08), 0.08, 0.92), end)
			]
		)
		var brush: StringName = InkBrushes.GLINT if index % 2 == 0 else InkBrushes.CREASE
		var width: float = size * random.randf_range(0.6, 1.0)
		var color: StringName = slot if brush == InkBrushes.GLINT else &""
		marks.append_array(InkBrushes.paint(brush, part, line, width, color))
	return marks


static func _hem(part: FilledPart, size: float, slot: StringName) -> Array[PartDetail]:
	var trim: PackedVector2Array = []
	var seam: PackedVector2Array = []
	for step: int in 7:
		var x: float = lerpf(0.03, 0.97, step / 6.0)
		trim.append(PartSurface.spot(part, Vector2(x, _hem_at(part, x) - 0.07)))
		seam.append(PartSurface.spot(part, Vector2(x, _hem_at(part, x) - 0.15)))
	var marks: Array[PartDetail] = InkBrushes.paint(InkBrushes.TRIM, part, trim, size, slot)
	marks.append_array(InkBrushes.paint(InkBrushes.STITCHES, part, seam, size))
	return marks


## Returns how far down the bottom edge of [param part] is at [param x], both in shares.
static func _hem_at(part: FilledPart, x: float) -> float:
	var cloth: ClothPart = part as ClothPart
	if cloth == null or cloth.hem_cut.size() < 2:
		return 1.0
	var cut: PackedVector2Array = cloth.hem_cut
	for index: int in range(1, cut.size()):
		if x <= cut[index].x:
			var before: Vector2 = cut[index - 1]
			var span: float = maxf(cut[index].x - before.x, 0.001)
			return lerpf(before.y, cut[index].y, clampf((x - before.x) / span, 0.0, 1.0))
	return cut[cut.size() - 1].y


static func _edge_glint(part: FilledPart, size: float, slot: StringName) -> Array[PartDetail]:
	var line: PackedVector2Array = _line(
		part, [Vector2(0.16, 0.1), Vector2(0.13, 0.35), Vector2(0.13, 0.65), Vector2(0.18, 0.92)]
	)
	var edge: PackedVector2Array = _line(
		part, [Vector2(0.55, 0.12), Vector2(0.5, 0.5), Vector2(0.55, 0.9)]
	)
	var marks: Array[PartDetail] = InkBrushes.paint(InkBrushes.GLINT, part, line, size * 1.6, slot)
	marks.append_array(InkBrushes.paint(InkBrushes.CREASE, part, edge, size * 0.6))
	return marks


static func _mail(part: FilledPart, size: float, slot: StringName) -> Array[PartDetail]:
	var marks: Array[PartDetail] = []
	var count: int = clampi(roundi(PartSurface.size_of(part).y / 2.0), 3, 16)
	for index: int in count:
		var y: float = (index + 0.5) / count
		# Every other row starts half a ring later, like bricks.
		var start: float = 0.05 + 0.04 * (index % 2)
		var row: PackedVector2Array = _line(
			part, [Vector2(start, y), Vector2(0.5, y + 0.4 / count), Vector2(0.95, y)]
		)
		var ink: Array[PartDetail] = InkBrushes.paint(
			InkBrushes.STITCHES, part, row, size * 1.4, InkBrushes.ColorRamp.INK_SLOT
		)
		ink[0].dash_length = 1.1
		marks.append_array(ink)
		if index % 2 == 0:
			var ring: PackedVector2Array = _line(
				part, [Vector2(start, y - 0.35 / count), Vector2(0.6, y)]
			)
			var glint: Array[PartDetail] = InkBrushes.paint(
				InkBrushes.STITCHES, part, ring, size * 0.8, slot
			)
			glint[0].dash_length = 1.1
			marks.append_array(glint)
	return marks


static func _wear(
	part: FilledPart, random: RandomNumberGenerator, size: float, slot: StringName
) -> Array[PartDetail]:
	var marks: Array[PartDetail] = []
	var area: Vector2 = PartSurface.size_of(part)
	for index: int in clampi(roundi(area.x * area.y / 60.0), 3, 8):
		var middle: Vector2 = Vector2(random.randf_range(0.2, 0.8), random.randf_range(0.2, 0.85))
		var half: Vector2 = Vector2(1.6, 0.0).rotated(random.randf_range(0.5, 1.4)) / area
		var line: PackedVector2Array = _line(part, [middle - half, middle + half])
		var brush: StringName = InkBrushes.CREASE if index % 3 == 0 else InkBrushes.GLINT
		var color: StringName = slot if brush == InkBrushes.GLINT else &""
		marks.append_array(InkBrushes.paint(brush, part, line, size * 0.7, color))
	return marks


static func _patch(
	part: FilledPart, random: RandomNumberGenerator, size: float, slot: StringName
) -> Array[PartDetail]:
	var area: Vector2 = PartSurface.size_of(part)
	var half: Vector2 = Vector2.ONE * clampf(minf(area.x, area.y) * 0.16, 1.0, 3.2) / area
	var middle: Vector2 = Vector2(random.randf_range(0.3, 0.7), random.randf_range(0.55, 0.78))
	var corners: Array[Vector2] = []
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var uneven: Vector2 = Vector2(random.randf_range(0.8, 1.2), random.randf_range(0.8, 1.2))
		corners.append(middle + corner * half * uneven)
	return InkBrushes.paint(InkBrushes.PATCH, part, _line(part, corners), size * 0.7, slot)


## Returns the detail points at [param shares] of the part. See [method PartSurface.spot].
static func _line(part: FilledPart, shares: Array[Vector2]) -> PackedVector2Array:
	var points: PackedVector2Array = []
	for share: Vector2 in shares:
		points.append(PartSurface.spot(part, share))
	return points
