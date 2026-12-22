@tool
extends Node2D
## Draws the character's bones on top of it: a dot at each joint and a line to each tip.

const BONE_COLOR: Color = Color(1.0, 0.75, 0.2, 0.9)
const SELECTED_COLOR: Color = Color(0.3, 0.9, 1.0, 1.0)

var character: ProceduralCharacter2D
var selected_bone: StringName = &""


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if character == null or character.definition == null or character.definition.rig == null:
		return
	var zoom: float = get_viewport().get_canvas_transform().get_scale().x
	var width: float = 1.5 / maxf(zoom, 0.01)
	for bone: BoneDefinition in character.definition.rig.bones:
		if bone == null:
			continue
		var node: Node2D = character.get_bone(bone.name)
		if node == null:
			continue
		var color: Color = SELECTED_COLOR if bone.name == selected_bone else BONE_COLOR
		var start: Vector2 = to_local(node.global_position)
		var tip: Vector2 = to_local(node.global_transform * bone.tip)
		draw_line(start, tip, color, width, true)
		draw_circle(start, width * 1.6, color)
