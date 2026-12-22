@tool
class_name ShapePart
extends FilledPart
## A smooth vector shape drawn on one bone.

## Corner points of the shape, in the bone's space. They are joined into a closed loop.
@export var points: PackedVector2Array = []:
	set(value):
		points = value
		emit_changed()
