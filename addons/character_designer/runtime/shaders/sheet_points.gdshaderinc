// Moves spots on a sheet of cloth along with it, as SheetPoints.placed() does in GDScript.

// Most rows times most columns of a ClothPart.
const int MOST_POINTS = 288;

// The points of the cloth, row by row.
uniform vec2 grid[MOST_POINTS];
uniform int columns = 2;

// CUSTOM0 holds the point of the cloth above and to the left of the spot, and how far the
// spot is from there to the next column and row.
void vertex() {
	int corner = int(CUSTOM0.x + 0.5);
	vec2 upper = mix(grid[corner], grid[corner + 1], CUSTOM0.y);
	corner += columns;
	VERTEX = mix(upper, mix(grid[corner], grid[corner + 1], CUSTOM0.y), CUSTOM0.z);
}
