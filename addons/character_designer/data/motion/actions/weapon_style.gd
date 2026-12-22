@tool
class_name WeaponStyle
extends Resource
## How one kind of weapon is held and used, such as a spear or a greatsword.
##
## [member CharacterDefinition.weapon] picks the style of a character. Weapon kits bring
## their own (see [member PartKit.weapon]).

## Name shown to people.
@export var display_name: String = "":
	set(value):
		display_name = value
		emit_changed()

@export_group("Holds")
## Standing still, ready.
@export var idle: WeaponHold:
	set(value):
		ChangeRelay.relink(self, [idle], [value])
		idle = value
		emit_changed()

## Walking.
@export var walk: WeaponHold:
	set(value):
		ChangeRelay.relink(self, [walk], [value])
		walk = value
		emit_changed()

## Running.
@export var run: WeaponHold:
	set(value):
		ChangeRelay.relink(self, [run], [value])
		run = value
		emit_changed()

## In the air.
@export var air: WeaponHold:
	set(value):
		ChangeRelay.relink(self, [air], [value])
		air = value
		emit_changed()

@export_group("On the back")
## Where the hand would be with the weapon on the back, from the bottom of the torso. In
## hundredths of a leg length.
@export var stowed_place: Vector2 = Vector2(-18, -56):
	set(value):
		stowed_place = value
		emit_changed()

## Way the weapon points on the back, in degrees from straight down toward the front.
@export var stowed_angle: float = -22.0:
	set(value):
		stowed_angle = value
		emit_changed()

@export_group("Use")
## Attacks and guards made for this weapon.
@export var actions: Array[ActionClip] = []:
	set(value):
		ChangeRelay.relink(self, actions, value)
		actions = value
		emit_changed()

## Both ends of the weapon cut, so both leave a streak in the air.
@export var double_ended: bool = false:
	set(value):
		double_ended = value
		emit_changed()

## How heavy it feels: how slowly it follows the hand and how much starts and stops throw
## it. 1 is a longsword.
@export_range(0.2, 4.0, 0.05) var heft: float = 1.0:
	set(value):
		heft = value
		emit_changed()
