extends Control

signal back_requested

const CONTENT := preload("res://ui/menu/options/options_content.tscn")
const WORLD := preload("res://ui/menu/art/atlas/world.png")
const SAFE_AREA := preload("res://ui/layout/safe_area.gd")
const SettingsStore := preload("res://settings/game_settings.gd")

@onready var _backdrop: TextureRect = $WindowBackdrop
@onready var _book: Control = $Book
@onready var _art: TextureRect = $Book/Background
var compact := false
var settings: SettingsStore
var _options: OptionsContent
var _platform_back_was_enabled := true
var _owns_platform_back := false
var _last_platform_back := -1000


func _ready() -> void:
	_backdrop.texture = WORLD
	_book.size = OptionsContent.COMPACT_SIZE if compact else OptionsContent.DESKTOP_SIZE
	_art.texture = OptionsContent.book_art(compact)
	_options = CONTENT.instantiate() as OptionsContent
	_options.compact = compact
	_options.modal_host = self
	_options.settings = settings
	_options.size = _book.size
	_options.leave_requested.connect(back_requested.emit)
	_book.add_child(_options)
	SAFE_AREA.watch(self, _fit_book)
	get_viewport().size_changed.connect(_fit_book)
	resized.connect(_fit_book)
	_fit_book()
	_options.focus_index.call_deferred()
	if OS.has_feature("mobile"):
		_platform_back_was_enabled = get_tree().quit_on_go_back
		get_tree().quit_on_go_back = false
		_owns_platform_back = true


func _exit_tree() -> void:
	if _owns_platform_back:
		get_tree().quit_on_go_back = _platform_back_was_enabled


func _fit_book() -> void:
	var to_local := get_global_transform_with_canvas().affine_inverse()
	var bounds := (to_local * SAFE_AREA.view_bounds(get_viewport())).intersection(Rect2(Vector2.ZERO, size))
	if not bounds.has_area():
		return
	var scale_factor := minf(bounds.size.x / _book.size.x, bounds.size.y / _book.size.y)
	_book.scale = Vector2.ONE * scale_factor
	_book.position = bounds.get_center() - _book.size * scale_factor * 0.5


func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed(&"ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_handle_back()


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST or not is_node_ready() or not is_visible_in_tree():
		return
	var now := Time.get_ticks_msec()
	if now - _last_platform_back < 200:
		return
	_last_platform_back = now
	_handle_back()


func _handle_back() -> void:
	if not _options.close_guide():
		back_requested.emit()
