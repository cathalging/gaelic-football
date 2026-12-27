class_name EffectList
extends VBoxContainer
## What a tactical choice did in test matches: gains in green, costs in red and the rest plain.

const GOOD := Color8(140, 224, 120)
const BAD := Color8(240, 130, 110)

## What the numbers are from.
@export var heading := "In test matches against a balanced team:"
## How many to show at most.
@export var most := 4
## Puts as many on a line as fit, rather than one.
@export var side_by_side := true


## `if_none` is said where nothing was clearly different.
func show_effects(effects: Array[TacticsEffects.Effect], if_none: String = "") -> void:
	for child in get_children():
		child.queue_free()
	if effects.is_empty():
		if if_none != "":
			_add_label(if_none, self)
		return
	_add_label(heading, self)
	var lines: Container = HFlowContainer.new() if side_by_side else VBoxContainer.new()
	for gap: StringName in [&"v_separation", &"separation"]:
		lines.add_theme_constant_override(gap, 0)
	lines.add_theme_constant_override(&"h_separation", 28)
	add_child(lines)
	for effect: TacticsEffects.Effect in effects.slice(0, most):
		var label := _add_label(effect.text, lines)
		if effect.good != 0:
			label.add_theme_color_override(&"font_color", GOOD if effect.good > 0 else BAD)


func _add_label(text: String, parent: Control) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"SmallLabel"
	parent.add_child(label)
	return label
