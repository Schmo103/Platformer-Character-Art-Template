extends Node2D
## The test level. Chooses which character the player uses.
##
## In the Inspector, set [member start_character] and add folders to [member character_folders];
## every character saved in those folders (and their subfolders) can be loaded.
## While playing, press Tab for the next character or 1 to 9 to pick one.

## Character to start with. Leave empty to start with the first one found.
@export var start_character: CharacterDefinition
## Folders searched for saved characters.
@export var character_folders: PackedStringArray = [
	"res://characters", "res://addons/character_designer/presets"
]

var _characters: Array[CharacterDefinition] = []
var _current: int = 0

@onready var _character: ProceduralCharacter2D = $Player/Character
@onready var _name_label: Label = $CharacterName


func _ready() -> void:
	for folder: String in character_folders:
		_collect_characters(folder)
	if start_character != null and not _characters.has(start_character):
		_characters.push_front(start_character)
	_show(maxi(_characters.find(start_character), 0))


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or _characters.is_empty():
		return
	if key.keycode == KEY_TAB:
		_show((_current + 1) % _characters.size())
	elif key.keycode >= KEY_1 and key.keycode <= KEY_9:
		var index: int = key.keycode - KEY_1
		if index < _characters.size():
			_show(index)


func _show(index: int) -> void:
	if _characters.is_empty():
		_name_label.text = "No characters found"
		return
	_current = index
	_character.definition = _characters[index]
	_name_label.text = (
		"Character %d of %d: %s    (Tab or 1-%d to switch)"
		% [index + 1, _characters.size(), _characters[index].display_name, _characters.size()]
	)


func _collect_characters(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for file: String in DirAccess.get_files_at(folder):
		var path: String = folder.path_join(file.trim_suffix(".remap"))
		if path.get_extension() != "tres":
			continue
		var loaded: CharacterDefinition = load(path) as CharacterDefinition
		if loaded != null and not _characters.has(loaded):
			_characters.append(loaded)
	for subfolder: String in DirAccess.get_directories_at(folder):
		_collect_characters(folder.path_join(subfolder))
