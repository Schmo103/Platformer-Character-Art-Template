@tool
extends SubViewportContainer
## The designer's live preview: the character on a patch of ground, with zoom, pan,
## a bone overlay, puppet mode and keyboard-driven playground mode.
##
## Scroll to zoom, drag with the middle or right mouse button to pan.
## In edit mode the character holds its rest pose and its bones and shapes can be dragged,
## or its ink marks while [member inking], or drawn on with the pen.
## In playground mode click the preview, then use the arrow keys, Shift to run and Space to jump.
## Alt+drag a reference picture to move it. Drop image files from the FileSystem dock to
## add them as references.

## Emitted when a shape is clicked in edit mode.
signal part_clicked(part: BodyPart)
## Emitted when an ink mark is clicked while inking, or null when the click missed them all.
signal mark_clicked(mark: PartDetail)
## Emitted when whoever drew with the pen has to stop.
signal pen_put_down
## Emitted when a reference picture is clicked in pick mode. [param at] is in screen space.
signal color_picked(color: Color, at: Vector2)
## Emitted when image files are dropped on the preview.
signal images_dropped(paths: PackedStringArray)

enum Mode { PUPPET, PLAYGROUND }

const PuppetDriver: GDScript = preload(
	"res://addons/character_designer/editor/preview/puppet_driver.gd"
)
const PlaygroundDriver: GDScript = preload(
	"res://addons/character_designer/editor/preview/playground_driver.gd"
)
const PlaygroundTerrain: GDScript = preload(
	"res://addons/character_designer/editor/preview/playground_terrain.gd"
)
const EditGizmos: GDScript = preload(
	"res://addons/character_designer/editor/preview/edit_gizmos.gd"
)
const MarkHandles: GDScript = preload(
	"res://addons/character_designer/editor/preview/mark_handles.gd"
)
const PenLayer: GDScript = preload("res://addons/character_designer/editor/preview/pen_layer.gd")
const BoneOverlay: GDScript = preload(
	"res://addons/character_designer/editor/preview/bone_overlay.gd"
)
const ReferenceLayer: GDScript = preload(
	"res://addons/character_designer/editor/preview/reference_layer.gd"
)
const IMAGE_EXTENSIONS: PackedStringArray = ["png", "jpg", "jpeg", "webp", "svg", "bmp", "tga"]
const MIN_ZOOM: float = 0.5
const MAX_ZOOM: float = 12.0
const FRAME_TIME: float = 1.0 / 60.0

## Which way the character is driven.
var mode: Mode = Mode.PUPPET:
	set(value):
		mode = value
		_apply_mode()
## Stops time in the preview.
var paused: bool = false
## Shows the bones over the character.
var show_bones: bool = true:
	set(value):
		show_bones = value
		if _overlay != null:
			_overlay.visible = value and not edit_mode
## Holds the rest pose and shows handles for dragging bones and shape points.
var edit_mode: bool = false:
	set(value):
		edit_mode = value
		_apply_mode()
## In edit mode, shows handles for ink marks instead of bones and shapes.
var inking: bool = false:
	set(value):
		inking = value
		_apply_mode()
## The next click on a reference picture picks its color instead of editing.
var pick_mode: bool = false:
	set(value):
		pick_mode = value
		mouse_default_cursor_shape = CURSOR_CROSS if value else CURSOR_ARROW
## Undo history for handle drags.
var undo_redo: EditorUndoRedoManager:
	set(value):
		undo_redo = value
		if _gizmos != null:
			_gizmos.undo_redo = value
			_mark_handles.undo_redo = value
## Drives puppet mode. Set its state, speed and facing from outside.
var puppet: RefCounted = PuppetDriver.new()

var _viewport: SubViewport
var _camera: Camera2D
var _terrain: Node2D
var _character: ProceduralCharacter2D
var _overlay: Node2D
var _gizmos: Node2D
var _mark_handles: Node2D
var _pen: Node2D
var _references_behind: Node2D
var _references_in_front: Node2D
var _dragged_reference: ReferenceImage
var _drag_offset: Vector2
var _drag_start: Vector2
var _playground: RefCounted = PlaygroundDriver.new()
var _keys: Dictionary[Key, bool] = {}
var _pan: Vector2 = Vector2(0, -45)
var _zoom: float = 3.0


func _ready() -> void:
	stretch = true
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_viewport = SubViewport.new()
	_viewport.handle_input_locally = false
	add_child(_viewport)
	_terrain = PlaygroundTerrain.new()
	_terrain.z_index = -100
	_viewport.add_child(_terrain)
	_references_behind = ReferenceLayer.new()
	_references_behind.z_index = -50
	_viewport.add_child(_references_behind)
	_character = ProceduralCharacter2D.new()
	_character.auto_animate = false
	_character.ground_probe_override = _terrain.probe
	_viewport.add_child(_character)
	_references_in_front = ReferenceLayer.new()
	_references_in_front.front = true
	_references_in_front.z_index = 99
	_viewport.add_child(_references_in_front)
	_overlay = BoneOverlay.new()
	_overlay.character = _character
	_overlay.z_index = 100
	_viewport.add_child(_overlay)
	_gizmos = EditGizmos.new()
	_gizmos.character = _character
	_gizmos.undo_redo = undo_redo
	_gizmos.z_index = 101
	_gizmos.part_clicked.connect(part_clicked.emit)
	_viewport.add_child(_gizmos)
	_mark_handles = MarkHandles.new()
	_mark_handles.character = _character
	_mark_handles.undo_redo = undo_redo
	_mark_handles.z_index = 101
	_mark_handles.part_clicked.connect(part_clicked.emit)
	_mark_handles.mark_clicked.connect(mark_clicked.emit)
	_viewport.add_child(_mark_handles)
	_pen = PenLayer.new()
	_pen.z_index = 102
	_pen.put_away.connect(_on_pen_put_away)
	_viewport.add_child(_pen)
	_camera = Camera2D.new()
	_viewport.add_child(_camera)
	_camera.make_current()
	_apply_mode()
	focus_exited.connect(func() -> void: _keys.clear())


## Shows [param definition] in the preview.
func set_definition(definition: CharacterDefinition) -> void:
	_character.definition = definition
	_references_behind.definition = definition
	_references_in_front.definition = definition


## Highlights [param resource] if it is a bone, or shows its points if it is a shape.
func set_selected(resource: Resource) -> void:
	_overlay.selected_bone = resource.name if resource is BoneDefinition else &""
	_gizmos.selected_shape = resource as ShapePart
	_gizmos.selected_cloth = resource as ClothPart
	_mark_handles.part = resource as FilledPart


## Shows the points of [param mark], a detail of the selected part, or of none for null.
func select_mark(mark: PartDetail) -> void:
	_mark_handles.mark = mark


## Returns the character shown.
func get_character() -> ProceduralCharacter2D:
	return _character


## Lets the user draw over the character in edit mode. [param on_drawn] is called with the
## corner points of every line, in the preview's world, until [method put_pen_down]. With
## [param closed] the lines are loops.
func pick_pen_up(on_drawn: Callable, closed: bool) -> void:
	_pen.pick_up(on_drawn, closed)
	mouse_default_cursor_shape = CURSOR_CROSS


func put_pen_down() -> void:
	if _pen.is_held():
		_pen.put_down()


func _on_pen_put_away() -> void:
	mouse_default_cursor_shape = CURSOR_ARROW
	pen_put_down.emit()


## Advances the preview by exactly one frame. Used for frame stepping while paused.
func step_frame() -> void:
	_tick(FRAME_TIME)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or paused:
		return
	_tick(minf(delta, 0.1))


func _tick(delta: float) -> void:
	var definition: CharacterDefinition = _character.definition
	if definition == null or definition.motion_set == null:
		return
	if edit_mode:
		_character.position = Vector2.ZERO
		_camera.position = _pan
		_camera.zoom = Vector2(_zoom, _zoom)
		_character.show_rest_pose()
		return
	if mode == Mode.PUPPET:
		puppet.update(delta, _character.motion, definition.motion_set)
		_character.position = Vector2(0.0, -puppet.get_height())
		_camera.position = _pan
	else:
		_update_playground(delta, definition.motion_set)
	_camera.zoom = Vector2(_zoom, _zoom)
	_character.animate(delta)


func _update_playground(delta: float, motion_set: MotionSet) -> void:
	var direction: float = 0.0
	if _keys.get(KEY_LEFT, false) or _keys.get(KEY_A, false):
		direction -= 1.0
	if _keys.get(KEY_RIGHT, false) or _keys.get(KEY_D, false):
		direction += 1.0
	var run: bool = _keys.get(KEY_SHIFT, false)
	var jump: bool = _keys.get(KEY_SPACE, false) or _keys.get(KEY_UP, false)
	_playground.update(delta, _terrain, motion_set, direction, run, jump, _character.motion)
	_character.position = _playground.position
	_camera.position = _camera.position.lerp(_playground.position + _pan, 1.0 - exp(-6.0 * delta))


func _apply_mode() -> void:
	if _terrain == null:
		return
	_gizmos.visible = edit_mode and not inking
	_mark_handles.visible = edit_mode and inking
	if not edit_mode:
		put_pen_down()
	_overlay.visible = show_bones and not edit_mode
	if mode == Mode.PUPPET or edit_mode:
		_terrain.points = PlaygroundTerrain.FLAT_GROUND
		_character.position = Vector2.ZERO
	else:
		_terrain.points = PlaygroundTerrain.PLAYGROUND
		_playground.reset(-450.0, _terrain)
		_camera.position = _playground.position + _pan


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return not _dropped_images(data).is_empty()


func _drop_data(_at: Vector2, data: Variant) -> void:
	images_dropped.emit(_dropped_images(data))


func _dropped_images(data: Variant) -> PackedStringArray:
	var images: PackedStringArray = []
	if data is Dictionary and data.get("type") == "files":
		for path: String in data.get("files", []):
			if IMAGE_EXTENSIONS.has(path.get_extension().to_lower()):
				images.append(path)
	return images


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse and _handle_reference_mouse(event as InputEventMouse):
		grab_focus()
		accept_event()
		return
	if edit_mode and event is InputEventMouse:
		var world: Vector2 = _to_world((event as InputEventMouse).position)
		var handles: Node2D = _mark_handles if inking else _gizmos
		if _pen.handle_mouse(event, world) or handles.handle_mouse(event, world):
			grab_focus()
			accept_event()
			return
	if event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		if motion.button_mask & (MOUSE_BUTTON_MASK_MIDDLE | MOUSE_BUTTON_MASK_RIGHT):
			_pan -= motion.relative / _zoom
			accept_event()
	elif event is InputEventKey and mode == Mode.PLAYGROUND:
		var key: InputEventKey = event as InputEventKey
		_keys[key.physical_keycode] = key.pressed
		accept_event()


## Picks colors in pick mode and moves pictures with Alt+drag. Returns true if used.
func _handle_reference_mouse(event: InputEventMouse) -> bool:
	var world: Vector2 = _to_world(event.position)
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed and pick_mode:
			var color: Color = _references_in_front.color_at(world)
			if color.a > 0.0:
				pick_mode = false
				color_picked.emit(color, get_screen_position() + event.position)
			return true
		if button.pressed and button.alt_pressed:
			_dragged_reference = _references_in_front.reference_at(world)
			if _dragged_reference != null:
				_drag_start = _dragged_reference.position
				_drag_offset = _drag_start - world
			return _dragged_reference != null
		if not button.pressed and _dragged_reference != null:
			_commit_reference_move()
			return true
	if event is InputEventMouseMotion and _dragged_reference != null:
		_dragged_reference.position = (world + _drag_offset).round()
		return true
	return false


func _commit_reference_move() -> void:
	var moved: ReferenceImage = _dragged_reference
	_dragged_reference = null
	if undo_redo == null:
		return
	undo_redo.create_action("Move reference picture", UndoRedo.MERGE_DISABLE, moved)
	undo_redo.add_do_property(moved, &"position", moved.position)
	undo_redo.add_undo_property(moved, &"position", _drag_start)
	undo_redo.commit_action()


func _to_world(screen: Vector2) -> Vector2:
	return _viewport.get_canvas_transform().affine_inverse() * screen


func _handle_mouse_button(button: InputEventMouseButton) -> void:
	if button.pressed:
		grab_focus()
	if not button.pressed:
		return
	if button.button_index == MOUSE_BUTTON_WHEEL_UP:
		_zoom = clampf(_zoom * 1.1, MIN_ZOOM, MAX_ZOOM)
		accept_event()
	elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_zoom = clampf(_zoom / 1.1, MIN_ZOOM, MAX_ZOOM)
		accept_event()
