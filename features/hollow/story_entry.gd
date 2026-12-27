extends RefCounted
## The protected play copy opens on Chibi's own postcard. A destination
## chosen by the player, the normal game's catalogue and LAN still win.
const ATLAS := preload("res://ui/menu/atlas/atlas_catalog.gd")
const INTRO := &"intro"


static func offer(atlas: Control, requested: StringName) -> bool:
	if not requested.is_empty() or ProjectSettings.get_setting("hollow/story_preview", false) != true:
		return false
	if atlas.get("catalog_path") != ATLAS.DEFAULT_PATH or ATLAS.default_path() != ATLAS.DEFAULT_PATH:
		return false
	var catalog: ATLAS = atlas.get("catalog")
	var card: Dictionary = catalog.destinations.get(INTRO, {})
	if not card.get("enabled", false) or not card.get("solo", false) \
			or card.get("scene", "") != "res://levels/act_i/opening.tscn" \
			or not INTRO in atlas.get("destination_order"):
		return false
	atlas.call("_set_selected_destination", INTRO)
	return atlas.get("selected_destination_id") == INTRO


static func focus_postcard(atlas: Control) -> bool:
	# Do not redirect a later selection or focus a hidden/disabled card.
	if atlas.get("selected_destination_id") != INTRO:
		return false
	var launch := atlas.get_node_or_null("DesignCanvas/Postcard/LaunchButton") as BaseButton
	if not launch or launch.disabled or launch.focus_mode != Control.FOCUS_ALL or not launch.is_visible_in_tree():
		return false
	launch.grab_focus()
	return launch.has_focus()
