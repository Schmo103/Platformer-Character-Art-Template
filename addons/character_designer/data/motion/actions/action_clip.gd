@tool
class_name ActionClip
extends Resource
## A short movement with a start and an end, such as an attack, a roll or a pull-up.
##
## It is a list of [ActionKey]s that the body flows through. The body moves from whatever it
## is doing into the first key, and from the last key back, so a clip needs no key for the
## stance around it. Play it with [method ProceduralCharacter2D.play_action].

## What a clip is for. Used to sort them in lists.
enum Kind { ATTACK, DEFENSE, MOVEMENT, CLIMBING, REACTION, EMOTE }
## Which legs a clip uses.
enum Legs {
	## The clip moves the legs from start to end.
	ALWAYS,
	## The clip moves the legs when the character stands still. When it walks or runs, the
	## legs keep walking and only the upper body plays the clip.
	STANDING,
	## The legs are left alone.
	NEVER,
}
## What a clip hits with. A clip that [member moves_shield] always hits with the shield.
enum Striker { WEAPON, NEAR_HAND, FAR_HAND, NEAR_FOOT, FAR_FOOT }

## Name used in code and to turn the clip on or off for a character.
@export var id: StringName = &"":
	set(value):
		id = value
		emit_changed()

## Name shown to people.
@export var display_name: String = "":
	set(value):
		display_name = value
		emit_changed()

## What the clip is for.
@export var kind: Kind = Kind.ATTACK:
	set(value):
		kind = value
		emit_changed()

@export_group("Timing")
## How long the whole clip takes. The time after the last key is spent going back to the
## stance.
@export_range(0.01, 20.0, 0.01, "suffix:s") var length: float = 1.0:
	set(value):
		length = value
		emit_changed()

## How fast it plays.
@export_range(0.05, 4.0, 0.01) var speed: float = 1.0:
	set(value):
		speed = value
		emit_changed()

## Repeats the part between [member loop_from] and [member loop_to] until the clip is
## released, for example while the block button is held.
@export var loops: bool = false:
	set(value):
		loops = value
		emit_changed()

## Where the repeated part starts.
@export_range(0.0, 20.0, 0.001, "suffix:s") var loop_from: float = 0.0:
	set(value):
		loop_from = value
		emit_changed()

## Where the repeated part ends.
@export_range(0.0, 20.0, 0.001, "suffix:s") var loop_to: float = 0.0:
	set(value):
		loop_to = value
		emit_changed()

## Once released, a repeating clip goes on to its last key, as when climbing off a ladder.
## Otherwise it lets go right away, wherever it is, like a guard or a crouch.
@export var finishes_when_released: bool = false:
	set(value):
		finishes_when_released = value
		emit_changed()

## From this moment another clip may follow, as in a combo. 0 means only at the end.
@export_range(0.0, 20.0, 0.001, "suffix:s") var next_from: float = 0.0:
	set(value):
		next_from = value
		emit_changed()

@export_group("Movement")
## The poses, in order of time.
@export var keys: Array[ActionKey] = []:
	set(value):
		ChangeRelay.relink(self, keys, value)
		keys = value
		emit_changed()

## Which legs the clip uses.
@export var legs: Legs = Legs.STANDING:
	set(value):
		legs = value
		emit_changed()

## How far the hips lead and the weapon trails, from 0 (all together) to 1. This makes a blow
## travel from the ground up through the body.
@export_range(0.0, 2.0, 0.01) var follow_through: float = 1.0:
	set(value):
		follow_through = value
		emit_changed()

## The hands hold on to fixed places, as on a ladder or a ledge. See
## [member ActionKey.near_handhold].
@export var handholds: bool = false:
	set(value):
		handholds = value
		emit_changed()

## The near arm and the weapon stay as the weapon's [WeaponStyle] holds them.
@export var keeps_hold: bool = false:
	set(value):
		keeps_hold = value
		emit_changed()

## The clip is made for a shield and says how it is held. Otherwise the shield keeps up its
## guard during attacks and goes along with the arm in anything else.
@export var moves_shield: bool = false:
	set(value):
		moves_shield = value
		emit_changed()

## Lean the whole body along with a slope while it is close to the ground, as in a slide or a
## roll. Otherwise only the feet follow the slope and the body stays upright.
@export var follows_slope: bool = false:
	set(value):
		follows_slope = value
		emit_changed()

## Put the weapon on the back while the clip plays, to free both hands.
@export var stows_weapon: bool = false:
	set(value):
		stows_weapon = value
		emit_changed()

## The clip moves the character up and down as well, without gravity.
@export var flies: bool = false:
	set(value):
		flies = value
		emit_changed()

## The clip is a jump that takes off at this moment. From here to [member lands_at] the
## character is thrown and gravity decides how it flies: the poses in between are played
## faster or slower, so that the landing pose comes when the feet meet the ground.
@export_range(0.0, 20.0, 0.001, "suffix:s") var takes_off_at: float = 0.0:
	set(value):
		takes_off_at = value
		emit_changed()

## The jump lands at this moment. No later than [member takes_off_at] means no jump.
@export_range(0.0, 20.0, 0.001, "suffix:s") var lands_at: float = 0.0:
	set(value):
		lands_at = value
		emit_changed()

## The clip can also start in the air, although it uses the legs.
@export var works_in_air: bool = false:
	set(value):
		works_in_air = value
		emit_changed()

## In the air the clip carries the character straight on instead of letting it fall, as in an
## air dash.
@export var floats: bool = false:
	set(value):
		floats = value
		emit_changed()

## Clip to go on with when this one ends.
@export var then: ActionClip:
	set(value):
		then = value
		emit_changed()

## How much an attack or a guard is turned up or down toward the look target, such as the
## mouse. 0 always plays it straight ahead. Other kinds of clips are never aimed.
@export_range(0.0, 1.0, 0.01) var aiming: float = 1.0:
	set(value):
		aiming = value
		emit_changed()

## The clip is aimed with the lifted leg, as in a kick, instead of with the arms.
@export var aims_leg: bool = false:
	set(value):
		aims_leg = value
		emit_changed()

## Draw the far arm in front of the body.
@export var far_arm_in_front: bool = false:
	set(value):
		far_arm_in_front = value
		emit_changed()

@export_group("Strike")
## What does the hitting. Only a weapon leaves a streak.
@export var strikes_with: Striker = Striker.WEAPON:
	set(value):
		strikes_with = value
		emit_changed()

## The blow can hit from this moment.
@export_range(0.0, 20.0, 0.001, "suffix:s") var strike_from: float = 0.0:
	set(value):
		strike_from = value
		emit_changed()

## The blow can hit until here. No later than [member strike_from] means no strike.
@export_range(0.0, 20.0, 0.001, "suffix:s") var strike_to: float = 0.0:
	set(value):
		strike_to = value
		emit_changed()


## Returns whether the clip hits something at some point.
func strikes() -> bool:
	return strike_to > strike_from


## Returns whether the clip can hit something between the moments [param from] and [param to].
func is_striking(from: float, to: float) -> bool:
	return strikes() and to >= strike_from and from <= strike_to


## Returns whether the clip leaves a streak in the air.
func leaves_streak() -> bool:
	return strikes() and strikes_with == Striker.WEAPON and not moves_shield


## Returns whether the clip needs the hands for something else than a weapon or a shield.
func frees_hands() -> bool:
	return handholds or stows_weapon


## Returns whether the clip is a jump.
func jumps() -> bool:
	return lands_at > takes_off_at


## Returns whether the clip takes the character off the ground.
func leaves_ground() -> bool:
	return flies or jumps()


## Returns whether the clip needs both feet for itself.
func uses_legs() -> bool:
	return legs == Legs.ALWAYS


## Returns whether the clip can only start on the ground.
func needs_ground() -> bool:
	return uses_legs() and not works_in_air


## Returns how much the clip is aimed at the look target, from 0 to 1.
func aim_share() -> float:
	var is_fight: bool = kind in [Kind.ATTACK, Kind.DEFENSE] or moves_shield
	return aiming if is_fight else 0.0


## Returns whether the head is free to follow the look target meanwhile. A body that rolls,
## climbs or falls over looks where it has to.
func lets_look() -> bool:
	if kind == Kind.MOVEMENT:
		return loops
	return kind != Kind.CLIMBING and (kind != Kind.REACTION or moves_shield)


## Returns whether the clip moves the character along by itself.
func travels() -> bool:
	for key: ActionKey in keys:
		if key != null and key.travel != Vector2.ZERO:
			return true
	return false


## Returns the moment of the first key, by which the body has left its stance.
func lead_in() -> float:
	return keys[0].time if not keys.is_empty() and keys[0] != null else 0.0


## Returns the moment of the last key, when the body starts to go back to its stance.
func lead_out() -> float:
	return keys[-1].time if not keys.is_empty() and keys[-1] != null else length
