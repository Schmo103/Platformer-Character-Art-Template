class_name ChangeRelay
extends RefCounted
## Forwards the [signal Resource.changed] signal of child resources to a parent resource.
##
## A [CharacterDefinition] holds a rig, parts and a palette. When any of them is edited,
## the character must know so it can redraw. Container resources call [method relink]
## from their setters so changes bubble up to the top.


## Stops forwarding from [param old_items] and starts forwarding from [param new_items].
static func relink(listener: Resource, old_items: Array, new_items: Array) -> void:
	var forward: Callable = listener.emit_changed
	for item: Resource in old_items:
		if item != null and item.changed.is_connected(forward):
			item.changed.disconnect(forward)
	for item: Resource in new_items:
		if item != null and not item.changed.is_connected(forward):
			item.changed.connect(forward)
