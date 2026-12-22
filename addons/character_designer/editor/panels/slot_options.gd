@tool
extends OptionButton
## A list of the palette's color slots to pick one from.

const ColorRamp: GDScript = preload("res://addons/character_designer/editor/tools/color_ramp.gd")


## Lists the slots of [param palette] with [param chosen] picked. With [param bases_only]
## shades and lights are left out. [param first] is an extra choice for no slot, if any.
func fill(palette: Palette, chosen: StringName, bases_only: bool, first: String = "") -> void:
	clear()
	if first != "":
		_add_slot(first, &"")
	var slots: Array[StringName] = []
	if palette != null:
		slots = palette.colors.keys()
	slots.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for slot: StringName in slots:
		if not bases_only or slot == ColorRamp.base_of(slot) or slot == chosen:
			_add_slot(String(slot), slot)
			if slot == chosen:
				select(item_count - 1)


## Returns the slot picked, or an empty name for none.
func get_slot() -> StringName:
	return get_item_metadata(selected) if selected >= 0 else &""


func _add_slot(text_shown: String, slot: StringName) -> void:
	add_item(text_shown)
	set_item_metadata(item_count - 1, slot)
