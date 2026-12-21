@tool
extends RefCounted
## Works out the shade and light color that go with a color, the way an illustrator picks
## them: shadows lean toward cold blue, lights toward warm, instead of plain black and white.

const SHADE_SUFFIX: String = "_shade"
const LIGHT_SUFFIX: String = "_light"
## Slot of the near-black that ink marks are drawn in.
const INK_SLOT: StringName = &"deep"
const INK_COLOR: Color = Color(0.07, 0.06, 0.085)
const COLD: Color = Color(0.16, 0.16, 0.36)
const WARM: Color = Color(1.0, 0.92, 0.76)


static func shade_of(color: Color) -> Color:
	var shade: Color = color.darkened(0.4).lerp(COLD, 0.18)
	return Color(shade, color.a)


static func light_of(color: Color) -> Color:
	return Color(color.lerp(WARM, 0.3).lightened(0.04), color.a)


## Returns [param slot] without its shade or light ending.
static func base_of(slot: StringName) -> StringName:
	return StringName(String(slot).trim_suffix(SHADE_SUFFIX).trim_suffix(LIGHT_SUFFIX))


static func shade_slot(slot: StringName) -> StringName:
	return StringName(String(base_of(slot)) + SHADE_SUFFIX)


static func light_slot(slot: StringName) -> StringName:
	return StringName(String(base_of(slot)) + LIGHT_SUFFIX)


## Returns [param colors] with any of [param slots] it lacks added. A shade or light is
## worked out from its base color.
static func with_slots(
	colors: Dictionary[StringName, Color], slots: Array[StringName]
) -> Dictionary[StringName, Color]:
	var filled: Dictionary[StringName, Color] = colors.duplicate()
	for slot: StringName in slots:
		if slot == &"" or filled.has(slot):
			continue
		var base: Color = filled.get(base_of(slot), Color.GRAY)
		if slot == INK_SLOT:
			filled[slot] = INK_COLOR
		elif slot == shade_slot(slot):
			filled[slot] = shade_of(base)
		elif slot == light_slot(slot):
			filled[slot] = light_of(base)
		else:
			filled[slot] = base
	return filled


## Returns [param colors] with [param slot] set to [param color], and its shade and light,
## where it has them, worked out again.
static func recolored(
	colors: Dictionary[StringName, Color], slot: StringName, color: Color
) -> Dictionary[StringName, Color]:
	var changed: Dictionary[StringName, Color] = colors.duplicate()
	changed[slot] = color
	if slot == base_of(slot):
		if changed.has(shade_slot(slot)):
			changed[shade_slot(slot)] = shade_of(color)
		if changed.has(light_slot(slot)):
			changed[light_slot(slot)] = light_of(color)
	return changed


## Returns [param colors] with every color of [param scheme] that they also have put in.
static func with_scheme(
	colors: Dictionary[StringName, Color], scheme: Palette
) -> Dictionary[StringName, Color]:
	var changed: Dictionary[StringName, Color] = colors.duplicate()
	for slot: StringName in scheme.colors:
		if changed.has(slot):
			changed = recolored(changed, slot, scheme.colors[slot])
	return changed
