class_name PageTip
extends HBoxContainer
## PageTip — says what a page of a career hub is for, in the line above it. It shows itself the first time
## each page is opened, takes the place of what is usually there, and goes when another page is opened.
## The ? button brings it back at any time.
##
## The words are clipped and the height is fixed, because Godot first measures a wrapped label with no width,
## which would push the page off the screen for a moment. So a tip has to fit on two lines, which the test checks.

## The tip now covers the line above the page, or no longer does.
signal shown_changed(is_shown: bool)


func _ready() -> void:
	%Help.toggled.connect(_show_tip)
	_show_tip(false)


## Another page has been opened, by this hub button. `can_show` = it may show itself. `settings` know
## which pages have been explained.
func open_page(career: Career, button: String, settings: GameSettings, can_show: bool = true) -> void:
	%Tip.text = CareerGuide.page_text(career, button)
	%Help.disabled = %Tip.text == ""
	var is_new: bool = can_show and %Tip.text != "" \
			and settings.see_page(CareerGuide.page_key(career, button))
	%Help.set_pressed_no_signal(is_new)
	_show_tip(is_new)


## Nothing is open, such as while a round is played.
func close() -> void:
	%Help.disabled = true
	%Help.set_pressed_no_signal(false)
	_show_tip(false)


func _show_tip(is_shown: bool) -> void:
	%Panel.visible = is_shown
	size_flags_horizontal = Control.SIZE_EXPAND_FILL if is_shown else Control.SIZE_FILL
	shown_changed.emit(is_shown)
