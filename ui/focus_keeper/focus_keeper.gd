class_name FocusKeeper
extends Node
## FocusKeeper — gives the focus to something close by when the control that had it is removed,
## hidden or taken away, as happens when a screen is filled in again. Without it a keyboard or a
## controller has nothing to move from. Add one to a screen whose buttons come and go.
##
## It looks after the controls under its parent, and only once one of them has had the focus.

var _last: Control = null
var _around: Array[Control] = []   # what the last one was in, from the inside out
var _at := Vector2.ZERO


func _process(_delta: float) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus == null or not focus.is_visible_in_tree():
		_find_another()
	elif get_parent().is_ancestor_of(focus):
		_at = focus.get_global_rect().get_center()
		if focus != _last:
			_last = focus
			_note_surroundings(focus)


func _note_surroundings(focus: Control) -> void:
	_around.clear()
	var parent := focus.get_parent()
	while parent != null and parent != get_parent().get_parent():
		if parent is Control:
			_around.append(parent)
		parent = parent.get_parent()


## Take the nearest control in the smallest part of the screen that still has one.
func _find_another() -> void:
	for i in _around.size():
		if not is_instance_valid(_around[i]) or not _around[i].is_visible_in_tree():
			continue
		var best: Control = null
		var best_gap := INF
		for node in _around[i].find_children("*", "Control", true, false):
			var control := node as Control
			if not _can_have_focus(control):
				continue
			var gap := control.get_global_rect().get_center().distance_squared_to(_at)
			if gap < best_gap:
				best = control
				best_gap = gap
		if best != null:
			best.grab_focus()
			return


func _can_have_focus(control: Control) -> bool:
	return control.focus_mode == Control.FOCUS_ALL and control.is_visible_in_tree() \
			and not (control is BaseButton and (control as BaseButton).disabled) \
			and not control.is_queued_for_deletion()
