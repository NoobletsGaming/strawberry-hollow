extends RefCounted
## Reads historical character metadata. All Chibi profiles share the same visual.

const CATALOG_PATH := "res://config/wardrobe.json"

static var session_preset := ""


static func selected_preset() -> String:
	if not session_preset.is_empty():
		return session_preset
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--character="):
			return argument.get_slice("=", 1)
	var settings := _game_settings()
	if settings != null and settings.has_method("get_selected_chibi"):
		var selected := str(settings.call("get_selected_chibi"))
		if not selected.is_empty():
			return selected
	return "chibi"


static func saved_character(id: String) -> Dictionary:
	var settings := _game_settings()
	if settings == null or not settings.has_method("get_custom_chibi"):
		return {}
	var record: Variant = settings.call("get_custom_chibi", id)
	return record if record is Dictionary else {}


static func _game_settings() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("GameSettings")


static func load_catalog() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
	return parsed if parsed is Dictionary else {}
