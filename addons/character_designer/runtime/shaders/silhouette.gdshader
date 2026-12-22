shader_type canvas_item;
// Backlit silhouette: nearly black shapes, a cold rim of light and glowing accents.

#include "res://addons/character_designer/runtime/shaders/character_layers.gdshaderinc"

group_uniforms color;
uniform vec3 body_color : source_color = vec3(0.05, 0.06, 0.09);
// How much of the parts' own colors shows through.
uniform float color_left : hint_range(0.0, 1.0) = 0.16;
uniform vec3 rim_color : source_color = vec3(0.62, 0.8, 0.95);
uniform float rim_width : hint_range(0.0, 6.0) = 1.5;
group_uniforms accent;
// Colors at least this vivid keep glowing.
uniform float accent_from : hint_range(0.0, 1.0) = 0.32;
uniform float accent_strength : hint_range(0.0, 4.0) = 1.7;

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec2 unit = SCREEN_PIXEL_SIZE / length(dFdx(at));
	vec2 to_light = light_step(unit, dFdx(at.x) < 0.0);
	float own = depth_at(SCREEN_UV);
	if (own <= 0.0) {
		COLOR.a = 0.0;
	} else {
		vec3 color = color_at(SCREEN_UV);
		float to_lit_edge;
		float light = roundness_light(SCREEN_UV, own, to_light, to_lit_edge);
		float lit = 1.0 - smoothstep(rim_width * 0.5, rim_width, to_lit_edge + noise(at * 0.7) * 0.6);
		// Only the outside of the character catches the full light.
		bool outside = depth_at(SCREEN_UV + to_light * (rim_width + 0.4)) <= 0.0;
		lit *= outside ? 1.0 : 0.22;
		vec3 dark = mix(body_color, color, color_left * (0.3 + light));
		float vivid = max(color.r, max(color.g, color.b)) - min(color.r, min(color.g, color.b));
		float glow = smoothstep(accent_from, accent_from + 0.08, vivid);
		dark = mix(dark, color * accent_strength, glow);
		COLOR *= vec4(mix(dark, rim_color, lit), soft_outside(SCREEN_UV, SCREEN_PIXEL_SIZE));
	}
}
