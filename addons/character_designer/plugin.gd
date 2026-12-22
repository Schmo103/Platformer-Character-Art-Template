@tool
extends EditorPlugin
## Registers the Character Designer as a main-screen tab next to 2D, 3D and Script.

const DESIGNER_SCREEN_SCENE: PackedScene = preload(
	"res://addons/character_designer/editor/designer_screen.tscn"
)

var _designer_screen: Control


func _enter_tree() -> void:
	_designer_screen = DESIGNER_SCREEN_SCENE.instantiate() as Control
	_designer_screen.undo_redo = get_undo_redo()
	EditorInterface.get_editor_main_screen().add_child(_designer_screen)
	_make_visible(false)


func _exit_tree() -> void:
	if is_instance_valid(_designer_screen):
		_designer_screen.queue_free()
	_designer_screen = null


func _has_main_screen() -> bool:
	return true


func _make_visible(visible: bool) -> void:
	if is_instance_valid(_designer_screen):
		_designer_screen.visible = visible


func _get_plugin_name() -> String:
	return "Character"


func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_editor_theme().get_icon(&"Skeleton2D", &"EditorIcons")
