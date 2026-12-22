@tool
class_name ShieldStyle
extends Resource
## How a kind of shield is carried and used, together with any weapon.
##
## [member CharacterDefinition.shield] picks the shield of a character. Shield kits bring
## their own (see [member PartKit.shield]).

## Name shown to people.
@export var display_name: String = "":
	set(value):
		display_name = value
		emit_changed()

@export_group("Holds")
## Standing still, ready.
@export var idle: ShieldHold:
	set(value):
		ChangeRelay.relink(self, [idle], [value])
		idle = value
		emit_changed()

## Walking.
@export var walk: ShieldHold:
	set(value):
		ChangeRelay.relink(self, [walk], [value])
		walk = value
		emit_changed()

## Running.
@export var run: ShieldHold:
	set(value):
		ChangeRelay.relink(self, [run], [value])
		run = value
		emit_changed()

## In the air.
@export var air: ShieldHold:
	set(value):
		ChangeRelay.relink(self, [air], [value])
		air = value
		emit_changed()

@export_group("On the back")
## Middle of the shield while it is on the back, from the bottom of the torso. In hundredths
## of a leg length.
@export var stowed_place: Vector2 = Vector2(-16, -34):
	set(value):
		stowed_place = value
		emit_changed()

@export_group("Use")
## Attacks and guards made for this shield. Its guards take the place of the weapon's.
@export var actions: Array[ActionClip] = []:
	set(value):
		ChangeRelay.relink(self, actions, value)
		actions = value
		emit_changed()

## How much the shield stays up during the attacks of the weapon, which throw the empty hand
## back for balance. 0 lets the arm go all the way, 1 holds it still.
@export_range(0.0, 1.0, 0.01) var steadiness: float = 0.6:
	set(value):
		steadiness = value
		emit_changed()


## Returns the holds for standing, walking, running and the air, in that order. Empty ones are
## like the one before.
func get_holds() -> Array[ShieldHold]:
	var holds: Array[ShieldHold] = [idle, walk, run, air]
	for index: int in range(1, holds.size()):
		if holds[index] == null:
			holds[index] = holds[index - 1]
	return holds
