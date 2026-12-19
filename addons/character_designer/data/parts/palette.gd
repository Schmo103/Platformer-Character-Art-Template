@tool
class_name Palette
extends Resource
## Named colors for a character. Parts refer to colors by slot name, so a recolor
## is just a different palette file.

## Color for each slot name, for example [code]skin[/code] or [code]outline[/code].
@export var colors: Dictionary[StringName, Color] = {}:
	set(value):
		colors = value
		emit_changed()


## Returns the color in [param slot], or magenta so a missing slot is easy to spot.
func get_color(slot: StringName) -> Color:
	return colors.get(slot, Color.MAGENTA)
