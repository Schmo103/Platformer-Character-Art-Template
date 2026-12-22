@tool
extends Control
## The course of one [ActionClip] as a bar: its poses, when it strikes, which part repeats and
## from when the next clip may follow. Drag along it to look at any moment.

## Emitted while dragging, with the seconds into the clip.
signal scrubbed(time: float)

const BAR_COLOR: Color = Color(0.5, 0.55, 0.65, 0.35)
const KEY_COLOR: Color = Color(0.85, 0.88, 0.95, 0.8)
const STRIKE_COLOR: Color = Color(0.93, 0.45, 0.3, 0.85)
const LOOP_COLOR: Color = Color(0.35, 0.65, 0.95, 0.6)
const NEXT_COLOR: Color = Color(0.5, 0.85, 0.45)
const HEAD_COLOR: Color = Color(1.0, 0.85, 0.4)
const BAR_HEIGHT: float = 22.0
const LEGEND_HEIGHT: float = 18.0
const FONT_SIZE: int = 11

## The clip shown, or null.
var clip: ActionClip:
	set(value):
		clip = value
		queue_redraw()
## Seconds into the clip to mark, or less than 0 for none.
var time: float = -1.0:
	set(value):
		if value != time:
			time = value
			queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(0.0, BAR_HEIGHT + LEGEND_HEIGHT)
	mouse_default_cursor_shape = CURSOR_HSIZE
	tooltip_text = "Drag to look at any moment. The small lines are the poses of the animation."


func _gui_input(event: InputEvent) -> void:
	var mouse: InputEventMouse = event as InputEventMouse
	if clip == null or mouse == null or not mouse.button_mask & MOUSE_BUTTON_MASK_LEFT:
		return
	accept_event()
	scrubbed.emit(clampf(mouse.position.x / maxf(size.x, 1.0), 0.0, 1.0) * clip.length)


func _draw() -> void:
	if clip == null:
		return
	draw_rect(Rect2(0.0, 0.0, size.x, BAR_HEIGHT), BAR_COLOR)
	var legend_x: float = 0.0
	if clip.loops:
		_draw_span(clip.loop_from, clip.loop_to, LOOP_COLOR)
		legend_x = _draw_legend(legend_x, "repeats", LOOP_COLOR)
	if clip.strikes():
		_draw_span(clip.strike_from, clip.strike_to, STRIKE_COLOR)
		legend_x = _draw_legend(legend_x, "strikes", STRIKE_COLOR)
	for key: ActionKey in clip.keys:
		if key != null:
			var x: float = _x_of(key.time)
			draw_line(Vector2(x, 4.0), Vector2(x, BAR_HEIGHT - 4.0), KEY_COLOR, 1.0)
	if clip.next_from > 0.0:
		var x: float = _x_of(clip.next_from)
		draw_line(Vector2(x, 0.0), Vector2(x, BAR_HEIGHT), NEXT_COLOR, 2.0)
		_draw_legend(legend_x, "next may start", NEXT_COLOR)
	if time >= 0.0:
		var x: float = _x_of(time)
		draw_line(Vector2(x, 0.0), Vector2(x, BAR_HEIGHT), HEAD_COLOR, 3.0)


func _draw_span(from: float, to: float, color: Color) -> void:
	var start: float = _x_of(from)
	draw_rect(Rect2(start, 3.0, _x_of(to) - start, BAR_HEIGHT - 6.0), color)


## Writes what a color means and returns where the next one goes.
func _draw_legend(x: float, text: String, color: Color) -> float:
	var font: Font = get_theme_default_font()
	var baseline: float = BAR_HEIGHT + LEGEND_HEIGHT - 5.0
	draw_rect(Rect2(x, baseline - 8.0, 8.0, 8.0), color)
	draw_string(font, Vector2(x + 12.0, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE)
	return x + 24.0 + font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE).x


func _x_of(moment: float) -> float:
	return clampf(moment / maxf(clip.length, 0.01), 0.0, 1.0) * size.x
