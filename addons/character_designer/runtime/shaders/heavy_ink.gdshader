shader_type canvas_item;
// Comic ink: tapered lines, solid black shadows with rough edges and brushed hatching.

#include "res://addons/character_designer/runtime/shaders/character_layers.gdshaderinc"

group_uniforms ink;
uniform vec3 ink_color : source_color = vec3(0.045, 0.04, 0.055);
uniform float line_width : hint_range(0.0, 6.0) = 1.0;
// How much heavier lines are on the shadow side.
uniform float line_heaviness : hint_range(0.0, 1.0) = 0.6;
group_uniforms shadow;
// Parts are in half shadow below this much light...
uniform float shade_below : hint_range(0.0, 1.0) = 0.5;
// ...and solid black below this much.
uniform float black_below : hint_range(0.0, 1.0) = 0.2;
uniform vec3 shade_tint : source_color = vec3(0.56, 0.56, 0.66);
// How ragged the edges of the shadows are.
uniform float raggedness : hint_range(0.0, 1.0) = 0.35;
uniform float hatching : hint_range(0.0, 1.0) = 0.7;
group_uniforms highlight;
uniform float rim_width : hint_range(0.0, 4.0) = 0.7;
uniform float rim_strength : hint_range(0.0, 2.0) = 0.35;

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec2 unit = SCREEN_PIXEL_SIZE / length(dFdx(at));
	vec2 to_light = light_step(unit, dFdx(at.x) < 0.0);
	float own = depth_at(SCREEN_UV);
	float line = edge_line(SCREEN_UV, own, unit, to_light, line_width, line_heaviness);
	if (own <= 0.0) {
		COLOR *= vec4(ink_color, line);
	} else {
		vec3 color = color_at(SCREEN_UV);
		float to_lit_edge;
		float light = roundness_light(SCREEN_UV, own, to_light, to_lit_edge);
		light += (noise(at * vec2(0.9, 0.35)) - 0.5) * raggedness * 0.5;
		float cast = cast_shadow(SCREEN_UV, own, to_light);
		float stroke = abs(fract((at.x + at.y * 0.45) * 0.55 + noise(at * 0.4) * 0.35) - 0.5) * 2.0;
		float hatch = smoothstep(0.0, 0.25, stroke - (light - black_below) / 0.16) * hatching;
		float black = 1.0 - smoothstep(black_below - 0.03, black_below + 0.03, light);
		black = max(black, hatch * step(light, black_below + 0.16));
		black = max(black, smoothstep(0.35, 0.5, cast));
		float shade = 1.0 - smoothstep(shade_below - 0.03, shade_below + 0.03, light);
		shade = max(shade, step(0.01, cast));
		float rim = 1.0 - smoothstep(rim_width * 0.7, rim_width, to_lit_edge - line_width * 0.4);
		color *= 1.0 + rim * rim_strength;
		color = mix(color, color * shade_tint, shade);
		color = mix(color, ink_color, black * 0.96);
		COLOR *= vec4(mix(color, ink_color, line), 1.0);
	}
}
