extends Node

## Persisted player settings applied to audio, input, and the active viewport.
## They are the app-scope `sh_save` record `settings`: preferences under
## `game`, the wardrobe under `wardrobe`, controller setups under
## `controllers` and the touch layout under `touch`. Keys this build does not
## know are kept as they are.

signal setting_changed(key: StringName, value: Variant)

const SaveHubScript := preload("res://addons/sh_save/save_hub.gd")
const ControllerSetup := preload("res://settings/controller_setup.gd")
const TouchLayout := preload("res://settings/touch_layout.gd")
const SAVE_VERSION := 1
const SETTINGS_SECTION := "game"
const WARDROBE_SECTION := "wardrobe"
const CUSTOM_CHIBIS_KEY := "custom_chibis"
const SELECTED_CHIBI_KEY := "selected_chibi"
const DESIGNER_PLACEMENT_SECTION := "designer_placement"
const DESIGNER_PLACEMENT_FAVORITES_KEY := "favorites"
const CONTROLLERS_SECTION := "controllers"
const TOUCH_SECTION := "touch"
const TOUCH_LAYOUT_KEY := "layout"
const WARDROBE_CATALOG_PATH := "res://config/wardrobe.json"
const STOCK_CHIBI_IDS := ["chibi", "jade", "shaun"]
const MAX_CUSTOM_CHIBI_NAME_LENGTH := 32
const QUALITY_LABELS := ["Low", "Medium", "High", "Ultra"]
const QUALITY_VIEWPORT_SCALE := [0.60, 0.85, 1.0, 1.15]
const QUALITY_MSAA := [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X, Viewport.MSAA_4X]
const ULTRA_SHADOW_DISTANCE_MULTIPLIER := 1.5
const DIRECTIONAL_SHADOW_FILTER_SETTING := "rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality"
const POSITIONAL_SHADOW_FILTER_SETTING := "rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality"

var master_volume: float:
	get:
		return 0.0 if _temporary_master_mute_active else _saved_master_volume
var music_volume: float = 1.0
var sfx_volume: float = 1.0
var sensitivity: float = 1.0
var invert_y: bool = false
var quality: int = default_quality(OS.has_feature("mobile"))

## The saved master preference stays intact while development runs are temporarily muted.
var _saved_master_volume: float = 1.0
var _temporary_master_mute_active := false
var _simple_lighting: SimpleLighting

## Override only for isolated saves in automated tests; empty uses the player's normal settings file.
var _settings_path_override := ""
var settings_path_override: String:
	get:
		return _settings_path_override
	set(value):
		_settings_path_override = value.strip_edges()
		_participant.path_override = _settings_path_override
		if is_node_ready():
			_register_record()
			_reset_settings_values()
			_load_settings()
			_load_wardrobe_settings()
			_apply_all()
			_apply_controller_setups()

## Override only for automated tests: device number to controller id, used in place of the connected ones.
var controller_ids_override: Dictionary[int, String] = {}
## Controllers whose buttons a setup has changed since launch.
var _mapped_controllers: Dictionary[String, bool] = {}
## The controller being set up. It keeps its own buttons until that ends.
var _controller_in_setup := ""

var _custom_chibis: Dictionary = {}
var _selected_chibi := "chibi"

## The settings record: the whole saved dictionary, unknown keys included.
class SettingsSave extends SaveParticipant:
	var settings: Node

	func _init(owner: Node) -> void:
		settings = owner
		key = &"settings"
		version = SAVE_VERSION

	func _save_data() -> Dictionary:
		return settings._record

	func _load_data(data: Variant, _loaded: SaveLoad) -> void:
		settings._record = (data as Dictionary).duplicate(true) if data is Dictionary else {}


var _participant := SettingsSave.new(self)
## The saved data as last loaded or written.
var _record: Dictionary = {}

var _light_shadow_defaults: Dictionary[int, bool] = {}
var _directional_shadow_distance_defaults: Dictionary[int, float] = {}
var _directional_high_filter_quality: int = RenderingServer.SHADOW_QUALITY_SOFT_HIGH
var _positional_high_filter_quality: int = RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM


func _ready() -> void:
	_simple_lighting = SimpleLighting.new()
	add_child(_simple_lighting)
	_temporary_master_mute_active = _should_start_master_muted()
	_register_record()
	_load_settings()
	_load_wardrobe_settings()
	_directional_high_filter_quality = _get_project_shadow_filter_quality(DIRECTIONAL_SHADOW_FILTER_SETTING, _directional_high_filter_quality)
	_positional_high_filter_quality = _get_project_shadow_filter_quality(POSITIONAL_SHADOW_FILTER_SETTING, _positional_high_filter_quality)
	_apply_all()
	_apply_controller_setups()
	Input.joy_connection_changed.connect(_on_controller_connection_changed)
	get_tree().scene_changed.connect(_on_scene_changed)


func set_setting(key: StringName, value: Variant) -> bool:
	var previous: Variant
	match key:
		&"master_volume":
			previous = master_volume
			var next_master_volume := clampf(float(value), 0.0, 1.0)
			if _same_setting_value(previous, next_master_volume):
				return true
			_saved_master_volume = next_master_volume
			_temporary_master_mute_active = false
		&"music_volume":
			previous = music_volume
			music_volume = clampf(float(value), 0.0, 1.0)
		&"sfx_volume":
			previous = sfx_volume
			sfx_volume = clampf(float(value), 0.0, 1.0)
		&"sensitivity":
			previous = sensitivity
			sensitivity = clampf(float(value), 0.5, 2.0)
		&"invert_y":
			previous = invert_y
			invert_y = bool(value)
		&"quality":
			previous = quality
			quality = clampi(int(value), 0, QUALITY_LABELS.size() - 1)
		_:
			return false
	var current: Variant = get(key)
	if _same_setting_value(previous, current):
		return true
	_apply_setting(key)
	_persist_settings()
	setting_changed.emit(key, current)
	return true


## Phones start on Low. High is more than many phone GPUs can draw smoothly.
static func default_quality(on_phone: bool) -> int:
	return 0 if on_phone else 2


func get_quality_label() -> String:
	return QUALITY_LABELS[clampi(quality, 0, QUALITY_LABELS.size() - 1)]


func get_selected_chibi() -> String:
	return _selected_chibi


func get_custom_chibis() -> Array:
	var records: Array = []
	for id in _custom_chibis.keys():
		records.append(_custom_chibis[id].duplicate(true))
	records.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var name_order := String(a.get("name", "")).nocasecmp_to(String(b.get("name", "")))
		return name_order < 0 if name_order != 0 else String(a.get("id", "")) < String(b.get("id", ""))
	)
	return records


func get_custom_chibi(id: String) -> Dictionary:
	var record: Variant = _custom_chibis.get(id)
	return record.duplicate(true) if record is Dictionary else {}


## Stable catalog IDs favorited on this device. These preferences live in the
## app settings record and never enter a world manifest or chunk.
func get_designer_placement_favorites() -> Array[String]:
	var value: Variant = _read_value(_record, DESIGNER_PLACEMENT_SECTION,
		DESIGNER_PLACEMENT_FAVORITES_KEY, [])
	var result: Array[String] = []
	if value is Array:
		for item: Variant in value:
			if item is String:
				var asset_id := String(item)
				if _is_stable_asset_id(asset_id) and not result.has(asset_id):
					result.append(asset_id)
	result.sort()
	return result


func set_designer_placement_favorites(asset_ids: Array[String]) -> bool:
	var cleaned: Array[String] = []
	for asset_id: String in asset_ids:
		if _is_stable_asset_id(asset_id) and not cleaned.has(asset_id):
			cleaned.append(asset_id)
	cleaned.sort()
	if cleaned == get_designer_placement_favorites():
		return true
	var config := _load_config_for_update()
	_write_value(config, DESIGNER_PLACEMENT_SECTION,
		DESIGNER_PLACEMENT_FAVORITES_KEY, cleaned)
	if not _save_config(config):
		return false
	setting_changed.emit(&"designer_placement_favorites", cleaned.duplicate())
	return true


## Android gives Godot unprocessed button numbers, so a setup made from what
## Godot reports would not match them.
func can_set_up_controllers() -> bool:
	return not OS.has_feature("mobile")


func connected_controllers() -> Array[int]:
	if not controller_ids_override.is_empty():
		var devices: Array[int] = []
		devices.assign(controller_ids_override.keys())
		return devices
	return Input.get_connected_joypads()


## The same for every controller of one model.
func controller_id(device: int) -> String:
	if not controller_ids_override.is_empty():
		return controller_ids_override.get(device, "")
	return Input.get_joy_guid(device) if device in Input.get_connected_joypads() else ""


## The saved buttons for a controller, or nothing when it uses the standard ones.
func get_controller_setup(id: String) -> Dictionary:
	var saved: Variant = _read_value(_record, CONTROLLERS_SECTION, id, {})
	return ControllerSetup.clean(saved.get("buttons")) if saved is Dictionary else {}


## The saved buttons of the first connected controller, for on-screen names.
func current_controller_setup() -> Dictionary:
	var devices := connected_controllers()
	return {} if devices.is_empty() else get_controller_setup(controller_id(devices[0]))


## Let the player press the controller's own buttons while they set it up.
func begin_controller_setup(id: String) -> void:
	_controller_in_setup = id
	_map_controller(id, {})


## Use `buttons` without saving them, so the player can check them.
func try_controller_setup(id: String, buttons: Dictionary) -> void:
	_map_controller(id, ControllerSetup.clean(buttons))


## Go back to the saved buttons, or the standard ones.
func end_controller_setup() -> void:
	var id := _controller_in_setup
	_controller_in_setup = ""
	if not id.is_empty():
		_map_controller(id, get_controller_setup(id))


## Save `buttons` for a controller and use them; empty returns it to the standard ones.
func save_controller_setup(id: String, buttons: Dictionary) -> bool:
	var cleaned := ControllerSetup.clean(buttons)
	if id.is_empty() or (cleaned.is_empty() and not buttons.is_empty()):
		return false
	var config := _load_config_for_update()
	if cleaned.is_empty():
		if config.get(CONTROLLERS_SECTION) is Dictionary:
			(config[CONTROLLERS_SECTION] as Dictionary).erase(id)
	else:
		_write_value(config, CONTROLLERS_SECTION, id, {"buttons": cleaned})
	if not _save_config(config):
		return false
	_controller_in_setup = ""
	_map_controller(id, cleaned)
	setting_changed.emit(&"controller_setup", id)
	return true


func _on_controller_connection_changed(device: int, connected: bool) -> void:
	# A controller forgets its mapping when it is unplugged.
	if connected and controller_id(device) != _controller_in_setup:
		_map_controller(controller_id(device), get_controller_setup(controller_id(device)))
	setting_changed.emit(&"controller_setup", controller_id(device))


func _apply_controller_setups() -> void:
	for device in connected_controllers():
		_map_controller(controller_id(device), get_controller_setup(controller_id(device)))


func _map_controller(id: String, buttons: Dictionary) -> void:
	if id.is_empty() or not can_set_up_controllers() or (buttons.is_empty() and not _mapped_controllers.has(id)):
		return
	var controller_name := ""
	for device in connected_controllers():
		if controller_id(device) == id:
			controller_name = Input.get_joy_name(device)
			_release_controller(device)
	if _mapped_controllers.has(id):
		Input.remove_joy_mapping(id)
		_mapped_controllers.erase(id)
	if not buttons.is_empty():
		Input.add_joy_mapping(ControllerSetup.to_mapping(id, controller_name, buttons), true)
		_mapped_controllers[id] = true


## Where the player put the touch buttons, or nothing when they use the standard places.
func get_touch_layout() -> Dictionary:
	return TouchLayout.clean(_read_value(_record, TOUCH_SECTION, TOUCH_LAYOUT_KEY, {}))


## Save a touch layout and use it; empty returns to the standard places.
func save_touch_layout(layout: Dictionary) -> bool:
	var cleaned := TouchLayout.clean(layout)
	if cleaned.is_empty() and not layout.is_empty():
		return false
	var config := _load_config_for_update()
	if not cleaned.is_empty():
		_write_value(config, TOUCH_SECTION, TOUCH_LAYOUT_KEY, cleaned)
	elif config.get(TOUCH_SECTION) is Dictionary:
		(config[TOUCH_SECTION] as Dictionary).erase(TOUCH_LAYOUT_KEY)
	if not _save_config(config):
		return false
	setting_changed.emit(&"touch_layout", cleaned)
	return true


## A button held while its meaning changes would never report its release.
func _release_controller(device: int) -> void:
	for button in JOY_BUTTON_SDL_MAX:
		if Input.is_joy_button_pressed(device, button):
			var released := InputEventJoypadButton.new()
			released.device = device
			released.button_index = button
			Input.parse_input_event(released)
	for axis in JOY_AXIS_SDL_MAX:
		if not is_zero_approx(Input.get_joy_axis(device, axis)):
			var centred := InputEventJoypadMotion.new()
			centred.device = device
			centred.axis = axis
			Input.parse_input_event(centred)


func save_custom_chibi(draft: Dictionary, select_after_save: bool = false) -> Dictionary:
	var raw_id: Variant = draft.get("id", "")
	if not raw_id is String:
		return {}
	var record_id: String = raw_id.strip_edges()
	var merged := draft.duplicate(true)
	if record_id.is_empty():
		record_id = _new_custom_chibi_id()
		merged["id"] = record_id
	elif not _custom_chibis.has(record_id):
		return {}
	else:
		var previous: Dictionary = _custom_chibis[record_id]
		merged = previous.duplicate(true)
		merged.merge(draft, true)
		merged["id"] = record_id

	var record := _sanitize_custom_chibi(merged)
	if record.is_empty():
		return {}
	var updated_records := _custom_chibis.duplicate(true)
	updated_records[record_id] = record
	var next_selection: String = record_id if select_after_save else _selected_chibi
	var config := _load_config_for_update()
	_write_value(config, WARDROBE_SECTION, CUSTOM_CHIBIS_KEY, _records_as_array(updated_records))
	if select_after_save:
		_write_value(config, WARDROBE_SECTION, SELECTED_CHIBI_KEY, next_selection)
	if not _save_config(config):
		return {}
	_custom_chibis = updated_records
	if select_after_save:
		_selected_chibi = next_selection
	return record.duplicate(true)


func select_chibi(id: String) -> bool:
	if not _is_stock_chibi_id(id) and not _custom_chibis.has(id):
		return false
	if id == _selected_chibi:
		return true
	var config := _load_config_for_update()
	_write_value(config, WARDROBE_SECTION, SELECTED_CHIBI_KEY, id)
	if not _save_config(config):
		return false
	_selected_chibi = id
	return true


func _same_setting_value(a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_FLOAT and typeof(b) == TYPE_FLOAT:
		return is_equal_approx(a, b)
	return a == b


func _load_settings() -> void:
	var config := _record
	_saved_master_volume = clampf(_number(config, SETTINGS_SECTION, "master_volume", _saved_master_volume), 0.0, 1.0)
	music_volume = clampf(_number(config, SETTINGS_SECTION, "music_volume", music_volume), 0.0, 1.0)
	sfx_volume = clampf(_number(config, SETTINGS_SECTION, "sfx_volume", sfx_volume), 0.0, 1.0)
	sensitivity = clampf(_number(config, SETTINGS_SECTION, "sensitivity", sensitivity), 0.5, 2.0)
	var saved_invert: Variant = _read_value(config, SETTINGS_SECTION, "invert_y", invert_y)
	invert_y = saved_invert if saved_invert is bool else invert_y
	quality = clampi(int(_number(config, SETTINGS_SECTION, "quality", quality)), 0, QUALITY_LABELS.size() - 1)


func _persist_settings() -> void:
	var config := _load_config_for_update()
	_write_value(config, SETTINGS_SECTION, "master_volume", _saved_master_volume)
	_write_value(config, SETTINGS_SECTION, "music_volume", music_volume)
	_write_value(config, SETTINGS_SECTION, "sfx_volume", sfx_volume)
	_write_value(config, SETTINGS_SECTION, "sensitivity", sensitivity)
	_write_value(config, SETTINGS_SECTION, "invert_y", invert_y)
	_write_value(config, SETTINGS_SECTION, "quality", quality)
	_save_config(config)


func _load_wardrobe_settings() -> void:
	_custom_chibis.clear()
	_selected_chibi = "chibi"
	var config := _record
	var saved_records: Variant = _read_value(config, WARDROBE_SECTION, CUSTOM_CHIBIS_KEY, [])
	if saved_records is Array:
		for value in saved_records:
			if not value is Dictionary:
				continue
			var record := _sanitize_custom_chibi(value)
			var id := String(record.get("id", ""))
			if not record.is_empty() and not _is_stock_chibi_id(id):
				_custom_chibis[id] = record
	var saved_selection: Variant = _read_value(config, WARDROBE_SECTION, SELECTED_CHIBI_KEY, "chibi")
	if saved_selection is String and (_is_stock_chibi_id(saved_selection) or _custom_chibis.has(saved_selection)):
		_selected_chibi = saved_selection


func _sanitize_custom_chibi(value: Dictionary) -> Dictionary:
	var raw_id: Variant = value.get("id", "")
	var raw_name: Variant = value.get("name", "")
	var raw_base: Variant = value.get("base", "chibi")
	if not raw_id is String or not raw_name is String or not raw_base is String:
		return {}
	var id: String = raw_id.strip_edges()
	if id.is_empty() or _is_stock_chibi_id(id):
		return {}
	var name: String = raw_name.strip_edges()
	if name.is_empty():
		return {}
	name = name.left(MAX_CUSTOM_CHIBI_NAME_LENGTH)
	var base: String = raw_base
	if not _is_stock_chibi_id(base):
		return {}
	var catalog := _load_wardrobe_catalog()
	if catalog.is_empty():
		return {}
	var styles := _sanitize_wardrobe_styles(value.get("styles", {}), catalog)
	var colors := _sanitize_wardrobe_colors(value.get("colors", {}), catalog)
	return {"id": id, "name": name, "base": base, "styles": styles, "colors": colors}


func _sanitize_wardrobe_styles(value: Variant, catalog: Dictionary) -> Dictionary:
	if not value is Dictionary:
		return {}
	var allowed: Dictionary = catalog.get("styles", {})
	var result: Dictionary = {}
	for slot in value:
		if not slot is String:
			continue
		var requested: Variant = value[slot]
		var choices: Variant = allowed.get(slot, [])
		if requested is String and choices is Array and requested in choices:
			result[slot] = requested
	return result


func _sanitize_wardrobe_colors(value: Variant, catalog: Dictionary) -> Dictionary:
	if not value is Dictionary:
		return {}
	var allowed_channels: Dictionary = catalog.get("color_channels", {})
	var result: Dictionary = {}
	for channel in value:
		if not channel is String:
			continue
		var key: String = channel
		if not allowed_channels.has(key):
			continue
		var requested: Variant = value[channel]
		if requested is Color:
			result[key] = requested
		elif requested is String and Color.html_is_valid(requested):
			result[key] = Color.from_string(requested, Color.WHITE)
	return result


func _load_wardrobe_catalog() -> Dictionary:
	if not FileAccess.file_exists(WARDROBE_CATALOG_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(WARDROBE_CATALOG_PATH))
	return parsed if parsed is Dictionary else {}


func _records_as_array(records: Dictionary) -> Array:
	var result: Array = []
	var ids: Array = records.keys()
	ids.sort()
	for id in ids:
		var record: Variant = records[id]
		if record is Dictionary:
			var saved: Dictionary = record.duplicate(true)
			# JSON has no colours: keep them as HTML strings, which load back.
			var colors: Variant = saved.get("colors")
			if colors is Dictionary:
				for channel: Variant in colors:
					if colors[channel] is Color:
						colors[channel] = "#" + (colors[channel] as Color).to_html(true)
			result.append(saved)
	return result


func _new_custom_chibi_id() -> String:
	var crypto := Crypto.new()
	var random_bytes := crypto.generate_random_bytes(16)
	var id := "custom_" + random_bytes.hex_encode()
	while _custom_chibis.has(id):
		random_bytes = crypto.generate_random_bytes(16)
		id = "custom_" + random_bytes.hex_encode()
	return id


func _is_stock_chibi_id(id: String) -> bool:
	return id in STOCK_CHIBI_IDS


## Register the record in the app scope (again, after the path changes), which
## loads it into `_record`.
func _register_record() -> void:
	var scope := _participant.scope()
	if scope != null:
		scope.unregister(_participant, false)
	else:
		var hub := get_node_or_null(^"/root/SaveHub") as SaveHubScript if is_inside_tree() else null
		scope = hub.app if hub != null and hub.app != null else SaveScope.new("user://app")
	_record = {}
	scope.register(_participant)


## A copy of the saved data to change and pass to `_save_config`.
func _load_config_for_update() -> Dictionary:
	return _record.duplicate(true)


## Write `config` as the new record. On failure the old record stays, in
## memory and on disk.
func _save_config(config: Dictionary) -> bool:
	var previous := _record
	_record = config
	if _participant.scope() == null or not _participant.save_now():
		_record = previous
		push_warning("Could not save game settings")
		return false
	return true


static func _read_value(config: Dictionary, section: String, key: String, fallback: Variant) -> Variant:
	var values: Variant = config.get(section)
	return (values as Dictionary).get(key, fallback) if values is Dictionary else fallback


static func _write_value(config: Dictionary, section: String, key: String, value: Variant) -> void:
	if not config.get(section) is Dictionary:
		config[section] = {}
	config[section][key] = value


## A saved number, or `fallback` when it is missing or not a finite number.
static func _number(config: Dictionary, section: String, key: String, fallback: float) -> float:
	var value: Variant = _read_value(config, section, key, fallback)
	return float(value) if (value is float or value is int) and is_finite(float(value)) else fallback


static func _is_stable_asset_id(asset_id: String) -> bool:
	if asset_id.is_empty() or asset_id.length() > 128 or asset_id != asset_id.to_lower() \
			or asset_id.begins_with(".") or asset_id.ends_with("."):
		return false
	var has_separator := false
	for index in asset_id.length():
		var code := asset_id.unicode_at(index)
		var is_letter := code >= 97 and code <= 122
		var is_digit := code >= 48 and code <= 57
		if not is_letter and not is_digit and code not in [45, 46, 95]:
			return false
		if code == 46:
			has_separator = true
	return has_separator


func _reset_settings_values() -> void:
	_saved_master_volume = 1.0
	music_volume = 1.0
	sfx_volume = 1.0
	sensitivity = 1.0
	invert_y = false
	quality = default_quality(OS.has_feature("mobile"))


func _apply_all() -> void:
	_apply_audio()
	_apply_camera_settings()
	_apply_graphics()


func _apply_setting(key: StringName) -> void:
	match key:
		&"master_volume", &"music_volume", &"sfx_volume":
			_apply_audio()
		&"sensitivity", &"invert_y":
			_apply_camera_settings()
		&"quality":
			_apply_graphics()


func _apply_audio() -> void:
	_set_bus_volume(&"Master", master_volume)
	_set_bus_volume(&"Music", music_volume)
	_set_bus_volume(&"SFX", sfx_volume)


func _should_start_master_muted() -> bool:
	return OS.is_debug_build() or OS.has_feature("editor")


func _set_bus_volume(bus_name: StringName, linear_volume: float) -> void:
	var bus_index := AudioServer.get_bus_index(bus_name)
	if bus_index < 0:
		return
	AudioServer.set_bus_volume_db(bus_index, linear_to_db(maxf(linear_volume, 0.0001)))
	AudioServer.set_bus_mute(bus_index, is_zero_approx(linear_volume))


func _apply_camera_settings() -> void:
	for input_node in get_tree().get_nodes_in_group(&"chibi_input"):
		if is_instance_valid(input_node) and input_node.has_method("set_camera_settings"):
			input_node.call("set_camera_settings", sensitivity, invert_y)


func _apply_graphics() -> void:
	quality = clampi(quality, 0, QUALITY_LABELS.size() - 1)
	var viewport := get_viewport()
	if viewport != null:
		viewport.scaling_3d_scale = QUALITY_VIEWPORT_SCALE[quality]
		viewport.msaa_3d = QUALITY_MSAA[quality]
	_simple_lighting.set_on(quality == 0)
	RenderingServer.directional_soft_shadow_filter_set_quality(_shadow_filter_for_quality(_directional_high_filter_quality))
	RenderingServer.positional_soft_shadow_filter_set_quality(_shadow_filter_for_quality(_positional_high_filter_quality))
	if get_tree().current_scene != null:
		_apply_scene_shadow_quality(get_tree().current_scene)


func _get_project_shadow_filter_quality(setting_name: String, fallback: int) -> int:
	var value: Variant = ProjectSettings.get_setting_with_override(setting_name)
	if value == null:
		return fallback
	return clampi(int(value), RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_MAX - 1)


func _shadow_filter_for_quality(high_quality: int) -> int:
	match quality:
		0:
			return RenderingServer.SHADOW_QUALITY_SOFT_LOW
		1:
			return maxi(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, high_quality - 1)
		2:
			return high_quality
		_:
			return RenderingServer.SHADOW_QUALITY_SOFT_ULTRA


func _apply_scene_shadow_quality(node: Node) -> void:
	if node is Light3D and not node.is_in_group(&"preview_shadow_light"):
		var light := node as Light3D
		var instance_id := light.get_instance_id()
		if not _light_shadow_defaults.has(instance_id):
			_light_shadow_defaults[instance_id] = light.shadow_enabled
		light.shadow_enabled = bool(_light_shadow_defaults[instance_id]) and quality > 0
		if light is DirectionalLight3D:
			var directional_light := light as DirectionalLight3D
			if not _directional_shadow_distance_defaults.has(instance_id):
				_directional_shadow_distance_defaults[instance_id] = directional_light.directional_shadow_max_distance
			var authored_distance: float = _directional_shadow_distance_defaults[instance_id]
			var multiplier := ULTRA_SHADOW_DISTANCE_MULTIPLIER if quality == 3 else 1.0
			directional_light.directional_shadow_max_distance = authored_distance * multiplier
	for child in node.get_children():
		_apply_scene_shadow_quality(child)


func _on_scene_changed() -> void:
	_light_shadow_defaults.clear()
	_directional_shadow_distance_defaults.clear()
	call_deferred("_apply_graphics")
