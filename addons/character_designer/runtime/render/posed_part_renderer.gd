@tool
class_name PosedPartRenderer
extends Node2D
## Base for parts that follow more than one bone or move on their own, like
## [BendPart]s and [ClothPart]s. They are children of the rig root and are updated by
## [ProceduralCharacter2D] after every pose, in the rig root's space.


## Moves the part to match the bones in [param bones] (bone name to node) after the
## pose for this frame has been applied.
func update_pose(_bones: Dictionary[StringName, Node2D], _context: MotionContext) -> void:
	pass


## Called before [method update_pose] when the part was not moved for a while. Forgets where it
## was, so that it isn't dragged here from there.
func settle(_bones: Dictionary[StringName, Node2D], _context: MotionContext) -> void:
	pass


## Called on frames partway through a turn, after [method update_pose] and before the bones
## move to where they are seen in the turn.
func before_turn(_bones: Dictionary[StringName, Node2D]) -> void:
	pass


## Redraws the part as seen in [param view], with [param bones] already moved to match it.
func show_turn(_bones: Dictionary[StringName, Node2D], _view: TurnView) -> void:
	pass


## Puts the part in its rest shape for the bones' current positions, with no motion.
func show_rest(_bones: Dictionary[StringName, Node2D]) -> void:
	pass


## Returns the transform of [param bone] in this renderer's space.
func bone_transform(bone: Node2D) -> Transform2D:
	return global_transform.affine_inverse() * bone.global_transform
