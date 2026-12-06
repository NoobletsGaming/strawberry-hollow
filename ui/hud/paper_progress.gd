extends ProgressBar
class_name PaperProgress

const MENU_THEME: Theme = preload("res://ui/menu/berry_journal_theme.tres")
@export var loading_palette := false


func _ready() -> void:
	theme = MENU_THEME
	theme_type_variation = &"LoadingProgress" if loading_palette else &"PaperProgress"
	mouse_filter = MOUSE_FILTER_IGNORE
	value_changed.connect(_sync_value)
	_sync_value(value)


func report(current: float, total: float, description: String = "") -> void:
	max_value = maxf(1.0, total)
	value = clampf(current, 0.0, max_value)
	tooltip_text = description if not description.is_empty() else percent_text(ratio)
	accessibility_description = tooltip_text


func _sync_value(_value: float) -> void:
	accessibility_description = percent_text(ratio)


static func percent_text(fraction: float) -> String:
	return "%d%%" % floori(clampf(fraction, 0.0, 1.0) * 100.0)
