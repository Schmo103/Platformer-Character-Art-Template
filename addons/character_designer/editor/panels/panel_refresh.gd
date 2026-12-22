@tool
extends RefCounted
## Brings a panel up to date once after any number of changes, and only while it can be seen.
##
## One move of a proportion slider changes a character hundreds of times. A panel that made its
## lists anew each time would freeze the editor.

var _panel: Control
var _refresh: Callable
var _is_stale: bool = false
var _is_queued: bool = false


## Prepares to update [param panel] by calling [param refresh].
func _init(panel: Control, refresh: Callable) -> void:
	_panel = panel
	_refresh = refresh
	_panel.visibility_changed.connect(_queue_if_stale)


## Updates the panel at the end of this frame, or when it is next shown if it is hidden.
func queue() -> void:
	_is_stale = true
	if not _is_queued and _panel.is_visible_in_tree():
		_is_queued = true
		_run.call_deferred()


func _queue_if_stale() -> void:
	if _is_stale:
		queue()


func _run() -> void:
	_is_queued = false
	if _is_stale and _panel.is_visible_in_tree():
		_is_stale = false
		_refresh.call()
