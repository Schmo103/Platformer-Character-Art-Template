// Smooth random values from 0 to 1.

float random(vec2 cell) {
	cell = fract(cell * vec2(0.1031, 0.1030));
	cell += dot(cell, cell.yx + 33.33);
	return fract((cell.x + cell.y) * cell.x * 7.13);
}

float noise(vec2 at) {
	vec2 cell = floor(at);
	vec2 inside = fract(at);
	inside = inside * inside * (3.0 - 2.0 * inside);
	return mix(
		mix(random(cell), random(cell + vec2(1.0, 0.0)), inside.x),
		mix(random(cell + vec2(0.0, 1.0)), random(cell + vec2(1.0, 1.0)), inside.x),
		inside.y);
}
