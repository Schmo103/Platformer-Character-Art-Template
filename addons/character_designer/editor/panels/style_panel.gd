@tool
extends VBoxContainer
## Picks the [ArtStyle] a character is drawn in. The preview changes right away, and every
## choice can be undone.

## Emitted when a style should be shown in the Inspector.
signal resource_selected(resource: Resource)

## Folders searched for saved styles.
const STYLE_FOLDERS: PackedStringArray = [
	"res://addons/character_designer/presets/styles", "res://characters/styles"
]
const NO_STYLE: String = "As painted"
const NO_STYLE_HINT: String = "No shader: parts are drawn just as they are painted."

## Undo history to record changes in. Without one, changes are made directly.
var undo_redo: EditorUndoRedoManager

var _definition: CharacterDefinition
var _list: VBoxContainer
var _customize: Button


func _ready() -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_customize = Button.new()
	_customize.text = "Customize"
	_customize.tooltip_text = (
		"Gives this character its own copy of the style and opens it in the Inspector.\n"
		+ "The shader's settings are under Finish > Shader Parameters."
	)
	_customize.pressed.connect(_customize_style)
	add_child(_customize)
	_refresh()


## Shows the styles for [param definition], with its own one pressed.
func set_definition(definition: CharacterDefinition) -> void:
	if _definition != null and _definition.changed.is_connected(_refresh):
		_definition.changed.disconnect(_refresh)
	_definition = definition
	if _definition != null:
		_definition.changed.connect(_refresh)
	_refresh()


## Returns every saved style in [constant STYLE_FOLDERS].
static func find_styles() -> Array[ArtStyle]:
	var styles: Array[ArtStyle] = []
	for folder: String in STYLE_FOLDERS:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for file: String in DirAccess.get_files_at(folder):
			var path: String = folder.path_join(file.trim_suffix(".remap"))
			if path.get_extension() != "tres":
				continue
			var style: ArtStyle = load(path) as ArtStyle
			if style != null:
				styles.append(style)
	return styles


## Draws the character in [param style] as one undo step. Null draws it as painted.
func choose_style(style: ArtStyle) -> void:
	if _definition == null or _definition.style == style:
		return
	if undo_redo == null:
		_definition.style = style
		return
	undo_redo.create_action("Change art style", UndoRedo.MERGE_DISABLE, _definition)
	undo_redo.add_do_property(_definition, &"style", style)
	undo_redo.add_undo_property(_definition, &"style", _definition.style)
	undo_redo.commit_action()


func _refresh() -> void:
	if not is_node_ready():
		return
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var current: ArtStyle = _definition.style if _definition != null else null
	var styles: Array[ArtStyle] = find_styles()
	if current != null and not styles.has(current):
		styles.push_front(current)
	_add_choice(null, NO_STYLE, NO_STYLE_HINT)
	for style: ArtStyle in styles:
		_add_choice(style, style.display_name, style.description)
	_customize.disabled = current == null


func _add_choice(style: ArtStyle, title: String, hint: String) -> void:
	var button: Button = Button.new()
	button.text = title
	button.toggle_mode = true
	button.button_pressed = _definition != null and _definition.style == style
	button.disabled = _definition == null
	button.pressed.connect(_on_choice_pressed.bind(style))
	_list.add_child(button)
	var label: Label = Label.new()
	label.text = hint
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.modulate.a = 0.7
	_list.add_child(label)


func _on_choice_pressed(style: ArtStyle) -> void:
	choose_style(style)
	# A second press on the current style would otherwise leave its button up.
	_refresh.call_deferred()


func _customize_style() -> void:
	var style: ArtStyle = _definition.style
	if STYLE_FOLDERS.has(style.resource_path.get_base_dir()):
		var copy: ArtStyle = style.duplicate()
		copy.finish = style.finish.duplicate()
		copy.display_name = "My %s" % style.display_name
		choose_style(copy)
		style = copy
	resource_selected.emit(style)
