@tool
extends RefCounted
## Changes properties as one undo step.


## Sets properties to new values. Each of [param changes] is [object, property, new value].
## Without [param undo_redo] they are set directly. [param context] is the resource being
## edited, which decides whose undo history the step goes into. [param merge] can join steps
## with the same name, as while dragging a slider.
static func commit(
	undo_redo: EditorUndoRedoManager,
	action: String,
	context: Object,
	changes: Array,
	merge: UndoRedo.MergeMode = UndoRedo.MERGE_DISABLE
) -> void:
	if changes.is_empty():
		return
	if undo_redo == null:
		for change: Array in changes:
			change[0].set(change[1], change[2])
		return
	undo_redo.create_action(action, merge, context)
	for change: Array in changes:
		undo_redo.add_do_property(change[0], change[1], change[2])
		undo_redo.add_undo_property(change[0], change[1], change[0].get(change[1]))
	undo_redo.commit_action()
