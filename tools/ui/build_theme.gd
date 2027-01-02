extends SceneTree
## Builds ui/theme/menu_theme.tres, the look of every menu, from the pictures that
## draw_controls.py makes and the fonts in assets/fonts. Run it after changing either:
##   godot --headless --path . -s tools/ui/build_theme.gd

const SPRITES := "res://assets/sprites/ui/"
const PX := 4.0   # canvas px per art pixel (SCALE in draw_controls.py)

const INK       := Color8(255, 250, 232)
const INK_DIM   := Color8(170, 176, 198)
const INK_OFF   := Color8(112, 116, 138)
const GOLD      := Color8(255, 200, 60)
const FRIEND    := Color8(140, 205, 255)
const OUTLINE   := Color8(22, 20, 30)
const SELECTION := Color8(50, 136, 58)

# Both fonts have a 14 or 20 px grid, so these sizes land on whole pixels at 1080p.
const TEXT    := 30
const SMALL   := 24
const HEADING := 42
const SUBTITLE := 56
const TITLE   := 84

var _theme := Theme.new()


func _init() -> void:
	var title_font: Font = load("res://assets/fonts/menu_title.ttf")
	_theme.default_font = load("res://assets/fonts/menu_text.ttf")
	_theme.default_font_size = TEXT

	_labels(title_font)
	_buttons()
	_panels()
	_ranges()
	_tabs()
	_lists()
	_separations()

	var err := ResourceSaver.save(_theme, "res://ui/theme/menu_theme.tres")
	print("menu_theme.tres: ", error_string(err))
	quit(0 if err == OK else 1)


func _labels(title_font: Font) -> void:
	_theme.set_color("font_color", "Label", INK)
	_theme.set_color("default_color", "RichTextLabel", INK)
	for size_name in ["normal", "bold", "italics", "bold_italics", "mono"]:
		_theme.set_font_size(size_name + "_font_size", "RichTextLabel", TEXT)
	_theme.set_stylebox("focus", "RichTextLabel", StyleBoxEmpty.new())

	_variation("TitleLabel", "Label")
	_theme.set_font("font", "TitleLabel", title_font)
	_theme.set_font_size("font_size", "TitleLabel", TITLE)
	_theme.set_color("font_shadow_color", "TitleLabel", OUTLINE)
	_theme.set_constant("shadow_offset_x", "TitleLabel", 0)
	_theme.set_constant("shadow_offset_y", "TitleLabel", 8)
	_theme.set_color("font_outline_color", "TitleLabel", OUTLINE)
	_theme.set_constant("outline_size", "TitleLabel", 12)
	_theme.set_constant("shadow_outline_size", "TitleLabel", 12)

	# For a title too long for the size above.
	_variation("SubtitleLabel", "Label")
	_theme.set_font("font", "SubtitleLabel", title_font)
	_theme.set_font_size("font_size", "SubtitleLabel", SUBTITLE)

	_variation("HeadingLabel", "Label")
	_theme.set_font("font", "HeadingLabel", title_font)
	_theme.set_font_size("font_size", "HeadingLabel", HEADING)
	_theme.set_color("font_color", "HeadingLabel", GOLD)

	_variation("SmallLabel", "Label")
	_theme.set_font_size("font_size", "SmallLabel", SMALL)
	_theme.set_color("font_color", "SmallLabel", INK_DIM)

	# Small too, but meant to be noticed (ui/career_guide).
	_variation("TipLabel", "Label")
	_theme.set_font_size("font_size", "TipLabel", SMALL)

	# The county of somebody else who plays, in the brackets of a championship.
	_variation("FriendLabel", "Label")
	_theme.set_font_size("font_size", "FriendLabel", SMALL)
	_theme.set_color("font_color", "FriendLabel", FRIEND)


func _buttons() -> void:
	for type in ["Button", "OptionButton", "MenuButton"]:
		_theme.set_stylebox("normal", type, _box("button", 6, 4, 4))
		_theme.set_stylebox("hover", type, _box("button_hover", 6, 4, 4))
		_theme.set_stylebox("pressed", type, _box("button_pressed", 6, 5, 3))
		_theme.set_stylebox("hover_pressed", type, _box("button_pressed", 6, 5, 3))
		_theme.set_stylebox("disabled", type, _box("button_disabled", 6, 4, 4))
		_theme.set_stylebox("focus", type, _focus())
		_theme.set_color("font_color", type, INK)
		_theme.set_color("font_hover_color", type, Color.WHITE)
		_theme.set_color("font_focus_color", type, GOLD)
		_theme.set_color("font_pressed_color", type, Color.WHITE)
		_theme.set_color("font_hover_pressed_color", type, Color.WHITE)
		_theme.set_color("font_disabled_color", type, INK_OFF)
	_variation("SmallButton", "Button")
	_theme.set_font_size("font_size", "SmallButton", SMALL)
	_theme.set_icon("arrow", "OptionButton", _icon("arrow_down"))
	_theme.set_constant("arrow_margin", "OptionButton", 20)

	for type in ["CheckBox", "CheckButton"]:
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			_theme.set_stylebox(state, type, _empty(2, 1))
		_theme.set_stylebox("focus", type, _focus())
		_theme.set_color("font_color", type, INK)
		_theme.set_color("font_focus_color", type, GOLD)
		_theme.set_color("font_pressed_color", type, INK)
		_theme.set_constant("h_separation", type, 16)
		for suffix in ["", "_disabled"]:
			_theme.set_icon("checked" + suffix, type, _icon("check_on"))
			_theme.set_icon("unchecked" + suffix, type, _icon("check_off"))


func _panels() -> void:
	_theme.set_stylebox("panel", "PanelContainer", _box("panel", 6, 5, 5))
	_theme.set_stylebox("panel", "Panel", _box("panel", 6, 5, 5))
	_theme.set_stylebox("panel", "PopupMenu", _box("panel", 4, 3, 3))
	_theme.set_stylebox("hover", "PopupMenu", _box("panel_highlight", 2, 1, 1))
	_theme.set_color("font_color", "PopupMenu", INK)
	_theme.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	_theme.set_color("font_disabled_color", "PopupMenu", INK_OFF)
	_theme.set_constant("v_separation", "PopupMenu", 12)
	_theme.set_icon("radio_checked", "PopupMenu", _icon("check_on"))
	_theme.set_icon("radio_unchecked", "PopupMenu", _icon("check_off"))
	_theme.set_stylebox("panel", "TooltipPanel", _box("panel", 3, 2, 2))
	_theme.set_color("font_color", "TooltipLabel", INK)

	for type in ["Panel", "PanelContainer"]:
		var highlight: String = "HighlightPanel" if type == "PanelContainer" else "HighlightRow"
		_variation(highlight, type)
		_theme.set_stylebox("panel", highlight, _box("panel_highlight", 3, 1, 1))
	# The lines of a settings screen (ui/setting_row): plain, and with the focus.
	_variation("SettingRow", "PanelContainer")
	_theme.set_stylebox("panel", "SettingRow", _empty(4, 1))
	_variation("FocusedRow", "PanelContainer")
	_theme.set_stylebox("panel", "FocusedRow", _box("panel_highlight", 4, 1, 1))
	_variation("TipPanel", "PanelContainer")
	_theme.set_stylebox("panel", "TipPanel", _box("panel_highlight", 4, 2, 2))
	_variation("WellPanel", "PanelContainer")
	_theme.set_stylebox("panel", "WellPanel", _box("well", 4, 3, 3))


func _ranges() -> void:
	_theme.set_stylebox("slider", "HSlider", _box("slider_track", 0, 3, 3))
	_theme.set_stylebox("grabber_area", "HSlider", _box("slider_fill", 0, 3, 3))
	_theme.set_stylebox("grabber_area_highlight", "HSlider", _box("slider_fill", 0, 3, 3))
	_theme.set_icon("grabber", "HSlider", _icon("grabber"))
	_theme.set_icon("grabber_highlight", "HSlider", _icon("grabber_lit"))
	_theme.set_icon("grabber_disabled", "HSlider", _icon("grabber"))

	_theme.set_stylebox("background", "ProgressBar", _box("slider_track", 0, 0, 0))
	_theme.set_stylebox("fill", "ProgressBar", _box("slider_fill", 0, 0, 0))
	_theme.set_color("font_color", "ProgressBar", INK)

	for type in ["VScrollBar", "HScrollBar"]:
		_theme.set_stylebox("scroll", type, _box("slider_track", 2, 2, 2))
		_theme.set_stylebox("scroll_focus", type, _box("slider_track", 2, 2, 2))
		_theme.set_stylebox("grabber", type, _box("button", 2, 2, 2))
		_theme.set_stylebox("grabber_highlight", type, _box("button_hover", 2, 2, 2))
		_theme.set_stylebox("grabber_pressed", type, _box("tab_selected", 2, 2, 2))
	_theme.set_stylebox("focus", "ScrollContainer", _focus())


func _tabs() -> void:
	for type in ["TabContainer", "TabBar"]:
		_theme.set_stylebox("tab_selected", type, _box("tab_selected", 6, 3, 3))
		_theme.set_stylebox("tab_unselected", type, _box("button_disabled", 6, 3, 3))
		_theme.set_stylebox("tab_hovered", type, _box("button_hover", 6, 3, 3))
		_theme.set_stylebox("tab_disabled", type, _box("button_disabled", 6, 3, 3))
		_theme.set_stylebox("tab_focus", type, _focus())
		_theme.set_color("font_selected_color", type, Color.WHITE)
		_theme.set_color("font_unselected_color", type, INK_DIM)
		_theme.set_color("font_hovered_color", type, INK)
	_theme.set_stylebox("panel", "TabContainer", _box("panel", 6, 5, 5))


func _lists() -> void:
	for type in ["Tree", "ItemList"]:
		_theme.set_stylebox("panel", type, _box("well", 3, 3, 3))
		_theme.set_stylebox("focus", type, _focus())
		_theme.set_stylebox("selected", type, _box("panel_highlight", 2, 1, 1))
		_theme.set_stylebox("selected_focus", type, _box("panel_highlight", 2, 1, 1))
		_theme.set_stylebox("hovered_selected", type, _box("panel_highlight", 2, 1, 1))
		_theme.set_stylebox("hovered_selected_focus", type, _box("panel_highlight", 2, 1, 1))
		_theme.set_color("font_color", type, INK)
		_theme.set_color("font_selected_color", type, Color.WHITE)
		_theme.set_constant("v_separation", type, 8)
	_variation("SmallTree", "Tree")
	_theme.set_font_size("font_size", "SmallTree", SMALL)
	_theme.set_font_size("title_button_font_size", "SmallTree", SMALL)
	_theme.set_constant("v_separation", "SmallTree", 2)
	_theme.set_stylebox("normal", "LineEdit", _box("well", 4, 3, 3))
	_theme.set_stylebox("focus", "LineEdit", _focus())
	_theme.set_color("font_color", "LineEdit", INK)
	_theme.set_color("caret_color", "LineEdit", GOLD)
	_theme.set_color("selection_color", "LineEdit", SELECTION)


func _separations() -> void:
	_theme.set_constant("separation", "VBoxContainer", 16)
	_theme.set_constant("separation", "HBoxContainer", 16)
	_theme.set_constant("h_separation", "GridContainer", 24)
	_theme.set_constant("v_separation", "GridContainer", 12)
	var line := StyleBoxFlat.new()
	line.bg_color = Color8(66, 71, 96)
	line.content_margin_top = PX
	_theme.set_stylebox("separator", "HSeparator", line)


func _variation(name: String, base: String) -> void:
	_theme.set_type_variation(name, base)


## A stretchable box from one of the pictures. The margins are in art pixels, and say how
## far the contents stay from the edge.
func _box(picture: String, side: float, top: float, bottom: float) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = load(SPRITES + picture + ".png")
	box.set_texture_margin_all(PX * (2.0 if picture.begins_with("slider") else 4.0))
	box.content_margin_left   = side * PX
	box.content_margin_right  = side * PX
	box.content_margin_top    = top * PX
	box.content_margin_bottom = bottom * PX
	return box


func _focus() -> StyleBoxTexture:
	var box := _box("focus", 0, 0, 0)
	box.draw_center = false
	box.set_expand_margin_all(PX)
	return box


func _empty(side: float, top: float) -> StyleBoxEmpty:
	var box := StyleBoxEmpty.new()
	box.content_margin_left   = side * PX
	box.content_margin_right  = side * PX
	box.content_margin_top    = top * PX
	box.content_margin_bottom = top * PX
	return box


func _icon(picture: String) -> Texture2D:
	return load(SPRITES + picture + ".png")
