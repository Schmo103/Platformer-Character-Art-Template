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

## Pictures shown in the designer's preview to trace over or compare against.
## Games ignore them. Changing them emits [signal references_changed] instead of
## [signal Resource.changed], so the character is not rebuilt.
@export var references: Array[ReferenceImage] = []:
	set(value):
		references = value
		references_changed.emit()
