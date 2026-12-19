@tool
class_name BendPart
extends ShapePart
## A shape that bends smoothly across joints, like a sleeve, a trouser leg or a boot.
##
## Draw its points on [member BodyPart.bone_name] as for any shape, with the limb in its
## rest pose, and list the bones further down the limb in [member bend_bones]. Each point
## follows the bones nearest to it, blending between them around the joints, so the
## outline stays in one piece instead of splitting or overlapping at the elbow or knee.

## The other bones the shape follows, like [code]shin_front[/code] for a trouser leg
## drawn on [code]thigh_front[/code].
@export var bend_bones: Array[StringName] = []:
	set(value):
		bend_bones = value
		emit_changed()

## How far around a joint the bend is spread, in pixels. Larger values give a rounder
## bend; smaller ones a sharper crease.
@export_range(0.5, 20.0, 0.1, "suffix:px") var bend_softness: float = 4.0:
	set(value):
		bend_softness = value
		emit_changed()


## Returns [member BodyPart.bone_name] followed by [member bend_bones].
func get_all_bones() -> Array[StringName]:
	var all: Array[StringName] = [bone_name]
	for bone: StringName in bend_bones:
		if bone != &"" and not all.has(bone):
			all.append(bone)
	return all
