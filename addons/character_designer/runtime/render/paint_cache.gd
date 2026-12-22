class_name PaintCache
extends RefCounted
## Remembers painted parts, so that nothing is painted twice: not when a slider changes only
## some of a character's parts, and not when a second character like the first appears.

## Most results kept. The oldest go first.
const ROOM: int = 1500

static var _kept: Dictionary[Array, RefCounted] = {}
## Names of the saved settings of each kind of resource.
static var _setting_names: Dictionary[Script, PackedStringArray] = {}


## Returns what [param make] returns, or what it returned before for the same [param look].
## That has to hold everything the result depends on. Do not change the result: others use
## it too.
static func fetch(look: Array, make: Callable) -> RefCounted:
	var found: RefCounted = _kept.get(look)
	if found != null:
		return found
	var made: RefCounted = make.call()
	_kept[look] = made
	if _kept.size() > ROOM:
		for oldest: Array in _kept:
			_kept.erase(oldest)
			break
	return made


## Returns the values of all saved settings of [param resource], for use in a look.
static func settings_of(resource: Resource) -> Array:
	var script: Script = resource.get_script()
	if not _setting_names.has(script):
		var names: PackedStringArray = []
		for property: Dictionary in script.get_script_property_list():
			if property["usage"] & PROPERTY_USAGE_STORAGE:
				names.append(property["name"])
		_setting_names[script] = names
	var values: Array = []
	for setting: String in _setting_names[script]:
		values.append(resource.get(setting))
	return values
