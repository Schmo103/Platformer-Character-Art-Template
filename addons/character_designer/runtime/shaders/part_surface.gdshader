shader_type canvas_item;
render_mode blend_disabled, unshaded;
// Draws one part flat for an ArtStyle, marked with how far in front it is. The style's
// finish shader reads both.

#include "res://addons/character_designer/runtime/shaders/noise.gdshaderinc"
#include "res://addons/character_designer/runtime/shaders/packing.gdshaderinc"

// 0 is nothing, higher is further in front.
instance uniform float depth = 1.0;
// The modulate of the character and everything above it. It is taken out here because the
// finish is modulated too.
uniform vec4 inherited_modulate = vec4(1.0);
uniform float grit = 0.0;
uniform float grit_size = 1.2;

void fragment() {
	vec4 painted = COLOR / max(inherited_modulate, vec4(0.001));
	if (painted.a < 0.5) {
		discard;
	}
	vec3 color = painted.rgb;
	if (grit > 0.0) {
		// UV is where this spot was when the part was painted, so the grit sticks to it.
		vec2 at = UV / grit_size;
		float stains = noise(at * 0.35);
		float scratches = noise(vec2(at.x * 2.2 + at.y * 0.7, at.y * 0.35));
		float worn = smoothstep(0.62, 0.72, scratches) - smoothstep(0.66, 0.78, 1.0 - scratches);
		color *= 1.0 + grit * (worn * 0.45 + (stains - 0.5) * 0.7);
	}
	// Hides the steps left by storing six bits per channel.
	color += (random(FRAGCOORD.xy) - 0.5) / 63.0;
	COLOR = vec4(pack_layer(color, depth), 1.0);
}
