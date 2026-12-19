@tool
extends RefCounted
## Finds the main colors of a picture, for building a palette from a reference.
##
## Shrinks the picture, then groups its pixels into clusters (k-means) and returns the
## average color of each cluster, most common first. Transparent pixels are ignored.

## Pictures are shrunk to at most this many pixels across before sampling.
const SAMPLE_SIZE: int = 64
const ROUNDS: int = 12


## Returns up to [param count] main colors of [param image], most common first.
static func dominant_colors(image: Image, count: int) -> Array[Color]:
	var samples: Array[Color] = _sample(image)
	var centers: Array[Color] = _pick_starting_centers(samples, count)
	var members: PackedInt32Array = []
	members.resize(samples.size())
	for _round: int in ROUNDS:
		for index: int in samples.size():
			members[index] = _nearest(samples[index], centers)
		centers = _averages(samples, members, centers)
	return _sorted_by_share(centers, members)


static func _sample(image: Image) -> Array[Color]:
	var copy: Image = image.duplicate() as Image
	if copy.is_compressed():
		copy.decompress()
	copy.convert(Image.FORMAT_RGBA8)
	var longest: int = maxi(copy.get_width(), copy.get_height())
	if longest > SAMPLE_SIZE:
		var factor: float = float(SAMPLE_SIZE) / longest
		copy.resize(
			maxi(1, roundi(copy.get_width() * factor)),
			maxi(1, roundi(copy.get_height() * factor)),
			Image.INTERPOLATE_BILINEAR
		)
	var samples: Array[Color] = []
	for y: int in copy.get_height():
		for x: int in copy.get_width():
			var color: Color = copy.get_pixel(x, y)
			if color.a > 0.5:
				color.a = 1.0
				samples.append(color)
	return samples


## Spreads the starting centers out: each new one is the sample farthest from those
## already picked. Always gives the same result for the same picture.
static func _pick_starting_centers(samples: Array[Color], count: int) -> Array[Color]:
	var centers: Array[Color] = []
	if samples.is_empty():
		return centers
	centers.append(samples[0])
	while centers.size() < count:
		var farthest: Color = samples[0]
		var farthest_distance: float = -1.0
		for sample: Color in samples:
			var distance: float = _distance(sample, centers[_nearest(sample, centers)])
			if distance > farthest_distance:
				farthest_distance = distance
				farthest = sample
		if farthest_distance <= 0.0:
			break
		centers.append(farthest)
	return centers


static func _averages(
	samples: Array[Color], members: PackedInt32Array, centers: Array[Color]
) -> Array[Color]:
	var sums: Array[Vector3] = []
	var counts: PackedInt32Array = []
	sums.resize(centers.size())
	sums.fill(Vector3.ZERO)
	counts.resize(centers.size())
	for index: int in samples.size():
		var color: Color = samples[index]
		sums[members[index]] += Vector3(color.r, color.g, color.b)
		counts[members[index]] += 1
	var averages: Array[Color] = []
	for index: int in centers.size():
		if counts[index] == 0:
			averages.append(centers[index])
		else:
			var mean: Vector3 = sums[index] / counts[index]
			averages.append(Color(mean.x, mean.y, mean.z))
	return averages


static func _sorted_by_share(centers: Array[Color], members: PackedInt32Array) -> Array[Color]:
	var counts: PackedInt32Array = []
	counts.resize(centers.size())
	for member: int in members:
		counts[member] += 1
	var order: Array[int] = []
	for index: int in centers.size():
		if counts[index] > 0:
			order.append(index)
	order.sort_custom(func(a: int, b: int) -> bool: return counts[a] > counts[b])
	var sorted: Array[Color] = []
	for index: int in order:
		sorted.append(centers[index])
	return sorted


static func _nearest(color: Color, centers: Array[Color]) -> int:
	var best: int = 0
	var best_distance: float = INF
	for index: int in centers.size():
		var distance: float = _distance(color, centers[index])
		if distance < best_distance:
			best_distance = distance
			best = index
	return best


static func _distance(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length_squared()
