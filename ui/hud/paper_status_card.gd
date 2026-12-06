extends PanelContainer
class_name PaperStatusCard
## Shared paper chrome for persistent prompts and transient feedback.

const MENU_THEME: Theme = preload("res://ui/menu/berry_journal_theme.tres")
const BUTTON_STYLE := preload("res://ui/menu/journal/journal_button_style.gd")


func _ready() -> void:
	theme = MENU_THEME
	mouse_filter = MOUSE_FILTER_IGNORE
	theme_type_variation = &"PaperStatus"


func set_emphasis(emphasized: bool) -> void:
	theme_type_variation = &"PaperStatusAward" if emphasized else &"PaperStatus"


static func style_action(button: Button, font_size: int) -> void:
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_size_override(&"font_size", font_size)
	BUTTON_STYLE.apply(button, BUTTON_STYLE.Role.ACTION)


static func status_color(failed: bool) -> Color:
	return MENU_THEME.get_color(&"error" if failed else &"status", &"PaperStatus")
