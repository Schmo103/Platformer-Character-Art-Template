@tool
extends SubViewportContainer
## The designer's live preview: the character on a patch of ground, with zoom, pan,
## a bone overlay, puppet mode and keyboard-driven playground mode.
##
## Scroll to zoom, drag with the middle or right mouse button to pan.
## In edit mode the character holds its rest pose and is worked on with the [member tool]:
## dragging its bones, shapes or ink marks, pushing its shapes around, painting and erasing.
## The pen draws lines for whoever asks for them, whatever the tool.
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

## Emitted when the preview is paused or goes on.
signal paused_changed
## Emitted when the mode, the tool or anything else about how the preview is used changes.
signal state_changed
## Emitted when an animation started with [method play_clip] is over and does not repeat.
signal clip_finished(clip: ActionClip)
## Emitted when the brush should get wider or narrower.
signal brush_resized(factor: float)
## Emitted when the key of a tool is pressed in edit mode.
signal tool_key_pressed(key: Key)

enum Mode { PUPPET, PLAYGROUND }
## What the mouse does in edit mode.
enum Tool { SELECT, MARKS, PUSH, PAINT, ERASE }

const PuppetDriver: GDScript = preload(
	"res://addons/character_designer/editor/preview/puppet_driver.gd"
)
const PlaygroundDriver: GDScript = preload(
	"res://addons/character_designer/editor/preview/playground_driver.gd"
)
const ClipDriver: GDScript = preload(
	"res://addons/character_designer/editor/preview/clip_driver.gd"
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
const BrushLayer: GDScript = preload(
	"res://addons/character_designer/editor/preview/brush_layer.gd"
)
const PushLayer: GDScript = preload("res://addons/character_designer/editor/preview/push_layer.gd")
const PartSurface: GDScript = preload(
	"res://addons/character_designer/editor/tools/part_surface.gd"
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
const MAX_ZOOM: float = 40.0
## How much of the preview a framed part fills.
const FRAME_SHARE: float = 0.7
const BRUSH_STEP: float = 1.15
const FRAME_TIME: float = 1.0 / 60.0
## How quickly the view follows a character that is moved by an animation.
const FOLLOW_SPEED: float = 9.0

## Which way the character is driven.
var mode: Mode = Mode.PUPPET:
	set(value):
		mode = value
		stop_clip()
		_apply_mode()
		state_changed.emit()
## Stops time in the preview.
var paused: bool = false:
	set(value):
		if value != paused:
			paused = value
			paused_changed.emit()
## How fast time goes in the preview. 1 is as in the game.
var playback_speed: float = 1.0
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
		if value:
			stop_clip()
		_apply_mode()
		state_changed.emit()
## What the mouse does in edit mode.
var tool: Tool = Tool.SELECT:
	set(value):
		tool = value
		if _brush != null:
			_brush.cancel()
		_apply_mode()
		state_changed.emit()
## Hides every part but the selected one in edit mode.
var show_alone: bool = false:
	set(value):
		show_alone = value
		_apply_solo()
		state_changed.emit()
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
			_push.undo_redo = value
## Drives puppet mode. Set its state, speed and facing from outside.
var puppet: RefCounted = PuppetDriver.new()

var _viewport: SubViewport
var _camera: Camera2D
var _terrain: Node2D
var _character: ProceduralCharacter2D
var _overlay: Node2D
var _gizmos: Node2D
var _mark_handles: Node2D
var _push: Node2D
var _brush: Node2D
var _pen: Node2D
var _pen_hint: String = ""
var _selected_part: BodyPart
var _references_behind: Node2D
var _references_in_front: Node2D
var _dragged_reference: ReferenceImage
var _drag_offset: Vector2
var _drag_start: Vector2
var _playground: RefCounted = PlaygroundDriver.new()
var _clips: RefCounted = ClipDriver.new()
## How far the view has followed the character away from where it stands in puppet mode.
var _followed: Vector2 = Vector2.ZERO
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
	_clips.character = _character
	_clips.finished.connect(clip_finished.emit)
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
	_push = PushLayer.new()
	_push.character = _character
	_push.undo_redo = undo_redo
	_push.z_index = 101
	_push.part_clicked.connect(part_clicked.emit)
	_viewport.add_child(_push)
	_brush = BrushLayer.new()
	_brush.z_index = 101
	_viewport.add_child(_brush)
	_pen = PenLayer.new()
	_pen.z_index = 102
	_pen.put_away.connect(_on_pen_put_away)
	_viewport.add_child(_pen)
	_camera = Camera2D.new()
	# The character moves on physics frames. Godot warns if the camera does not match.
	_camera.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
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
	_push.part = resource as FilledPart
	_selected_part = resource as BodyPart
	_apply_solo()


## Shows the points of [param mark], a detail of the selected part, or of none for null.
func select_mark(mark: PartDetail) -> void:
	_mark_handles.mark = mark


## Returns the brush used by [constant Tool.PAINT] and [constant Tool.ERASE], a node with
## preview/brush_layer.gd.
func get_brush() -> Node2D:
	return _brush


## Returns the brush used by [constant Tool.PUSH], a node with preview/push_layer.gd.
func get_push() -> Node2D:
	return _push


## Fills the view with [param part], or with the whole character for null.
func frame(part: BodyPart) -> void:
	var points: PackedVector2Array = []
	for shown: BodyPart in _character.definition.parts:
		if shown != null and (part == null or shown == part):
			points.append_array(
				PartSurface.transform_of(_character, shown) * PartSurface.outline_of(shown)
			)
	var bounds: Rect2 = PartSurface.bounds_of(points)
	if not bounds.has_area():
		return
	var fit: Vector2 = size * FRAME_SHARE / bounds.size
	_zoom = clampf(minf(fit.x, fit.y), MIN_ZOOM, MAX_ZOOM)
	_pan = bounds.get_center()


## Plays [param clip] on the character, turned on or not. With [param repeat] it starts over
## until [method stop_clip].
func play_clip(clip: ActionClip, repeat: bool = false) -> void:
	paused = false
	_start_clip(clip, repeat)


## Shows the character [param time] seconds into [param clip] and pauses there.
func show_moment(clip: ActionClip, time: float, repeat: bool = false) -> void:
	var is_further: bool = _clips.clip == clip and _character.get_action() == clip
	if not is_further or not paused or time < _character.get_action_time():
		_start_clip(clip, repeat)
	_character.release_action(true)
	paused = true
	# Twice the frames it takes, in case the character has no body to move yet.
	for frame: int in 1 + ceili(2.0 * time / clip.speed / FRAME_TIME):
		_tick(FRAME_TIME)
		if _character.get_action() != clip or _character.get_action_time() >= time:
			break
	_followed = _clips.offset


## Shows the character in [param state], out of edit mode and the playground.
func show_state(state: PuppetDriver.State) -> void:
	if edit_mode:
		edit_mode = false
	if mode != Mode.PUPPET:
		mode = Mode.PUPPET
	stop_clip()
	puppet.state = state
	paused = false


func stop_clip() -> void:
	_clips.stop()
	_followed = Vector2.ZERO


## Returns the animation being shown, also in the short rest before it starts over, or null.
func get_clip() -> ActionClip:
	return _clips.clip


func _start_clip(clip: ActionClip, repeat: bool) -> void:
	_clips.start(clip, repeat, _playground.position if mode == Mode.PLAYGROUND else Vector2.ZERO)
	_followed = _clips.offset


## Returns the character shown.
func get_character() -> ProceduralCharacter2D:
	return _character


## Lets the user draw over the character in edit mode. [param on_drawn] is called with the
## corner points of every line, in the preview's world, until [method put_pen_down]. With
## [param closed] the lines are loops. [param hint] tells the user what to draw.
func pick_pen_up(on_drawn: Callable, closed: bool, hint: String) -> void:
	_pen.pick_up(on_drawn, closed)
	_pen_hint = hint
	mouse_default_cursor_shape = CURSOR_CROSS
	state_changed.emit()


## Returns what the user is asked to draw with the pen.
func get_pen_hint() -> String:
	return _pen_hint


func is_pen_held() -> bool:
	return _pen.is_held()


func put_pen_down() -> void:
	if _pen.is_held():
		_pen.put_down()


func _on_pen_put_away() -> void:
	mouse_default_cursor_shape = CURSOR_ARROW
	pen_put_down.emit()
	state_changed.emit()


## Advances the preview by exactly one frame. Used for frame stepping while paused.
func step_frame() -> void:
	_tick(FRAME_TIME)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or paused:
		return
	_tick(minf(delta, 0.1) * playback_speed)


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
		_update_puppet(delta, definition.motion_set)
	else:
		_update_playground(delta, definition.motion_set)
	_camera.zoom = Vector2(_zoom, _zoom)
	_character.animate(delta)


func _update_puppet(delta: float, motion_set: MotionSet) -> void:
	var height: float = 0.0
	if _clips.needs_whole_body():
		puppet.stand(_character.motion)
	else:
		puppet.update(delta, _character.motion, motion_set)
		height = puppet.get_height()
	_terrain.rolled += _character.motion.velocity.x * delta
	_clips.update(delta)
	if _clips.take_put_back():
		_followed = _clips.offset
	_character.position = _clips.offset + Vector2(0.0, -height)
	_followed = _followed.lerp(_clips.offset, 1.0 - exp(-FOLLOW_SPEED * delta))
	_camera.position = _pan + _followed


func _update_playground(delta: float, motion_set: MotionSet) -> void:
	_clips.update_time(delta)
	if _character.is_action_moving_body():
		var speed: Vector2 = _character.plan_action_velocity(delta)
		var flies: bool = _character.is_action_airborne()
		_playground.carry(delta, _terrain, speed, flies, _character.motion)
		_show_playground(delta)
		return
	var direction: float = 0.0
	if _keys.get(KEY_LEFT, false) or _keys.get(KEY_A, false):
		direction -= 1.0
	if _keys.get(KEY_RIGHT, false) or _keys.get(KEY_D, false):
		direction += 1.0
	var run: bool = _keys.get(KEY_SHIFT, false)
	var jump: bool = _keys.get(KEY_SPACE, false) or _keys.get(KEY_UP, false)
	_playground.update(delta, _terrain, motion_set, direction, run, jump, _character.motion)
	_show_playground(delta)


func _show_playground(delta: float) -> void:
	_character.position = _playground.position
	_camera.position = _camera.position.lerp(_playground.position + _pan, 1.0 - exp(-6.0 * delta))


func _apply_mode() -> void:
	if _terrain == null:
		return
	_gizmos.visible = edit_mode and tool == Tool.SELECT
	_mark_handles.visible = edit_mode and tool == Tool.MARKS
	_push.visible = edit_mode and tool == Tool.PUSH
	_brush.visible = edit_mode and tool in [Tool.PAINT, Tool.ERASE]
	_apply_solo()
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


func _apply_solo() -> void:
	if _character == null:
		return
	_character.only_part = _selected_part if show_alone and edit_mode else null


## Returns the node that handles the mouse for the [member tool].
func _tool_node() -> Node2D:
	match tool:
		Tool.MARKS:
			return _mark_handles
		Tool.PUSH:
			return _push
		Tool.PAINT, Tool.ERASE:
			return _brush
	return _gizmos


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
		if _pen.handle_mouse(event, world) or _tool_node().handle_mouse(event, world):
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
	elif event is InputEventKey and mode == Mode.PLAYGROUND and not edit_mode:
		var key: InputEventKey = event as InputEventKey
		_keys[key.physical_keycode] = key.pressed
		accept_event()
	elif event is InputEventKey and edit_mode and event.is_pressed():
		var pressed: InputEventKey = event as InputEventKey
		if pressed.get_modifiers_mask() != 0:
			return
		if pressed.keycode == KEY_BRACKETLEFT or pressed.keycode == KEY_BRACKETRIGHT:
			brush_resized.emit(
				BRUSH_STEP if pressed.keycode == KEY_BRACKETRIGHT else 1.0 / BRUSH_STEP
			)
			accept_event()
		elif not pressed.echo:
			tool_key_pressed.emit(pressed.keycode)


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
	var steps: int = 0
	if button.button_index == MOUSE_BUTTON_WHEEL_UP:
		steps = 1
	elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		steps = -1
	if steps == 0:
		return
	accept_event()
	if edit_mode and button.shift_pressed:
		brush_resized.emit(pow(BRUSH_STEP, steps))
		return
	var before: float = _zoom
	_zoom = clampf(_zoom * pow(1.1, steps), MIN_ZOOM, MAX_ZOOM)
	if edit_mode:
		# Keeps what is under the mouse in place, so that details are easy to zoom in on.
		_pan += (button.position - size * 0.5) * (1.0 / before - 1.0 / _zoom)
