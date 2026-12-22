@tool
class_name BoneDefinition
extends Resource
## One bone of a [RigDefinition].
##
## Positions are in the parent bone's space, in pixels. With [member rest_rotation] at 0
## a bone's space is upright: +x is right (the facing direction) and +y is down.

## Unique name other bones and parts use to refer to this bone.
@export var name: StringName = &"":
	set(value):
		name = value
		emit_changed()

## Name of the parent bone. Leave empty for the root bone.
@export var parent_name: StringName = &"":
	set(value):
		parent_name = value
		emit_changed()

## The [member PartKit.group] of the kit that brought the bone, like [code]tail[/code]. It
## leaves with that kit. Empty for the bones of the body itself.
@export var group: StringName = &"":
	set(value):
		group = value
		emit_changed()

## Where this bone's pivot sits in its parent's space.
@export var rest_position: Vector2 = Vector2.ZERO:
	set(value):
		rest_position = value
		emit_changed()

## Rotation in the rest pose.
@export_range(-180.0, 180.0, 0.1, "radians_as_degrees") var rest_rotation: float = 0.0:
	set(value):
		rest_rotation = value
		emit_changed()

## Where the bone ends, in its own space. Used for IK and for drawing the bone in the designer.
@export var tip: Vector2 = Vector2(0.0, 10.0):
	set(value):
		tip = value
		emit_changed()

## Smallest rotation animation may add on top of the rest pose.
@export_range(-180.0, 0.0, 0.1, "radians_as_degrees") var min_rotation: float = -PI:
	set(value):
		min_rotation = value
		emit_changed()

## Largest rotation animation may add on top of the rest pose.
@export_range(0.0, 180.0, 0.1, "radians_as_degrees") var max_rotation: float = PI:
	set(value):
		max_rotation = value
		emit_changed()


func is_root() -> bool:
	return parent_name == &""
