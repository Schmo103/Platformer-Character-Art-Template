@tool
extends VBoxContainer
## Every animation of a character: click one to see it, tick the ones the character may use,
## and tune the selected one. Tuning gives the character its own version, so that others keep
## theirs. Every change can be undone.

## Emitted when an animation should be opened in the Inspector.
signal resource_selected(resource: Resource)

enum Column { ENABLED, NAME, NOTE }

const EditHistory: GDScript = preload(
	"res://addons/character_designer/editor/tools/edit_history.gd"
)
const PuppetDriver: GDScript = preload(
	"res://addons/character_designer/editor/preview/puppet_driver.gd"
)
const ClipTimeline: GDScript = preload(
	"res://addons/character_designer/editor/panels/clip_timeline.gd"
)
const LabeledPanel: GDScript = preload(
	"res://addons/character_designer/editor/panels/labeled_panel.gd"
)
const PanelRefresh: GDScript = preload(
	"res://addons/character_designer/editor/panels/panel_refresh.gd"
)
const WEAPON_FOLDER: String = "res://addons/character_designer/presets/weapons"
const KIND_NAMES: Dictionary[ActionClip.Kind, String] = {
	ActionClip.Kind.ATTACK: "Attacks",
	ActionClip.Kind.DEFENSE: "Guard",
	ActionClip.Kind.MOVEMENT: "Movement",
	ActionClip.Kind.CLIMBING: "Climbing",
	ActionClip.Kind.REACTION: "Getting hit",
	ActionClip.Kind.EMOTE: "Gestures",
}
const STATE_NAMES: Dictionary[int, String] = {
	PuppetDriver.State.IDLE: "Idle",
	PuppetDriver.State.WALK: "Walk",
	PuppetDriver.State.RUN: "Run",
	PuppetDriver.State.JUMP: "Jump",
	PuppetDriver.State.FALL: "Fall",
}
## The time after the last pose, worked out from [member ActionClip.length].
const SETTLE: StringName = &"settle"
## Settings with a slider: name, text, explanation.
const SETTINGS: Array[Array] = [
	[&"speed", "Speed", "How fast it plays."],
	[
		&"follow_through",
		"Follow-through",
		"How far the hips lead and the weapon trails. 0 moves everything together."
	],
	[SETTLE, "Settle time", "Seconds to go back to the stance after the last pose."],
	[&"next_from", "Next may start", "From this moment another animation may follow."],
	[&"strike_from", "Strike starts", "From here the weapon hits and leaves a streak."],
	[&"strike_to", "Strike ends", "Until here the weapon hits."],
	[&"loop_from", "Repeat from", "Start of the part that repeats while it is held."],
	[&"loop_to", "Repeat to", "End of the part that repeats while it is held."],
]
const STEP: float = 0.01
const OFF_COLOR: Color = Color(1.0, 1.0, 1.0, 0.45)
const PLAYING_COLOR: Color = Color(1.0, 0.82, 0.4)
## Wait after the last change of a setting before the animation starts over, in seconds.
const REPLAY_WAIT: float = 0.25

## Undo history to record changes in. Without one, changes are made directly.
var undo_redo: EditorUndoRedoManager
## The preview that plays the animations, a node with preview/preview_panel.gd.
var preview: SubViewportContainer:
	set(value):
		preview = value
		preview.clip_finished.connect(_on_clip_finished)

## Starts animations over when they end.
var repeat: bool = true:
	set(value):
		repeat = value
		if preview.get_clip() != null and not preview.paused and not _is_showing_all:
			play_selected()

var _definition: CharacterDefinition
## Updates this panel after the character has changed.
var _on_change: PanelRefresh = PanelRefresh.new(self, _refresh)
## The clips in the list, turned on or not.
var _clips: Array[ActionClip] = []
var _rows: Dictionary[StringName, TreeItem] = {}
var _group_rows: Dictionary[ActionClip.Kind, TreeItem] = {}
var _selected: ActionClip
## Animations left to show, while Play all is on.
var _show_queue: Array[ActionClip] = []
var _is_showing_all: bool = false
## Moment to show, asked for by dragging, or less than 0.
var _wanted_time: float = -1.0
var _replay_wait: float = 0.0
var _playing_row: TreeItem

var _weapon: OptionButton
var _weapons: Array[WeaponStyle] = []
var _list: BoxContainer
var _filter: LineEdit
var _all: CheckBox
var _tree: Tree
var _basics: PanelContainer
var _pace_row: Control
var _details: PanelContainer
var _title: Label
var _timeline: Control
var _sliders: Dictionary[StringName, HSlider] = {}
var _values: Dictionary[StringName, Label] = {}
var _setting_rows: Dictionary[StringName, Control] = {}
var _reset: Button


func _ready() -> void:
	_build_top()
	_build_list()
	_build_basics()
	_build_details()
	_refresh()


## Lists the animations of [param definition].
func set_definition(definition: CharacterDefinition) -> void:
	if _definition != null:
		_definition.changed.disconnect(_on_change.queue)
		_definition.actions_changed.disconnect(_refresh)
	_definition = definition
	stop()
	_select(null)
	if _definition != null:
		_definition.changed.connect(_on_change.queue)
		_definition.actions_changed.connect(_refresh)
	_refresh()


## Turns [param clips] on or off for the character as one undo step.
func set_enabled(clips: Array[ActionClip], on: bool) -> void:
	var disabled: Array[StringName] = _definition.disabled_actions.duplicate()
	for clip: ActionClip in clips:
		if on:
			disabled.erase(clip.id)
		elif not disabled.has(clip.id):
			disabled.append(clip.id)
	if disabled == _definition.disabled_actions:
		return
	var action: String = "Turn animations %s" % ("on" if on else "off")
	EditHistory.commit(
		undo_redo, action, _definition, [[_definition, &"disabled_actions", disabled]]
	)


## Plays [param clip] in the preview and shows its settings.
func show_clip(clip: ActionClip) -> void:
	_end_show()
	_select(clip)
	play_selected()


## Plays the selected animation from its start.
func play_selected() -> void:
	if _selected == null:
		return
	if preview.edit_mode:
		preview.edit_mode = false
	_replay_wait = 0.0
	preview.play_clip(_selected, repeat and not _is_showing_all)


## Plays every animation that is on, one after the other, or stops doing so.
func show_all() -> void:
	if _is_showing_all:
		stop()
		return
	_show_queue = _definition.get_actions()
	_is_showing_all = not _show_queue.is_empty()
	_show_next()


func is_showing_all() -> bool:
	return _is_showing_all


## Whether the selected animation has ended, so that playing means starting it over.
func is_over() -> bool:
	return _selected != null and preview.get_clip() == null


## Ends the animation. The character goes on standing or walking.
func stop() -> void:
	_end_show()
	_replay_wait = 0.0
	if preview != null:
		preview.stop_clip()


## Changes a setting of the selected animation, giving the character its own version first if
## it still uses the shared one. [param setting] is a name in [constant SETTINGS].
func change_setting(setting: StringName, value: float) -> void:
	if _selected == null:
		return
	var clip: ActionClip = _own_version(_selected)
	var property: StringName = &"length" if setting == SETTLE else setting
	EditHistory.commit(
		undo_redo,
		"Tune %s of %s" % [property, clip.display_name],
		_definition,
		[[clip, property, _value_for(clip, setting, value)]],
		UndoRedo.MERGE_ENDS
	)
	_replay_wait = REPLAY_WAIT


## Goes back to the version of the selected animation that every character shares.
func reset_selected() -> void:
	if _selected == null or not _definition.own_actions.has(_selected):
		return
	var others: Array[ActionClip] = _definition.own_actions.duplicate()
	others.erase(_selected)
	EditHistory.commit(
		undo_redo, "Reset animation", _definition, [[_definition, &"own_actions", others]]
	)
	_replay_wait = REPLAY_WAIT


## Holds the weapon in [param style], or fights with bare hands for null.
func choose_weapon(style: WeaponStyle) -> void:
	if style != _definition.weapon:
		EditHistory.commit(
			undo_redo, "Change weapon style", _definition, [[_definition, &"weapon", style]]
		)


func _process(delta: float) -> void:
	if preview == null or not is_visible_in_tree():
		return
	if _wanted_time >= 0.0 and _selected != null:
		preview.show_moment(_selected, _wanted_time, repeat)
		_wanted_time = -1.0
	if _replay_wait > 0.0:
		_replay_wait -= delta
		if _replay_wait <= 0.0:
			_show_change()
	_show_progress()


func _build_top() -> void:
	var weapon_row: HBoxContainer = HBoxContainer.new()
	add_child(weapon_row)
	var label: Label = Label.new()
	label.text = "Fights with"
	weapon_row.add_child(label)
	_weapon = OptionButton.new()
	_weapon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weapon.tooltip_text = (
		"How the weapon is held, and which attacks and guard come with it.\n"
		+ "Putting on a weapon in the Build tab picks this for you."
	)
	_weapon.item_selected.connect(func(index: int) -> void: choose_weapon(_weapons[index]))
	weapon_row.add_child(_weapon)
	var group: PanelContainer = LabeledPanel.new("Click one to play it")
	group.fill_height()
	add_child(group)
	_list = group.content
	var filter_row: HBoxContainer = HBoxContainer.new()
	_list.add_child(filter_row)
	_all = CheckBox.new()
	_all.tooltip_text = "Turn every animation on or off. The test game leaves out what is off."
	_all.pressed.connect(func() -> void: set_enabled(_clips, _all.button_pressed))
	filter_row.add_child(_all)
	_filter = LineEdit.new()
	_filter.placeholder_text = "Find"
	_filter.clear_button_enabled = true
	_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_filter.text_changed.connect(func(_text: String) -> void: _apply_filter())
	filter_row.add_child(_filter)


func _build_list() -> void:
	_tree = Tree.new()
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.custom_minimum_size.y = 140.0
	_tree.hide_root = true
	_tree.columns = Column.size()
	_tree.set_column_expand(Column.ENABLED, false)
	_tree.set_column_custom_minimum_width(Column.ENABLED, 56)
	_tree.set_column_expand(Column.NOTE, false)
	_tree.set_column_custom_minimum_width(Column.NOTE, 74)
	_tree.item_selected.connect(_on_row_selected)
	_tree.item_edited.connect(_on_row_ticked)
	_list.add_child(_tree)


## Makes the settings shown for walking and the other animations that are always on.
func _build_basics() -> void:
	_basics = LabeledPanel.new("Always on")
	add_child(_basics)
	_pace_row = HBoxContainer.new()
	_basics.content.add_child(_pace_row)
	var label: Label = Label.new()
	label.text = "Pace"
	_pace_row.add_child(label)
	var pace: HSlider = _make_slider(0.1, 1.5, 0.05)
	pace.value = 1.0
	pace.tooltip_text = "How fast the character walks or runs here. The game is not changed."
	pace.value_changed.connect(func(value: float) -> void: preview.puppet.speed_scale = value)
	_pace_row.add_child(pace)
	var hint: Label = Label.new()
	hint.text = "The Layers tab shapes how the character stands, walks, runs and jumps."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.modulate.a = 0.75
	_basics.content.add_child(hint)


func _build_details() -> void:
	_details = LabeledPanel.new("Tune the animation")
	add_child(_details)
	_title = Label.new()
	_title.theme_type_variation = &"HeaderSmall"
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_details.content.add_child(_title)
	_timeline = ClipTimeline.new()
	_timeline.scrubbed.connect(_on_scrubbed)
	_details.content.add_child(_timeline)
	for setting: Array in SETTINGS:
		_add_setting(setting[0], setting[1], setting[2])
	var row: HBoxContainer = HBoxContainer.new()
	_details.content.add_child(row)
	_reset = LabeledPanel.add_button(
		row, "Reset", "Go back to the version that every character shares.", reset_selected
	)
	LabeledPanel.add_button(
		row,
		"Edit poses in Inspector",
		"Gives this character its own version and opens its keys, one per pose.",
		_edit_poses
	)


func _add_setting(setting: StringName, text: String, tooltip: String) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	_details.content.add_child(row)
	var label: Label = Label.new()
	label.text = text
	label.tooltip_text = tooltip
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.custom_minimum_size.x = 130.0
	row.add_child(label)
	var slider: HSlider = _make_slider(0.0, 1.0, STEP)
	slider.tooltip_text = tooltip
	slider.value_changed.connect(func(value: float) -> void: change_setting(setting, value))
	row.add_child(slider)
	var number: Label = Label.new()
	number.custom_minimum_size.x = 48.0
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(number)
	_setting_rows[setting] = row
	_sliders[setting] = slider
	_values[setting] = number


func _make_slider(low: float, high: float, step: float) -> HSlider:
	var slider: HSlider = HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return slider


## Brings the list up to date. The rows are only made anew when there are other animations.
func _refresh() -> void:
	if not is_node_ready():
		return
	var known: Array[ActionClip] = []
	if _definition != null:
		known = _definition.get_actions(false)
	if known != _clips or _rows.is_empty():
		_clips = known
		_fill_list()
		_reselect()
	_fill_weapons()
	_show_enabled()


func _fill_list() -> void:
	_tree.clear()
	_rows.clear()
	_group_rows.clear()
	_playing_row = null
	var root: TreeItem = _tree.create_item()
	if _definition == null:
		return
	var basics: TreeItem = _tree.create_item(root)
	basics.set_text(Column.NAME, "Always on")
	basics.set_selectable(Column.NAME, false)
	for state: int in STATE_NAMES:
		var row: TreeItem = _tree.create_item(basics)
		row.set_text(Column.NAME, STATE_NAMES[state])
		row.set_metadata(Column.NAME, state)
		row.set_tooltip_text(Column.NAME, "Its shape is set in the Layers tab.")
		_lock_side_columns(row)
	for kind: ActionClip.Kind in KIND_NAMES:
		var clips: Array[ActionClip] = _clips_of(kind)
		if clips.is_empty():
			continue
		var group: TreeItem = _tree.create_item(root)
		_group_rows[kind] = group
		_add_tick(group)
		group.set_text(Column.NAME, KIND_NAMES[kind])
		group.set_selectable(Column.NAME, false)
		group.set_metadata(Column.ENABLED, clips)
		for clip: ActionClip in clips:
			_add_clip_row(group, clip)
	_apply_filter()


func _add_clip_row(group: TreeItem, clip: ActionClip) -> void:
	var row: TreeItem = _tree.create_item(group)
	var only_this: Array[ActionClip] = [clip]
	_rows[clip.id] = row
	_add_tick(row)
	row.set_metadata(Column.ENABLED, only_this)
	row.set_text(Column.NAME, clip.display_name)
	row.set_metadata(Column.NAME, clip)
	row.set_text_alignment(Column.NOTE, HORIZONTAL_ALIGNMENT_RIGHT)
	row.set_custom_color(Column.NOTE, OFF_COLOR)
	if _definition.own_actions.has(clip):
		row.set_text(Column.NOTE, "changed")
		row.set_tooltip_text(Column.NOTE, "This character has its own version.")
	elif clip.loops:
		row.set_text(Column.NOTE, "repeats")


func _add_tick(row: TreeItem) -> void:
	row.set_cell_mode(Column.ENABLED, TreeItem.CELL_MODE_CHECK)
	row.set_editable(Column.ENABLED, true)
	_lock_side_columns(row)


## Keeps a click on a tick or a note from playing the animation.
func _lock_side_columns(row: TreeItem) -> void:
	row.set_selectable(Column.ENABLED, false)
	row.set_selectable(Column.NOTE, false)


func _clips_of(kind: ActionClip.Kind) -> Array[ActionClip]:
	return _clips.filter(func(clip: ActionClip) -> bool: return clip.kind == kind)


func _fill_weapons() -> void:
	_weapons = [null]
	for file: String in DirAccess.get_files_at(WEAPON_FOLDER):
		var style: WeaponStyle = null
		if file.get_extension() == "tres":
			style = load(WEAPON_FOLDER.path_join(file)) as WeaponStyle
		if style != null and not _is_bare_hands(style):
			_weapons.append(style)
	var current: WeaponStyle = _definition.weapon if _definition != null else null
	if not _weapons.has(current):
		_weapons.append(current)
	_weapon.clear()
	for style: WeaponStyle in _weapons:
		_weapon.add_item(style.display_name if style != null else "Bare hands")
	_weapon.select(_weapons.find(current))


func _is_bare_hands(style: WeaponStyle) -> bool:
	return (
		_definition != null
		and _definition.motion_set != null
		and _definition.motion_set.bare_hands == style
	)


## Ticks what is on and dims what is off.
func _show_enabled() -> void:
	var count: int = 0
	for clip: ActionClip in _clips:
		var on: bool = _definition.is_action_enabled(clip)
		var row: TreeItem = _rows[clip.id]
		row.set_checked(Column.ENABLED, on)
		count += int(on)
		if on:
			row.clear_custom_color(Column.NAME)
		else:
			row.set_custom_color(Column.NAME, OFF_COLOR)
	for kind: ActionClip.Kind in _group_rows:
		var clips: Array[ActionClip] = _clips_of(kind)
		var on: int = clips.filter(_definition.is_action_enabled).size()
		var row: TreeItem = _group_rows[kind]
		row.set_checked(Column.ENABLED, on == clips.size())
		row.set_indeterminate(Column.ENABLED, on > 0 and on < clips.size())
		row.set_text(Column.NOTE, "%d of %d" % [on, clips.size()])
		row.set_text_alignment(Column.NOTE, HORIZONTAL_ALIGNMENT_RIGHT)
	_all.set_pressed_no_signal(count == _clips.size())
	_all.text = "%d of %d on" % [count, _clips.size()]


func _apply_filter() -> void:
	var wanted: String = _filter.text.strip_edges()
	for group: TreeItem in _tree.get_root().get_children():
		var found: bool = false
		for row: TreeItem in group.get_children():
			row.visible = wanted == "" or row.get_text(Column.NAME).containsn(wanted)
			found = found or row.visible
		group.visible = found


func _on_row_selected() -> void:
	var row: TreeItem = _tree.get_selected()
	var shown: Variant = row.get_metadata(Column.NAME) if row != null else null
	if shown is ActionClip:
		if shown != _selected or preview.get_clip() != shown:
			show_clip(shown)
	elif shown != null:
		stop()
		_select(null)
		preview.show_state(shown)
		_show_settings()


func _on_row_ticked() -> void:
	var row: TreeItem = _tree.get_edited()
	var clips: Array[ActionClip] = row.get_metadata(Column.ENABLED)
	set_enabled(clips, row.is_checked(Column.ENABLED))


func _select(clip: ActionClip) -> void:
	if _selected != null and _selected.changed.is_connected(_show_settings):
		_selected.changed.disconnect(_show_settings)
	_selected = clip
	if clip != null:
		clip.changed.connect(_show_settings)
	if is_node_ready():
		_mark_selected_row()
		_show_settings()


func _mark_selected_row() -> void:
	var row: TreeItem = _rows.get(_selected.id) if _selected != null else null
	if row == null or _tree.get_selected() == row:
		return
	_tree.set_block_signals(true)
	row.select(Column.NAME)
	_tree.set_block_signals(false)
	_tree.scroll_to_item(row)


## Selects the animation with the same id again after the list has changed.
func _reselect() -> void:
	if _selected == null:
		return
	var id: StringName = _selected.id
	var was_shown: bool = preview != null and preview.get_clip() == _selected
	var found: int = _clips.find_custom(func(clip: ActionClip) -> bool: return clip.id == id)
	_select(_clips[found] if found >= 0 else null)
	if was_shown and _selected == null:
		stop()
	elif was_shown:
		_replay_wait = REPLAY_WAIT


func _show_settings() -> void:
	_details.visible = _selected != null
	_basics.visible = _selected == null
	_timeline.clip = _selected
	if _selected == null:
		_pace_row.visible = (
			preview != null
			and preview.puppet.state in [PuppetDriver.State.WALK, PuppetDriver.State.RUN]
		)
		return
	_title.text = _selected.display_name
	_reset.disabled = not _definition.own_actions.has(_selected)
	_set_range(&"speed", 0.25, 2.5, _selected.speed)
	_set_range(&"follow_through", 0.0, 2.0, _selected.follow_through)
	var settling: float = _selected.length - _selected.lead_out()
	_set_range(SETTLE, 0.05, 1.5, settling)
	var next_from: float = _selected.next_from if _selected.next_from > 0.0 else _selected.length
	_set_range(&"next_from", STEP, _selected.length, next_from)
	_set_range(&"strike_from", 0.0, _selected.strike_to - STEP, _selected.strike_from)
	_set_range(&"strike_to", _selected.strike_from + STEP, _selected.length, _selected.strike_to)
	_set_range(&"loop_from", 0.0, _selected.loop_to - STEP, _selected.loop_from)
	_set_range(&"loop_to", _selected.loop_from + STEP, _selected.length, _selected.loop_to)
	for setting: StringName in [&"strike_from", &"strike_to"]:
		_setting_rows[setting].visible = _selected.strikes()
	for setting: StringName in [&"loop_from", &"loop_to"]:
		_setting_rows[setting].visible = _selected.loops


## Moves a slider. Its ends make room for values that were set in the Inspector.
func _set_range(setting: StringName, low: float, high: float, value: float) -> void:
	var slider: HSlider = _sliders[setting]
	slider.set_block_signals(true)
	slider.min_value = minf(low, value)
	slider.max_value = maxf(high, value)
	slider.value = value
	slider.set_block_signals(false)
	var is_time: bool = setting not in [&"speed", &"follow_through"]
	_values[setting].text = ("%.2f s" if is_time else "%.2f") % value


## Returns what to write into the clip when the slider of [param setting] is at [param value].
func _value_for(clip: ActionClip, setting: StringName, value: float) -> float:
	if setting == SETTLE:
		return clip.lead_out() + value
	if setting == &"next_from" and value >= clip.length - STEP * 0.5:
		return 0.0
	return value


## Returns the character's own version of [param clip], made now if there is none.
func _own_version(clip: ActionClip) -> ActionClip:
	if _definition.own_actions.has(clip):
		return clip
	var own: ActionClip = clip.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)
	var versions: Array[ActionClip] = _definition.own_actions.duplicate()
	versions.append(own)
	EditHistory.commit(
		undo_redo,
		"Give the character its own %s" % clip.display_name,
		_definition,
		[[_definition, &"own_actions", versions]]
	)
	return own


func _edit_poses() -> void:
	if _selected != null:
		resource_selected.emit(_own_version(_selected))


## Shows a changed setting: from the start, or at the same moment when paused.
func _show_change() -> void:
	if _selected == null or _is_showing_all:
		return
	if preview.paused and preview.get_clip() != null:
		_wanted_time = preview.get_character().get_action_time()
	else:
		play_selected()


func _on_scrubbed(time: float) -> void:
	_end_show()
	if preview.edit_mode:
		preview.edit_mode = false
	# The very end of a clip is no longer part of it.
	_wanted_time = minf(time, _selected.length - 0.03)


func _show_next() -> void:
	if _show_queue.is_empty():
		_end_show()
		return
	_select(_show_queue.pop_front())
	play_selected()


func _end_show() -> void:
	_show_queue.clear()
	_is_showing_all = false


func _on_clip_finished(_clip: ActionClip) -> void:
	if _is_showing_all:
		_show_next()


## Moves the mark on the timeline and lights up the animation that is playing.
func _show_progress() -> void:
	var clip: ActionClip = preview.get_clip()
	var character: ProceduralCharacter2D = preview.get_character()
	var is_playing: bool = clip != null and character.get_action() == clip
	_timeline.time = character.get_action_time() if is_playing and clip == _selected else -1.0
	var row: TreeItem = _rows.get(clip.id) if clip != null else null
	if row == _playing_row:
		return
	if _playing_row != null:
		_playing_row.clear_custom_bg_color(Column.NAME)
	if row != null:
		row.set_custom_bg_color(Column.NAME, Color(PLAYING_COLOR, 0.25))
	_playing_row = row
