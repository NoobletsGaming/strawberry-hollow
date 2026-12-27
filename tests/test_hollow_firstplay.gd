extends "res://tests/sandboxed_test.gd"
## A normal title never borrows the private story preview's starting selection.
const TITLE := "res://ui/menu/main_menu.tscn"
const ENTRY := preload("res://features/hollow/story_entry.gd")
const KEY := "hollow/story_preview"
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error("FIRSTPLAY " + detail)


func _atlas(request: StringName, chosen: StringName, launch_focus: bool) -> Control:
	var menu := current_scene
	if request.is_empty():
		var play := menu.get_node("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
		play.pressed.emit()
		play.pressed.emit()
	else:
		menu.call("_open_atlas", request)
	await create_timer(0.55).timeout
	await process_frame
	var view := menu.get_node_or_null("AtlasPreview") as Control
	_expect(view != null and view.is_visible_in_tree(), "No Atlas")
	if not view:
		return null
	_expect(view.get("selected_destination_id") == chosen and not menu.get("_transitioning"), "Wrong first selection")
	var card := view.get_node("DesignCanvas/Postcard")
	var launch := card.get_node("LaunchButton") as BaseButton
	_expect(card.get("current_destination") == chosen and not launch.disabled, "Stale card")
	_expect(launch.has_focus() == launch_focus, "Wrong focus on launch")
	if launch_focus:
		_expect(root.gui_get_focus_owner() == launch and launch.is_visible_in_tree() \
			and card.get_node("TitleLabel").text == "Change can be scary..." \
			and launch.get_node("LaunchLabel").text == "Play", "Fresh launch is not actionable")
	return view


func _back() -> void:
	current_scene.call("_return_to_title")
	await create_timer(0.55).timeout
	await process_frame
	_expect(not current_scene.has_node("AtlasPreview"), "Atlas did not close")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280,720)
	var original: Variant = ProjectSettings.get_setting(KEY, null)
	ProjectSettings.set_setting(KEY, false)
	if change_scene_to_file(TITLE) != OK:
		quit(1)
		return
	await scene_changed
	await process_frame
	var clock := root.get_node("WorldClock")
	var save := root.get_node("SaveHub")
	var identity := root.get_node("AdventureIdentity")
	var before := [identity.chibi_id(),clock.world_minutes,save.world_scopes().size()]
	await _atlas(&"", &"rooftop_gym", false)
	await _back()
	ProjectSettings.set_setting(KEY, true)
	var a := await _atlas(&"", &"intro", true)
	if a:
		var pins := a.get_node("DesignCanvas/MapViewport/WorldMap")
		var roof := pins.get_node("RooftopGymPin") as BaseButton
		roof.grab_focus()
		await process_frame
		_expect(a.get("selected_destination_id") == &"rooftop_gym" and roof.has_focus() \
			and not ENTRY.focus_postcard(a), "The preview stole another destination")
		var book: String = a.get("catalog_path")
		a.set("catalog_path","res://tests/example-atlas.json")
		_expect(not ENTRY.offer(a,&""), "Custom catalogue was overridden")
		a.set("catalog_path",book)
		var atlas: RefCounted = a.get("catalog")
		var record: Dictionary = atlas.get("destinations")[&"intro"]
		record.enabled = false
		_expect(not ENTRY.offer(a,&""), "Unavailable story was forced")
		record.enabled = true
		_expect(not ENTRY.offer(a,&"first_steps"), "Explicit return lost")
	await _back()
	await _atlas(&"rooftop_gym", &"rooftop_gym", false)
	await _back()
	await _atlas(&"", &"intro", true)
	await _back()
	_expect([identity.chibi_id(),clock.world_minutes,save.world_scopes().size()] == before,
		"Opening postcards changed identity, adventure time or active scopes")
	ProjectSettings.set_setting(KEY, original)
	print("HOLLOW_FIRSTPLAY ", "PASS" if not failures else "FAIL")
	quit(0 if not failures else 1)
