@tool
class_name BodyPart
extends Resource
## Something drawn on a bone. Use a subclass: [ShapePart] or [SpritePart].

## Name of the bone this part follows.
@export var bone_name: StringName = &"":
	set(value):
		bone_name = value
		emit_changed()

## Draw order. Higher numbers are drawn in front.
@export_range(-64, 64) var z_index: int = 0:
	set(value):
		z_index = value
		emit_changed()

## Offset from the bone's pivot, in the bone's space.
@export var offset: Vector2 = Vector2.ZERO:
	set(value):
		offset = value
		emit_changed()

## Extra rotation on top of the bone's.
@export_range(-180.0, 180.0, 0.1, "radians_as_degrees") var rotation: float = 0.0:
	set(value):
		rotation = value
		emit_changed()

## Parts in the same group are swapped together by a [PartKit], like [code]hair[/code].
## Leave empty for parts no kit replaces.
@export var group: StringName = &"":
	set(value):
		group = value
		emit_changed()

## Lies flat on the part drawn right below it, like an eye on a face or a buckle on a
## belt: an [ArtStyle] lights and outlines the two as one, with no shadow between them.
@export var flush: bool = false:
	set(value):
		flush = value
		emit_changed()

## How much of the part sinks into darkness, from 0 to 1. Use it for far limbs, and for
## hands and other small parts that look better hinted at. Needs an [ArtStyle].
@export_range(0.0, 1.0, 0.01) var hidden_in_shadow: float = 0.0:
	set(value):
		hidden_in_shadow = value
		emit_changed()

## Hidden parts are not drawn. Handy for alternate pieces like hats.
@export var visible: bool = true:
	set(value):
		visible = value
		emit_changed()
