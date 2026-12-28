extends "res://tests/sandboxed_test.gd"

const Identity := preload("res://features/adventure_identity/adventure_identity.gd")
const WorldFormat := preload("res://addons/sh_world_format/world_format.gd")
const ROOT := "user://identity_fixture"

class Marker extends SaveParticipant:
	var value := 0

	func _init() -> void:
		key = &"marker"
		host_only = true

	func _save_data() -> Dictionary:
		return {"value": value}

	func _load_data(data: Variant, _loaded: SaveLoad) -> void:
		value = int(data.value) if data != null else 0

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr(message)


func _run() -> void:
	var scope := SaveScope.new(ROOT)
	var identity := Identity.new()
	scope.register(identity._participant)
	check(identity.select_character("rosie"), "Create Rosie")
	var rosie := identity.chibi_id()
	var home := identity.home_adventure_id()
	check(identity.has_character("rosie") and not identity.has_character("jade")
		and identity.is_selected("rosie"), "Listing characters leaves selection and homes intact")
	check(WorldFormat.is_canonical_uuid(rosie) and WorldFormat.is_canonical_uuid(home) and rosie != home,
		"Chibi and home IDs are distinct UUIDs")
	check(identity.select_character("clover"), "Create Clover")
	var clover := identity.chibi_id()
	var other_home := identity.home_adventure_id()
	check(clover != rosie and other_home != home, "New characters have distinct homes")
	check(identity.select_character("rosie") and identity.chibi_id() == rosie and identity.adventure_id() == home,
		"Reselecting after a rename or restyle preserves identity")
	check(not identity.set_guest_adventure("../bad") and identity.set_guest_adventure(other_home)
		and identity.adventure_id() == other_home and identity.home_adventure_id() == home,
		"Guest binding validates IDs and preserves home")
	identity.clear_guest_adventure()
	check(identity.adventure_id() == home, "Return to home")
	scope.close()
	identity.free()
	identity = Identity.new()
	scope = SaveScope.new(ROOT)
	scope.register(identity._participant)
	check(identity.has_character("clover") and identity.has_character("rosie")
		and not identity.has_character("jade"), "Only existing homes are offered on restart")
	check(identity.select_character("rosie") and identity.chibi_id() == rosie and identity.adventure_id() == home,
		"Identity survives reopening")
	var worlds := SaveHubScriptFixture.new()
	worlds.worlds_dir = ROOT.path_join("worlds")
	root.add_child(worlds)
	var paths: Array[String] = []
	for adventure: String in [home, other_home]:
		var session := WorldSession.new()
		session.world_id = &"intro"
		var service := WorldSaveService.new(worlds, adventure)
		session.add_service(service)
		root.add_child(session)
		session.start()
		var marker := Marker.new()
		service.scope.register(marker)
		marker.value = 17 if adventure == home else 29
		paths.append(service.scope.path_of(marker))
		marker.save_now()
		session.free()
	check(paths[0] != paths[1], "Same destination has separate paths")
	for index in 2:
		var file: Variant = JSON.parse_string(FileAccess.get_file_as_string(paths[index]))
		check(file is Dictionary and int(file.data.value) == (17 if index == 0 else 29),
			"Each adventure retains its own marker")
	_check_wardrobe()
	_check_clock_and_legacy(home, other_home, worlds.worlds_dir)
	scope.close()
	identity.free()
	worlds.free()
	print("Adventure identity: %d failures" % failures)
	quit(1 if failures else 0)


func _check_wardrobe() -> void:
	var settings := root.get_node("GameSettings")
	var identity := root.get_node("AdventureIdentity")
	var draft := {"name": "Rosie", "base": "jade", "styles": {"hair": "shaun"}}
	var rosie: Dictionary = settings.save_custom_chibi(draft, true)
	check(not rosie.is_empty() and identity.select_character(String(rosie.get("id", ""))), "Create Rosie in wardrobe")
	var rosie_id := String(identity.chibi_id())
	var rosie_home := String(identity.home_adventure_id())
	var clover: Dictionary = settings.save_custom_chibi(draft, true)
	check(not clover.is_empty() and identity.select_character(String(clover.get("id", "")))
		and identity.chibi_id() != rosie_id and identity.home_adventure_id() != rosie_home,
		"Identical looks receive distinct identities")
	var edited: Dictionary = settings.save_custom_chibi({
		"id": rosie.get("id"), "name": "Rose", "base": "shaun"
	}, true)
	check(not edited.is_empty() and identity.select_character(String(edited.get("id", "")))
		and identity.chibi_id() == rosie_id and identity.home_adventure_id() == rosie_home,
		"Renaming and restyling keeps the original identity")
	check(settings.select_chibi(String(clover.get("id", "")))
		and identity.select_character(String(clover.get("id", "")))
		and identity.select_character(String(rosie.get("id", "")))
		and identity.chibi_id() == rosie_id, "Switch back to the edited Chibi")


func _check_clock_and_legacy(home: String, other_home: String, worlds_dir: String) -> void:
	var hub := root.get_node("SaveHub")
	var old_worlds_dir: String = hub.worlds_dir
	hub.worlds_dir = worlds_dir
	var clock := root.get_node("WorldClock")
	clock.bind_adventure(home)
	clock.world_minutes = 2100.0
	clock.bind_adventure(other_home)
	check(is_equal_approx(clock.world_minutes, 1050.0), "A second adventure starts with a fresh clock")
	clock.world_minutes = 4200.0
	clock.bind_adventure(home)
	check(is_equal_approx(clock.world_minutes, 2100.0), "First adventure resumes its own clock")
	clock.bind_adventure(other_home)
	check(is_equal_approx(clock.world_minutes, 4200.0), "Second adventure resumes its own clock")
	clock.bind_adventure("")
	var legacy_dir := worlds_dir.path_join("intro")
	DirAccess.make_dir_recursive_absolute(legacy_dir)
	var legacy_path := legacy_dir.path_join("building.json")
	var legacy_bytes := "legacy level-only save, unchanged\n".to_utf8_buffer()
	var file := FileAccess.open(legacy_path, FileAccess.WRITE)
	file.store_buffer(legacy_bytes)
	file.close()
	var identity := root.get_node("AdventureIdentity")
	var previous_selector: String = identity._selector
	identity._selector = "missing_identity"
	var level := Node3D.new()
	root.add_child(level)
	var session := LivingWorld.open(level, &"intro", null, false)
	var saves := WorldSaveService.of(session)
	check(not saves.scope.authority and saves.scope.dir.contains("adventures/unavailable/levels/intro"),
		"Missing identity cannot open the old level-only save")
	var marker := Marker.new()
	saves.scope.register(marker)
	marker.value = 99
	check(not marker.save_now(), "Missing identity cannot write")
	level.free()
	identity._selector = previous_selector
	check(FileAccess.get_file_as_bytes(legacy_path) == legacy_bytes, "Legacy data remains byte-for-byte unchanged")
	clock.bind_adventure("")
	hub.worlds_dir = old_worlds_dir


class SaveHubScriptFixture extends "res://addons/sh_save/save_hub.gd":
	pass
