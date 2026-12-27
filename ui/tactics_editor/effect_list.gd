extends GridContainer
## What a tactical choice did in test matches: gains in green, costs in red and the rest plain.

const GOOD := Color8(140, 224, 120)
const BAD := Color8(240, 130, 110)


func show_effects(effects: Array[TacticsEffects.Effect]) -> void:
	for child in get_children():
		child.queue_free()
	for effect in effects:
		var label := Label.new()
		label.text = effect.text
		label.theme_type_variation = &"SmallLabel"
		if effect.good != 0:
			label.add_theme_color_override(&"font_color", GOOD if effect.good > 0 else BAD)
		add_child(label)
