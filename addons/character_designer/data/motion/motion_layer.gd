@tool
class_name MotionLayer
extends Resource
## One procedural animation behavior, such as breathing or walking.
##
## Layers run in the order they are listed in a [MotionSet], each adding to the same
## [Pose]. To make a new behavior, extend this class and override [method apply], and
## [method create_state] if it needs to remember anything between frames.

## Turn the layer off without removing it.
@export var enabled: bool = true:
	set(value):
		enabled = value
		emit_changed()

## How strongly the layer applies, from 0 (off) to 1 (full).
@export_range(0.0, 1.0, 0.01) var weight: float = 1.0:
	set(value):
		weight = value
		emit_changed()

## The [member PartKit.group] of the kit that brought the layer. It leaves with that kit.
@export var group: StringName = &"":
	set(value):
		group = value
		emit_changed()


## Returns a fresh object holding this layer's per-character memory, or null if it needs none.
## Layers are shared between characters, so anything that changes over time lives here.
func create_state() -> RefCounted:
	return null


## Adds this layer's motion to [param pose]. [param state] is what [method create_state] made.
func apply(_pose: Pose, _context: MotionContext, _state: RefCounted) -> void:
	pass


## Adds what depends on the finished pose, such as things that hang from it. Called after every
## layer was applied and the body was moved out of the ground.
func finish(_pose: Pose, _context: MotionContext, _state: RefCounted) -> void:
	pass
