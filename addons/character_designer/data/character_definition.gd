@tool
class_name CharacterDefinition
extends Resource
## Everything that describes one character: its skeleton, what is drawn on it, its colors
## and how it moves.
## Play it in a game with a [ProceduralCharacter2D] node.

## Emitted when pictures are added to or removed from [member references].
signal references_changed

## Name shown in the designer.
@export var display_name: String = "New Character":
	set(value):
		display_name = value
		emit_changed()

## The skeleton.
@export var rig: RigDefinition:
	set(value):
		ChangeRelay.relink(self, [rig], [value])
		rig = value
		emit_changed()

## Shapes and sprites attached to the bones.
@export var parts: Array[BodyPart] = []:
	set(value):
		ChangeRelay.relink(self, parts, value)
		parts = value
		emit_changed()

## Colors the parts use.
@export var palette: Palette:
	set(value):
		ChangeRelay.relink(self, [palette], [value])
		palette = value
		emit_changed()

## The look it is drawn in. Without one, parts are drawn just as they are painted.
@export var style: ArtStyle:
	set(value):
		ChangeRelay.relink(self, [style], [value])
		style = value
		emit_changed()

## How the character moves.
@export var motion_set: MotionSet:
	set(value):
		ChangeRelay.relink(self, [motion_set], [value])
		motion_set = value
		emit_changed()

## How the character holds and uses its weapon. Empty for bare hands.
@export var weapon: WeaponStyle:
	set(value):
		ChangeRelay.relink(self, [weapon], [value])
		weapon = value
		emit_changed()

## The [member ActionClip.id]s this character may not use.
@export var disabled_actions: Array[StringName] = []:
	set(value):
		disabled_actions = value
		emit_changed()

## Pictures shown in the designer's preview to trace over or compare against.
## Games ignore them. Changing them emits [signal references_changed] instead of
## [signal Resource.changed], so the character is not rebuilt.
@export var references: Array[ReferenceImage] = []:
	set(value):
		references = value
		references_changed.emit()


## Returns every clip the character knows: those of its weapon, or of bare hands, and then
## those of its motion set. With [param only_enabled], leaves out [member disabled_actions].
func get_actions(only_enabled: bool = true) -> Array[ActionClip]:
	var known: Array[ActionClip] = []
	var style: WeaponStyle = get_weapon_style()
	if style != null:
		known.append_array(style.actions)
	if motion_set != null:
		known.append_array(motion_set.actions)
	return known.filter(
		func(clip: ActionClip) -> bool:
			return clip != null and not (only_enabled and disabled_actions.has(clip.id))
	)


## Returns the clip called [param id], or null if the character does not have it or it is
## turned off.
func find_action(id: StringName) -> ActionClip:
	for clip: ActionClip in get_actions():
		if clip.id == id:
			return clip
	return null


## Returns how the character holds its weapon, or its motion set's bare hands without one.
func get_weapon_style() -> WeaponStyle:
	if weapon != null:
		return weapon
	return motion_set.bare_hands if motion_set != null else null
