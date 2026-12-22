// Moves the points of a part along with several bones. TiedPoints works out the values and
// says what they mean; its placed() does the same for one part at a time in GDScript.

const int MOST_BONES = 16;

// How each bone moves points from their rest places, as a planar dual quaternion.
uniform vec4 bends[MOST_BONES];
// What the sizes of the bones add to a point: a matrix and an offset for each.
uniform bool is_stretched = false;
uniform vec4 stretches[MOST_BONES];
uniform vec2 stretch_offsets[MOST_BONES];
// Moves the whole part.
uniform vec2 shift = vec2(0.0);

// CUSTOM0 and CUSTOM1 hold the bones the point follows, those it follows most first. Behind
// the decimal point is half of how much it follows each.
void vertex() {
	vec2 place = VERTEX;
	vec4 bend = vec4(0.0);
	vec2 stretch = vec2(0.0);
	for (int i = 0; i < 8; i++) {
		float follows = i < 4 ? CUSTOM0[i] : CUSTOM1[i - 4];
		int bone = int(follows);
		float share = fract(follows) * 2.0;
		if (share == 0.0) {
			break;
		}
		bend += bends[bone] * share;
		if (is_stretched) {
			vec4 axes = stretches[bone];
			stretch += (axes.xy * place.x + axes.zw * place.y + stretch_offsets[bone]) * share;
		}
	}
	float size = max(dot(bend.xy, bend.xy), 0.000001);
	float cosine = (bend.x * bend.x - bend.y * bend.y) / size;
	float sine = 2.0 * bend.x * bend.y / size;
	VERTEX = vec2(
		place.x * cosine - place.y * sine + 2.0 * (bend.x * bend.z - bend.y * bend.w) / size,
		place.x * sine + place.y * cosine + 2.0 * (bend.x * bend.w + bend.y * bend.z) / size);
	VERTEX += stretch + shift;
}
