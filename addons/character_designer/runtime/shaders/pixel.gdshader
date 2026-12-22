shader_type canvas_item;
// Pixel art: big square pixels, few tones, a one pixel outline and dithered shadows.

#include "res://addons/character_designer/runtime/shaders/character_layers.gdshaderinc"

group_uniforms pixels;
// Size of one art pixel.
uniform float pixel_size : hint_range(0.5, 8.0) = 1.4;
// How many steps of brightness there are.
uniform float color_steps : hint_range(2.0, 32.0) = 10.0;
uniform float dithering : hint_range(0.0, 1.0) = 0.6;
group_uniforms color;
uniform float saturation : hint_range(0.0, 2.0) = 1.3;
uniform float brightness : hint_range(0.0, 3.0) = 1.5;
uniform float shade_below : hint_range(0.0, 1.0) = 0.42;
uniform vec3 shade_tint : source_color = vec3(0.5, 0.48, 0.66);
uniform vec3 outline_color : source_color = vec3(0.07, 0.05, 0.1);

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec2 cell = floor(at / pixel_size);
	mat2 to_uv = mat2(dFdx(SCREEN_UV), dFdy(SCREEN_UV)) * inverse(mat2(dFdx(at), dFdy(at)));
	vec2 unit = SCREEN_PIXEL_SIZE / length(dFdx(at));
	vec2 to_light = light_step(unit, dFdx(at.x) < 0.0);
	vec2 uv = SCREEN_UV + to_uv * ((cell + 0.5) * pixel_size - at);
	float own = depth_at(uv);
	float beside = 0.0;
	for (int side = 0; side < 4; side++) {
		vec2 step_to = side < 2 ? vec2(float(side) * 2.0 - 1.0, 0.0) : vec2(0.0, float(side) * 2.0 - 5.0);
		beside = max(beside, depth_at(uv + to_uv * step_to * pixel_size));
	}
	if (own <= 0.0) {
		COLOR *= vec4(outline_color, beside > 0.0 ? 1.0 : 0.0);
	} else {
		vec3 color = 1.0 - pow(1.0 - color_at(uv), vec3(brightness));
		float to_lit_edge;
		float light = roundness_light(uv, own, to_light, to_lit_edge);
		float checker = mod(cell.x + cell.y, 2.0) - 0.5;
		bool shaded = light + checker * dithering * 0.2 < shade_below;
		shaded = shaded || cast_shadow(uv, own, to_light) > 0.0;
		color *= shaded ? shade_tint : (to_lit_edge < pixel_size ? vec3(1.3) : vec3(1.0));
		float grey = max(dot(color, vec3(0.3, 0.59, 0.11)), 0.001);
		float stepped = max(floor(grey * color_steps + 0.5), 0.5) / color_steps;
		color = max(mix(vec3(grey), color, saturation), 0.0) * stepped / grey;
		COLOR *= vec4(beside > own + SAME ? color * 0.6 : color, 1.0);
	}
}
