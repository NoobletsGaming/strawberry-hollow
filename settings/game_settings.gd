extends Node

## Persisted player settings applied to audio, input, and the active viewport.

signal setting_changed(key: StringName, value: Variant)

const SETTINGS_PATH := "user://settings.cfg"
const SETTINGS_SECTION := "game"
const WARDROBE_SECTION := "wardrobe"
const CUSTOM_CHIBIS_KEY := "custom_chibis"
const SELECTED_CHIBI_KEY := "selected_chibi"
const WARDROBE_CATALOG_PATH := "res://config/wardrobe.json"
const STOCK_CHIBI_IDS := ["chibi", "jade", "shaun"]
const MAX_CUSTOM_CHIBI_NAME_LENGTH := 32
const QUALITY_LABELS := ["Low", "Medium", "High", "Ultra"]
const QUALITY_VIEWPORT_SCALE := [0.70, 0.85, 1.0, 1.15]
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
var quality: int = 2

## The saved master preference stays intact while development runs are temporarily muted.
var _saved_master_volume: float = 1.0
var _temporary_master_mute_active := false

## Override only for isolated saves in automated tests; empty uses the player's normal settings file.
var _settings_path_override := ""
var settings_path_override: String:
	get:
		return _settings_path_override
	set(value):
		_settings_path_override = value.strip_edges()
		if is_node_ready():
			_reset_settings_values()
			_load_settings()
			_load_wardrobe_settings()
			_apply_all()

var _custom_chibis: Dictionary = {}
var _selected_chibi := "chibi"

var _light_shadow_defaults: Dictionary[int, bool] = {}
var _directional_shadow_distance_defaults: Dictionary[int, float] = {}
var _directional_high_filter_quality: int = RenderingServer.SHADOW_QUALITY_SOFT_HIGH
var _positional_high_filter_quality: int = RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM


func _ready() -> void:
	_temporary_master_mute_active = _should_start_master_muted()
	_load_settings()
	_load_wardrobe_settings()
	_directional_high_filter_quality = _get_project_shadow_filter_quality(DIRECTIONAL_SHADOW_FILTER_SETTING, _directional_high_filter_quality)
	_positional_high_filter_quality = _get_project_shadow_filter_quality(POSITIONAL_SHADOW_FILTER_SETTING, _positional_high_filter_quality)
	_apply_all()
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
	if config == null:
		return {}
	config.set_value(WARDROBE_SECTION, CUSTOM_CHIBIS_KEY, _records_as_array(updated_records))
	if select_after_save:
		config.set_value(WARDROBE_SECTION, SELECTED_CHIBI_KEY, next_selection)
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
	if config == null:
		return false
	config.set_value(WARDROBE_SECTION, SELECTED_CHIBI_KEY, id)
	if not _save_config(config):
		return false
	_selected_chibi = id
	return true


func _same_setting_value(a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_FLOAT and typeof(b) == TYPE_FLOAT:
		return is_equal_approx(a, b)
	return a == b


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(_settings_path()) != OK:
		return
	_saved_master_volume = clampf(float(config.get_value(SETTINGS_SECTION, "master_volume", _saved_master_volume)), 0.0, 1.0)
	music_volume = clampf(float(config.get_value(SETTINGS_SECTION, "music_volume", music_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(config.get_value(SETTINGS_SECTION, "sfx_volume", sfx_volume)), 0.0, 1.0)
	sensitivity = clampf(float(config.get_value(SETTINGS_SECTION, "sensitivity", sensitivity)), 0.5, 2.0)
	invert_y = bool(config.get_value(SETTINGS_SECTION, "invert_y", invert_y))
	quality = clampi(int(config.get_value(SETTINGS_SECTION, "quality", quality)), 0, QUALITY_LABELS.size() - 1)


func _persist_settings() -> void:
	var config := _load_config_for_update()
	if config == null:
		return
	config.set_value(SETTINGS_SECTION, "master_volume", _saved_master_volume)
	config.set_value(SETTINGS_SECTION, "music_volume", music_volume)
	config.set_value(SETTINGS_SECTION, "sfx_volume", sfx_volume)
	config.set_value(SETTINGS_SECTION, "sensitivity", sensitivity)
	config.set_value(SETTINGS_SECTION, "invert_y", invert_y)
	config.set_value(SETTINGS_SECTION, "quality", quality)
	_save_config(config)


func _load_wardrobe_settings() -> void:
	_custom_chibis.clear()
	_selected_chibi = "chibi"
	var config := ConfigFile.new()
	if config.load(_settings_path()) != OK:
		return
	var saved_records: Variant = config.get_value(WARDROBE_SECTION, CUSTOM_CHIBIS_KEY, [])
	if saved_records is Array:
		for value in saved_records:
			if not value is Dictionary:
				continue
			var record := _sanitize_custom_chibi(value)
			var id := String(record.get("id", ""))
			if not record.is_empty() and not _is_stock_chibi_id(id):
				_custom_chibis[id] = record
	var saved_selection: Variant = config.get_value(WARDROBE_SECTION, SELECTED_CHIBI_KEY, "chibi")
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
			result.append(record.duplicate(true))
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


func _settings_path() -> String:
	return _settings_path_override if not _settings_path_override.is_empty() else SETTINGS_PATH


func _load_config_for_update() -> ConfigFile:
	var config := ConfigFile.new()
	var error := config.load(_settings_path())
	if error != OK and error != ERR_FILE_NOT_FOUND:
		push_warning("Could not read game settings: %s" % error_string(error))
		return null
	return config


func _save_config(config: ConfigFile) -> bool:
	var target_path := _settings_path()
	var temporary_path := target_path + ".tmp"
	var error := config.save(temporary_path)
	if error != OK:
		push_warning("Could not save game settings: %s" % error_string(error))
		return false
	error = DirAccess.rename_absolute(temporary_path, target_path)
	if error != OK:
		DirAccess.remove_absolute(temporary_path)
		push_warning("Could not replace game settings: %s" % error_string(error))
		return false
	return true


func _reset_settings_values() -> void:
	_saved_master_volume = 1.0
	music_volume = 1.0
	sfx_volume = 1.0
	sensitivity = 1.0
	invert_y = false
	quality = 2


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
