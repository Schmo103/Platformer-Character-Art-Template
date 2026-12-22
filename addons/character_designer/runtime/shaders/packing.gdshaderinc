// The screen copy a CanvasGroup's shader reads has almost no room in its alpha, so each
// pixel's color and depth share the 24 bits of red, green and blue: six bits of every
// channel hold the color and the last two of each hold a part of the depth.

const float MAX_DEPTH = 63.0;

vec3 pack_layer(vec3 color, float depth) {
	vec3 pieces = mod(floor(vec3(depth, depth / 4.0, depth / 16.0)), 4.0);
	return (floor(clamp(color, 0.0, 1.0) * 63.0 + 0.5) * 4.0 + pieces) / 255.0;
}

float unpack_depth(vec3 packed_layer) {
	return dot(mod(floor(packed_layer * 255.0 + 0.5), 4.0), vec3(1.0, 4.0, 16.0));
}

vec3 unpack_color(vec3 packed_layer) {
	return floor(floor(packed_layer * 255.0 + 0.5) / 4.0) / 63.0;
}
