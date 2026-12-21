shader_type canvas_item;
// Oil paint: no lines, soft light, muted colors and visible brush strokes.

#include "res://addons/character_designer/runtime/shaders/character_layers.gdshaderinc"

group_uniforms color;
uniform float saturation : hint_range(0.0, 2.0) = 0.8;
uniform float brightness : hint_range(0.0, 3.0) = 1.25;
uniform vec3 shade_tint : source_color = vec3(0.2, 0.2, 0.29);
uniform vec3 light_tint : source_color = vec3(1.0, 0.93, 0.8);
group_uniforms brush;
uniform float brush_strength : hint_range(0.0, 1.0) = 0.5;
// How far brush strokes smear the colors.
uniform float smear : hint_range(0.0, 4.0) = 0.35;

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec2 unit = SCREEN_PIXEL_SIZE / length(dFdx(at));
	vec2 to_light = light_step(unit, dFdx(at.x) < 0.0);
	float strokes = noise(vec2(at.x + at.y * 0.4, at.y - at.x * 0.4) * vec2(1.1, 0.28));
	float bristles = noise(vec2(at.x + at.y * 0.4, at.y - at.x * 0.4) * vec2(3.4, 0.5));
	vec2 smeared = SCREEN_UV + (vec2(noise(at * 0.45), noise(at.yx * 0.45 + 40.0)) - 0.5) * unit * smear * 2.0;
	float own = depth_at(SCREEN_UV);
	if (abs(depth_at(smeared) - own) > SAME) {
		smeared = SCREEN_UV;
	}
	if (own <= 0.0) {
		COLOR.a = 0.0;
	} else {
		vec3 color = color_at(smeared);
		float grey = dot(color, vec3(0.3, 0.59, 0.11));
		color = mix(vec3(grey), color, saturation) * brightness;
		float to_lit_edge;
		float light = roundness_light(SCREEN_UV, own, to_light, to_lit_edge);
		light += (strokes - 0.5) * brush_strength * 0.5 + (bristles - 0.5) * brush_strength * 0.25;
		light = smoothstep(0.0, 0.85, light) * (1.0 - cast_shadow(SCREEN_UV, own, to_light) * 0.7);
		color *= mix(shade_tint, light_tint * 1.15, clamp(light, 0.0, 1.0));
		float crease = edge_line(SCREEN_UV, own, unit, to_light, 0.9, 0.5);
		COLOR *= vec4(mix(color, color * 0.35, crease * 0.7), soft_outside(SCREEN_UV, SCREEN_PIXEL_SIZE));
	}
}
