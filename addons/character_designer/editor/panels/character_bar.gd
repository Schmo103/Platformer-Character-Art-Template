@tool
extends "res://addons/character_designer/editor/panels/labeled_panel.gd"
## The bar for the character as a file: start a new one, open, save, and its name.

## Emitted when a new character should start as a copy of the preset at [param path].
signal new_requested(path: String)
signal open_requested
signal save_requested

const PRESET_FOLDER: String = "res://addons/character_designer/presets/"

var _presets: Dictionary[String, String] = {}
var _new_menu: MenuButton
var _name_label: Label


func _init() -> void:
	super("Character", true)
	_new_menu = MenuButton.new()
	_new_menu.text = "New from preset"
	_new_menu.flat = false
	_new_menu.about_to_popup.connect(_fill_new_menu)
	_new_menu.get_popup().index_pressed.connect(_on_new_pressed)
	content.add_child(_new_menu)
	add_button(content, "Open", "Open a saved character.", open_requested.emit)
	add_button(content, "Save", "Save the character and its files.", save_requested.emit)
	_name_label = Label.new()
	_name_label.mouse_filter = Control.MOUSE_FILTER_STOP
	content.add_child(_name_label)


## Shows the name of [param definition], and its file as a tooltip.
func show_name(definition: CharacterDefinition) -> void:
	var is_saved: bool = definition.resource_path != ""
	_name_label.text = definition.display_name + ("" if is_saved else " (not saved yet)")
	_name_label.tooltip_text = definition.resource_path


func _fill_new_menu() -> void:
	var popup: PopupMenu = _new_menu.get_popup()
	popup.clear()
	_presets.clear()
	for folder: String in DirAccess.get_directories_at(PRESET_FOLDER):
		for file: String in DirAccess.get_files_at(PRESET_FOLDER + folder):
			var path: String = PRESET_FOLDER.path_join(folder).path_join(file)
			if file.get_extension() == "tres" and load(path) is CharacterDefinition:
				_presets[folder.capitalize()] = path
	for label: String in _presets:
		popup.add_item(label)


func _on_new_pressed(index: int) -> void:
	new_requested.emit(_presets[_new_menu.get_popup().get_item_text(index)])
