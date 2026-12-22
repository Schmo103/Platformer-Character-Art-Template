@tool
class_name CharacterDefinition
extends Resource
## Everything that describes one character: its skeleton, what is drawn on it, its colors
## and how it moves.
## Play it in a game with a [ProceduralCharacter2D] node.

## Emitted when pictures are added to or removed from [member references].
signal references_changed
## Emitted when [member disabled_actions] or [member own_actions] is changed.
signal actions_changed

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

## Motion of this character alone, such as the swing of its tail. It runs after the layers of
## the [member motion_set]. Kits with moving parts put their layers here.
@export var own_layers: Array[MotionLayer] = []:
	set(value):
		ChangeRelay.relink(self, own_layers, value)
		own_layers = value
		emit_changed()

## How the character holds and uses its weapon. Empty for bare hands.
@export var weapon: WeaponStyle:
	set(value):
		ChangeRelay.relink(self, [weapon], [value])
		weapon = value
		emit_changed()

## How the character carries and uses its shield. Empty for no shield.
@export var shield: ShieldStyle:
	set(value):
		ChangeRelay.relink(self, [shield], [value])
		shield = value
		emit_changed()

## The [member ActionClip.id]s this character may not use. Changing them emits
## [signal actions_changed] instead of [signal Resource.changed], so the character is not
## rebuilt.
@export var disabled_actions: Array[StringName] = []:
	set(value):
		disabled_actions = value
		actions_changed.emit()

## This character's own versions of shared clips. Each takes the place of the clip with the
## same [member ActionClip.id] in its weapon or motion set, and waits while the character
## holds another weapon. Changing them emits [signal actions_changed].
@export var own_actions: Array[ActionClip] = []:
	set(value):
		own_actions = value
		actions_changed.emit()

## Pictures shown in the designer's preview to trace over or compare against.
## Games ignore them. Changing them emits [signal references_changed] instead of
## [signal Resource.changed], so the character is not rebuilt.
@export var references: Array[ReferenceImage] = []:
	set(value):
		references = value
		references_changed.emit()


## Returns the layers of the motion set followed by the character's own.
func get_layers() -> Array[MotionLayer]:
	var all: Array[MotionLayer] = []
	if motion_set != null:
		all.append_array(motion_set.layers)
	all.append_array(own_layers)
	return all


## Returns every clip the character knows: those of its weapon, or of bare hands, those of its
## shield and then those of its motion set, with its [member own_actions] in place of the
## shared ones. With [param only_enabled], leaves out [member disabled_actions].
func get_actions(only_enabled: bool = true) -> Array[ActionClip]:
	var known: Array[ActionClip] = get_weapon_actions(false)
	known.append_array(get_shield_actions(false))
	if motion_set != null:
		known.append_array(_with_own(motion_set.actions))
	return known.filter(is_action_enabled) if only_enabled else known


## Returns the attacks and guards of the character's weapon, or of its bare hands. With a
## shield that has a guard of its own, those of the weapon are left out.
func get_weapon_actions(only_enabled: bool = true) -> Array[ActionClip]:
	var style: WeaponStyle = get_weapon_style()
	var known: Array[ActionClip] = []
	if style != null:
		known = _with_own(style.actions)
	if get_shield_actions(false).any(_is_guard):
		known = known.filter(func(clip: ActionClip) -> bool: return not _is_guard(clip))
	return known.filter(is_action_enabled) if only_enabled else known


## Returns the attacks and guards of the character's shield. Empty without one.
func get_shield_actions(only_enabled: bool = true) -> Array[ActionClip]:
	var known: Array[ActionClip] = []
	if shield != null:
		known = _with_own(shield.actions)
	return known.filter(is_action_enabled) if only_enabled else known


## Returns whether the character may use [param clip].
func is_action_enabled(clip: ActionClip) -> bool:
	return not disabled_actions.has(clip.id)


## Returns the character's own version of the clip called [param id], or null.
func find_own_action(id: StringName) -> ActionClip:
	for clip: ActionClip in own_actions:
		if clip != null and clip.id == id:
			return clip
	return null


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


func _is_guard(clip: ActionClip) -> bool:
	return clip.kind == ActionClip.Kind.DEFENSE


## Returns [param shared] with the character's own versions put in.
func _with_own(shared: Array[ActionClip]) -> Array[ActionClip]:
	var clips: Array[ActionClip] = []
	for clip: ActionClip in shared:
		if clip != null:
			var own: ActionClip = find_own_action(clip.id)
			clips.append(own if own != null else clip)
	return clips
