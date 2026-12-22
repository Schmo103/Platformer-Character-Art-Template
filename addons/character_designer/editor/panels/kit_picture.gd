@tool
extends SubViewport
## Draws a small picture of a [PartKit] for its button, in the character's own colors and
## style.

const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
)
const PICTURE_SIZE: Vector2i = Vector2i(72, 72)
const MARGIN: float = 1.15

## The kit to show.
var kit: PartKit
## The character whose bones, colors and style it is shown with.
var wearer: CharacterDefinition


func _ready() -> void:
	size = PICTURE_SIZE
	transparent_bg = true
	# It is drawn once, so nothing may still be on its way to its place.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	render_target_update_mode = SubViewport.UPDATE_ONCE
	var shown: CharacterDefinition = CharacterDefinition.new()
	# A copy, so that reshaping the character doesn't redraw every picture.
	shown.rig = wearer.rig.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	shown.rig.bones = kit.swap_bones(shown.rig)
	shown.motion_set = wearer.motion_set
	shown.style = wearer.style
	shown.parts = kit.swap_into([], wearer.rig)
	shown.palette = Palette.new()
	shown.palette.colors = kit.add_missing_colors(wearer.palette.colors)
	var character: ProceduralCharacter2D = ProceduralCharacter2D.new()
	character.auto_animate = false
	character.definition = shown
	add_child(character)
	character.show_rest_pose()
	var bounds: Rect2 = _bounds_of(character)
	var zoom: float = PICTURE_SIZE.x / (maxf(bounds.size.x, bounds.size.y) * MARGIN)
	character.scale = Vector2.ONE * zoom
	character.position = PICTURE_SIZE * 0.5 - bounds.get_center() * zoom


func _bounds_of(character: ProceduralCharacter2D) -> Rect2:
	var points: PackedVector2Array = []
	for part: BodyPart in character.definition.parts:
		points.append_array(
			PartSurface.transform_of(character, part) * PartSurface.outline_of(part)
		)
	var bounds: Rect2 = PartSurface.bounds_of(points)
	return bounds if bounds.has_area() else Rect2(-20.0, -20.0, 40.0, 40.0)
