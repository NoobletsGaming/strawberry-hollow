extends Control

const TITLE_SCENE_PATH := "res://ui/menu/main_menu.tscn"
const PRELOAD_TEXTURE_PATH := "res://ui/menu/art/title/title_background.png"
const LOAD_TIMEOUT_SECONDS := 45.0
const LOADED_TITLE_PROGRESS := 85.0
const MenuTouchPointer = preload("res://ui/hud/menu_touch_pointer.gd")
const StitchedBorder = preload("res://ui/menu/stitched_border.gd")
const RETRY_RIBBON_TEXTURE: Texture2D = preload("res://ui/menu/art/buttons/ribbon_base.png")

@export_file("*.tscn") var title_scene_path: String = TITLE_SCENE_PATH

@onready var _backdrop: ColorRect = $Backdrop
@onready var _artwork_frame: Control = $ArtworkFrame
@onready var _background_image: TextureRect = $ArtworkFrame/BackgroundImage
@onready var _ribbon_panel: Control = $ArtworkFrame/RibbonPanel
@onready var _ribbon_art: TextureRect = $ArtworkFrame/RibbonPanel/RibbonArt
@onready var _status_label: Label = $ArtworkFrame/RibbonPanel/RibbonContents/ContentStack/StatusLabel
@onready var _progress_bar: PaperProgress = $ArtworkFrame/RibbonPanel/RibbonContents/ContentStack/ProgressBar
@onready var _retry_button: TextureButton = $ArtworkFrame/RibbonPanel/RibbonContents/ContentStack/RetryButton

var _loading := false
var _load_elapsed_seconds := 0.0
var _preloaded_title_texture: Resource
var _pointer = MenuTouchPointer.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_backdrop.color = ProjectSettings.get_setting("application/boot_splash/bg_color")
	_retry_button.pressed.connect(_retry_title_load)
	_retry_button.texture_normal = RETRY_RIBBON_TEXTURE
	_retry_button.texture_hover = RETRY_RIBBON_TEXTURE
	_retry_button.texture_pressed = RETRY_RIBBON_TEXTURE
	_retry_button.ignore_texture_size = true
	_retry_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_retry_button.focus_mode = Control.FOCUS_ALL
	_retry_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_retry_button.accessibility_name = "Retry"
	_retry_button.accessibility_description = "Retry loading the Strawberry Hollow title screen."
	_retry_button.tooltip_text = _retry_button.accessibility_description
	StitchedBorder.attach(_retry_button, StitchedBorder.Profile.RIBBON, RETRY_RIBBON_TEXTURE)
	_retry_button.hide()
	get_viewport().size_changed.connect(_layout_artwork)
	resized.connect(_layout_artwork)
	_layout_artwork()
	_begin_title_load()


func _input(event: InputEvent) -> void:
	_pointer.forward(get_viewport(), event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_pointer.reset(get_viewport())


func _process(delta: float) -> void:
	if not _loading:
		return
	_load_elapsed_seconds += delta
	if _load_elapsed_seconds >= LOAD_TIMEOUT_SECONDS:
		_show_failure("Title is taking longer than expected. You can retry.")
		return

	var load_progress: Array = []
	var load_status := ResourceLoader.load_threaded_get_status(PRELOAD_TEXTURE_PATH, load_progress)
	match load_status:
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			if not load_progress.is_empty():
				_progress_bar.value = clampf(float(load_progress[0]), 0.0, 1.0) * LOADED_TITLE_PROGRESS
		ResourceLoader.THREAD_LOAD_LOADED:
			_loading = false
			_preloaded_title_texture = ResourceLoader.load_threaded_get(PRELOAD_TEXTURE_PATH)
			if not _preloaded_title_texture is Texture2D:
				_show_failure("Title artwork could not be loaded. You can retry.")
				return
			_progress_bar.value = LOADED_TITLE_PROGRESS
			_open_title_scene()
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_show_failure("Title artwork could not be loaded. You can retry.")


func _layout_artwork() -> void:
	if not is_instance_valid(_background_image) or _background_image.texture == null:
		return
	var viewport_size := size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var artwork_size := _background_image.texture.get_size()
	var scale := minf(viewport_size.x / artwork_size.x, viewport_size.y / artwork_size.y)
	var frame_size := artwork_size * scale
	_artwork_frame.position = (viewport_size - frame_size) * 0.5
	_artwork_frame.size = frame_size
	var ribbon_width := frame_size.x * 0.30
	var ribbon_texture_size := _ribbon_art.texture.get_size()
	var ribbon_size := Vector2(ribbon_width, ribbon_width * ribbon_texture_size.y / ribbon_texture_size.x)
	var ribbon_left := frame_size.x * 0.034
	var ribbon_bottom_inset := frame_size.y * 0.12
	_ribbon_panel.position = Vector2(ribbon_left, frame_size.y - ribbon_bottom_inset - ribbon_size.y)
	_ribbon_panel.size = ribbon_size


func _begin_title_load() -> void:
	_loading = false
	_load_elapsed_seconds = 0.0
	_preloaded_title_texture = null
	_retry_button.hide()
	_progress_bar.show()
	_progress_bar.value = 0.0
	_status_label.text = "Loading"
	_status_label.accessibility_name = "Loading"
	_status_label.accessibility_description = "Loading the Strawberry Hollow title screen."
	_status_label.add_theme_font_size_override("font_size", 26)
	var request_result := ResourceLoader.load_threaded_request(PRELOAD_TEXTURE_PATH, "Texture2D", false)
	if request_result != OK and request_result != ERR_BUSY:
		_show_failure("Title artwork could not be loaded. You can retry.")
		return
	_loading = true


func _retry_title_load() -> void:
	_begin_title_load()


func _open_title_scene() -> void:
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var title_scene := load(title_scene_path) as PackedScene
	if title_scene == null:
		_show_failure("The Title scene could not be opened. You can retry.")
		return
	var change_result := get_tree().change_scene_to_packed(title_scene)
	if change_result != OK:
		_show_failure("The Title scene could not be opened. You can retry.")


func _show_failure(message: String) -> void:
	_loading = false
	_status_label.text = message
	_status_label.accessibility_name = "Title loading status"
	_status_label.accessibility_description = message
	_status_label.add_theme_font_size_override("font_size", 15)
	_progress_bar.hide()
	_retry_button.show()
	_retry_button.grab_focus.call_deferred()
