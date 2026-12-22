@tool
class_name StageProp
extends Node2D
## The ladder, wall, ledge or box a climbing animation needs, put in front of the character
## for as long as the animation takes.
##
## Sizes are in hundredths of the character's leg length, like the animations themselves.

const COLOR: Color = Color(0.23, 0.29, 0.39)
const EDGE_COLOR: Color = Color(0.36, 0.44, 0.56)
const WOOD: Color = Color(0.42, 0.31, 0.22)
const FADE_TIME: float = 0.25
## Distance between rungs, and where the first is. The same as in the ladder animations.
const RUNG_GAP: float = 33.0
const LADDER_X: float = 40.0
const LEDGE: Vector2 = Vector2(46.0, -290.0)
const BOX: Rect2 = Rect2(84.0, -94.0, 60.0, 94.0)

## How high above the ground each animation starts. The others start on the ground.
const START_HEIGHTS: Dictionary[StringName, float] = {&"ladder_down": 330.0}
const NEEDED_BY: Array[StringName] = [
	&"ladder_up", &"ladder_down", &"wall_climb", &"wall_slide", &"ledge_climb", &"vault"
]

var _clip_id: StringName
var _top: StaticBody2D


## Returns a prop for [param clip], or null if it needs none.
static func create_for(clip: ActionClip) -> StageProp:
	if not NEEDED_BY.has(clip.id):
		return null
	var prop: StageProp = StageProp.new()
	prop._clip_id = clip.id
	prop.z_index = -1
	prop.modulate.a = 0.0
	return prop


func _ready() -> void:
	create_tween().tween_property(self, ^"modulate:a", 1.0, FADE_TIME)


## Makes the top of a ledge solid, once the character has climbed onto it.
func become_solid() -> void:
	if _clip_id != &"ledge_climb" or _top != null:
		return
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = Vector2(150.0, 20.0)
	var collider: CollisionShape2D = CollisionShape2D.new()
	collider.shape = shape
	collider.position = LEDGE + shape.size * 0.5
	_top = StaticBody2D.new()
	_top.add_child(collider)
	add_child(_top)


## Returns the height of the ground the character ends up on, in hundredths of a leg length.
## Up is negative.
func get_end_height() -> float:
	return LEDGE.y if _clip_id == &"ledge_climb" else 0.0


func leave() -> void:
	if _top != null:
		_top.queue_free()
	var tween: Tween = create_tween()
	tween.tween_property(self, ^"modulate:a", 0.0, FADE_TIME)
	tween.tween_callback(queue_free)


func _draw() -> void:
	match _clip_id:
		&"ladder_up", &"ladder_down":
			for side: float in [-4.0, 8.0]:
				draw_line(
					Vector2(LADDER_X + side, 0.0), Vector2(LADDER_X + side, -640.0), WOOD, 5.0
				)
			for rung: int in range(1, 20):
				var height: float = -RUNG_GAP * rung
				draw_line(
					Vector2(LADDER_X - 7.0, height),
					Vector2(LADDER_X + 11.0, height),
					WOOD.lightened(0.2),
					5.0
				)
		&"wall_climb", &"wall_slide":
			_draw_block(Rect2(46.0, -640.0, 70.0, 640.0))
		&"ledge_climb":
			_draw_block(Rect2(LEDGE, Vector2(150.0, -LEDGE.y)))
		&"vault":
			_draw_block(BOX)


func _draw_block(block: Rect2) -> void:
	draw_rect(block, COLOR)
	draw_rect(block, EDGE_COLOR, false, 3.0)
