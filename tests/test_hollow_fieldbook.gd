extends "res://tests/sandboxed_test.gd"
## Test the actual marker instead of counting that a button exists.
const CHART := preload("res://features/hollow/journal/path_home.gd")
const VIEW := preload("res://ui/menu/journal/level_map_view.gd")
const THUMB := preload("res://ui/menu/character/chibi_thumbnail.gd")
var faults := 0
var record := {}


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, why: String) -> void:
	if not ok:
		faults += 1
		push_error("FIELDBOOK " + why)


func _person() -> Dictionary:
	return {"id":&"local_player","display_name":record.name,
		"appearance":record.look,"position":Vector3(0.4,0,0.8)}


func _run() -> void:
	var view := VIEW.new()
	root.add_child(view)
	var paper := LevelMapGeometry.new()
	var empty: Array[Dictionary] = []
	view.bind_level_map(paper,"Another map",empty)
	var face: TextureRect = view._local_marker_portrait
	for small in [false,true]:
		view.configure(small)
		for who in ["chibi","jade","shaun","invalid"]:
			var base: String = who if who != "invalid" else "chibi"
			record = CHART.appearance(who,{})
			face.set_meta(THUMB.REQUEST,"obsolete")
			view.set_local_marker_provider(_person)
			_expect(not record.look.has("portrait") and record.look.base == base
				and face.get_meta(THUMB.REQUEST, "") == str([THUMB.VISUAL_SCENE.resource_path, THUMB.View.PORTRAIT]),
				"Map marker did not request the shared Chibi portrait for " + who)
			if DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				_expect(face.texture != null and face.texture.get_width() > 0, "Missing portrait for " + who)
			_expect(view._local_marker_button.accessibility_name == base.capitalize(), "Incorrect name")
			_expect(view.get_local_marker_map_position(&"local_player").is_equal_approx(Vector2(0.4,0.8)),
				"Moving a portrait moved the feet")
		var badge: Button = view._local_marker_button
		var feet := badge.position + badge.size*0.5
		var spot := Rect2(0.385,0.78,0.03,0.04)
		paper.set_meta(&"marker_clearance",[spot])
		view.set_local_marker_provider(_person)
		var shifted := badge.position + badge.size*0.5
		var ink := Rect2(view._map_rect.position+spot.position*view._map_rect.size,spot.size*view._map_rect.size)
		_expect(badge.visible and not shifted.is_equal_approx(feet) and not Rect2(badge.position,badge.size).intersects(ink) \
			and view._local_marker_connector.visible and view.get_local_marker_map_position(&"local_player").is_equal_approx(Vector2(0.4,0.8)),
			"Ink hid the player or the badge covered a drawing")
		# Include the bare left and right margins of this square test map.
		var cover := Rect2(-view._map_rect.position/view._map_rect.size,
			view._map_viewport.size/view._map_rect.size)
		paper.set_meta(&"marker_clearance",[cover])
		view.set_local_marker_provider(_person)
		_expect(badge.visible and (badge.position+badge.size*0.5).is_equal_approx(feet),
			"Artwork took the only usable marker position")
		paper.remove_meta(&"marker_clearance")
		var saved := {"name":"Juniper","base":"jade","styles":{"hair":"shaun"},"colors":{"hair":"#33809b"}}
		var original := saved.duplicate(true)
		record = CHART.appearance("personal",saved)
		view.set_local_marker_provider(_person)
		_expect(not record.look.has("portrait") and record.look.styles == original.styles \
			and record.look.colors == original.colors and saved == original, "Lost a personal outfit")
		_expect(view._local_marker_button.accessibility_name == "Juniper", "Lost a personal name")
		if DisplayServer.get_name() == "headless":
			_expect(face.texture == null, "Previous painted face leaked to the wardrobe")
		view.set_local_marker_provider(Callable())
		_expect(not view._local_marker_button.visible and view._local_marker_appearance.is_empty(),
			"Previous player remained when walking away")
	view.free()
	print("HOLLOW_FIELDBOOK ", "FAIL" if faults > 0 else "PASS")
	quit(1 if faults > 0 else 0)
