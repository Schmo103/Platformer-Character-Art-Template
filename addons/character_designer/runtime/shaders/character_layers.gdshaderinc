// What every ArtStyle finish shader shares: reading the flat character and finding the
// edges, shadows and lit rims of its parts. All sizes are in character pixels.

#include "res://addons/character_designer/runtime/shaders/noise.gdshaderinc"
#include "res://addons/character_designer/runtime/shaders/packing.gdshaderinc"

uniform sampler2D layers : hint_screen_texture, repeat_disable, filter_nearest;

group_uniforms light;
// Where the light comes from. Up is negative.
uniform vec2 light_direction = vec2(0.55, -0.8);
// Keeps the light on the character's face when it turns around. Turn off to leave the light
// where it is in the world.
uniform bool light_follows_facing = true;
// Width of the rounding on big parts. Thinner parts are rounded across their whole width.
uniform float roundness : hint_range(1.0, 40.0) = 11.0;
// How far a part throws its shadow on the parts behind it.
uniform float cast_length : hint_range(0.0, 20.0) = 4.0;
group_uniforms;

// Parts whose depths differ by less than this are one part.
const float SAME = 0.5;
const int REACH_STEPS = 9;
const int CAST_STEPS = 5;
const int RING_STEPS = 16;

// Where the pixel is, in character pixels. Set it to VERTEX in vertex().
varying vec2 at;

// One character pixel toward the light, in uv. unit is one character pixel in uv.
vec2 light_step(vec2 unit, bool facing_left) {
	vec2 direction = normalize(light_direction);
	if (light_follows_facing && facing_left) {
		direction.x = -direction.x;
	}
	return direction * unit;
}

// Reads one screen pixel as it was stored. Blending it with its neighbors, as texture()
// does here, would garble it.
vec3 layer_at(vec2 uv) {
	ivec2 size = textureSize(layers, 0);
	return texelFetch(layers, clamp(ivec2(floor(uv * vec2(size))), ivec2(0), size - 1), 0).rgb;
}

// How far in front the part at uv is, or 0 where there is none.
float depth_at(vec2 uv) {
	return unpack_depth(layer_at(uv));
}

vec3 color_at(vec2 uv) {
	return unpack_color(layer_at(uv));
}

// How far it is from uv to where the part ends, up to reach. Parts in front of it are
// looked past, since it goes on behind them.
float distance_to_end(vec2 uv, float own, vec2 along, float reach) {
	float inside = 0.0;
	for (int i = 1; i <= REACH_STEPS; i++) {
		float outside = reach * float(i) / float(REACH_STEPS);
		if (depth_at(uv + along * outside) < own - SAME) {
			for (int half_step = 0; half_step < 4; half_step++) {
				float middle = (inside + outside) * 0.5;
				if (depth_at(uv + along * middle) < own - SAME) {
					outside = middle;
				} else {
					inside = middle;
				}
			}
			return inside;
		}
		inside = outside;
	}
	return reach;
}

// How much light falls on a rounded part, from 0 at its far edge to 1 at its lit edge.
// to_light is one character pixel toward the light, in uv.
float roundness_light(vec2 uv, float own, vec2 to_light, out float to_lit_edge) {
	to_lit_edge = distance_to_end(uv, own, to_light, roundness);
	float to_far_edge = distance_to_end(uv, own, -to_light, roundness);
	return to_far_edge / max(to_far_edge + to_lit_edge, 0.001);
}

// 1 right behind a part that is in the way of the light, fading to 0 at cast_length.
float cast_shadow(vec2 uv, float own, vec2 to_light) {
	for (int i = 1; i <= CAST_STEPS; i++) {
		float far = float(i) / float(CAST_STEPS);
		if (depth_at(uv + to_light * cast_length * far) > own + SAME) {
			return 1.0 - far + 1.0 / float(CAST_STEPS);
		}
	}
	return 0.0;
}

// How much of a line drawn along the edges of all parts covers uv. unit is one character
// pixel in uv. The line is heavier on the side away from the light.
float edge_line(vec2 uv, float own, vec2 unit, vec2 to_light, float width, float heaviness) {
	float covered = 0.0;
	vec2 center = uv - to_light * width * 0.5 * heaviness * (own > 0.0 ? 1.0 : -1.0);
	for (int i = 0; i < RING_STEPS; i++) {
		float angle = TAU * float(i) / float(RING_STEPS);
		float there = depth_at(center + vec2(cos(angle), sin(angle)) * unit * width * 0.5);
		covered += abs(there - own) > SAME ? 1.0 : 0.0;
	}
	return smoothstep(0.06, 0.3, covered / float(RING_STEPS));
}

// Opacity for a finish without an outline: softens the stairs along the outside.
float soft_outside(vec2 uv, vec2 screen_pixel) {
	float filled = 0.0;
	for (int i = 0; i < 8; i++) {
		float angle = TAU * (float(i) + 0.5) / 8.0;
		filled += depth_at(uv + vec2(cos(angle), sin(angle)) * screen_pixel) > 0.0 ? 0.125 : 0.0;
	}
	return smoothstep(0.35, 0.95, filled);
}
