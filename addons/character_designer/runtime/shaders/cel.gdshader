shader_type canvas_item;
// Animation cel: clean bright colors in two flat tones with a thin colored line.

#include "res://addons/character_designer/runtime/shaders/character_layers.gdshaderinc"

group_uniforms ink;
uniform float line_width : hint_range(0.0, 6.0) = 0.7;
// How dark the line is compared to the color it runs along.
uniform float line_darkness : hint_range(0.0, 1.0) = 0.75;
group_uniforms color;
uniform float saturation : hint_range(0.0, 2.0) = 1.35;
uniform float brightness : hint_range(0.0, 3.0) = 1.45;
uniform vec3 shade_tint : source_color = vec3(0.62, 0.56, 0.82);
uniform float shade_below : hint_range(0.0, 1.0) = 0.38;
uniform float rim_width : hint_range(0.0, 4.0) = 1.0;
uniform vec3 rim_color : source_color = vec3(1.0, 0.95, 0.8);

void vertex() {
	at = VERTEX;
}

vec3 graded(vec3 color) {
	float grey = dot(color, vec3(0.3, 0.59, 0.11));
	color = clamp(mix(vec3(grey), color, saturation), 0.0, 1.0);
	return 1.0 - pow(1.0 - color, vec3(brightness));
}

void fragment() {
	vec2 unit = SCREEN_PIXEL_SIZE / length(dFdx(at));
	vec2 to_light = light_step(unit, dFdx(at.x) < 0.0);
	float own = depth_at(SCREEN_UV);
	float line = edge_line(SCREEN_UV, own, unit, to_light, line_width, 0.2);
	vec3 line_color = mix(vec3(0.16, 0.1, 0.2), vec3(0.0), line_darkness - 0.5);
	if (own <= 0.0) {
		COLOR *= vec4(line_color, line);
	} else {
		vec3 color = graded(color_at(SCREEN_UV));
		float to_lit_edge;
		float light = roundness_light(SCREEN_UV, own, to_light, to_lit_edge);
		float shade = 1.0 - smoothstep(shade_below - 0.03, shade_below + 0.03, light);
		shade = max(shade, step(0.01, cast_shadow(SCREEN_UV, own, to_light)));
		float rim = 1.0 - smoothstep(rim_width * 0.7, rim_width, to_lit_edge - line_width * 0.4);
		vec3 lit = mix(color, rim_color, rim * 0.4 * (1.0 - shade));
		lit = mix(lit, color * shade_tint, shade);
		COLOR *= vec4(mix(lit, mix(color * 0.3, line_color, line_darkness), line), 1.0);
	}
}
