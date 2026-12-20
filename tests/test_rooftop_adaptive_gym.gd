extends "res://tests/sandboxed_test.gd"
## Checks the reversible Adaptive composition in the original Rooftop Gym.

const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const PARALLEL_GYM := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
const MAIN_MENU := preload("res://ui/menu/scripts/main_menu.gd")
const COMPOSITION := preload("res://levels/rooftop_gym/scripts/rooftop_adaptive_composition.gd")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[PASS] ", message)
	else:
		_failures += 1
		printerr("[FAIL] ", message)


func _run() -> void:
	_check_packed_composition()
	if not OS.get_cmdline_user_args().has("--adaptive-gym"):
		var fallback := GYM.instantiate() as Node3D
		root.add_child(fallback)
		await process_frame
		_check(not bool(fallback.call("is_adaptive_gym")) and fallback.call("get_active_player") == fallback.get_node_or_null("ChibiRunner"), "Original Gym defaults to the legacy fallback")
		fallback.free()

	var gym := GYM.instantiate() as Node3D
	gym.set("adaptive_gym", true)
	root.add_child(gym)
	await process_frame
	_check(bool(gym.call("is_adaptive_gym")), "Original Gym selects Adaptive when requested")
	var player := gym.get_node_or_null("Player")
	var session := gym.get_node_or_null("AdaptiveSession")
	var station := gym.get_node_or_null("Player/StationInteractor") as ChibiStationInteractor
	_check(player is ChibiPlayer and gym.call("get_active_player") == player, "Original Gym exposes its one Adaptive player")
	_check(session != null and session.get("player") == player, "Adaptive session binds the original Gym player")
	_check(station != null and player != null and station.character == player.get_node_or_null("Chibi"), "Station interaction binds the same Chibi body")
	if station != null and player != null:
		var presenter := player.get_node_or_null("Chibi/AnimationPresenter")
		_check(presenter != null and station.get_pose_receiver() != null and station.get_pose_receiver() == presenter.get("pose_receiver"), "Station pose receiver binds the player's animation presenter")
	_check(gym.get_node_or_null("PracticeHUD/TouchControls") != null, "Adaptive touch controls remain in the original Gym")
	_check(gym.get_node_or_null("ChibiRunner") == null and _count_players(gym) == 1, "Adaptive Gym contains one local player and no legacy runner")
	if session != null and player != null:
		var body := player.get_node_or_null("Chibi")
		var world := session.get("world_session") as Node
		_check(world != null and world.get_parent() == gym, "World session is owned by the original Gym")
		var traversal := player.get_node_or_null("Chibi/TraversalController")
		var pickup := session.get("pickup_adapter") as ChibiPickupAdapter
		var carry := session.get("carry_adapter") as ChibiCarryAdapter
		var wind := session.get("wind_adapter") as ChibiWindAdapter
		var water := session.get("water_adapter") as ChibiWaterAdapter
		_check(pickup != null and pickup.get("_character") == body, "Pickup binds the original Gym Chibi")
		_check(carry != null and carry.get("_character") == body and pickup != null and carry.get("_inventory") == pickup.inventory and carry.get("_hotbar") == pickup.hotbar, "Carry shares the pickup inventory and Chibi")
		_check(wind != null and wind.get("_character") == body and wind.get("_wind_field") == gym.get_node_or_null("WindTunnel"), "Wind binds the original Gym field and Chibi")
		_check(water != null and water.get("_character") == body and water.get("_input_source") == player and water.get("_traversal") == traversal, "Water binds the player and traversal controller")
		_check(traversal != null and station != null and traversal.get_node_or_null(traversal.get("external_priority_owner_path")) == station, "Traversal yields priority to the station interactor")

	# Compare authored placements to the retained parallel Gym without entering
	# its scene tree or claiming a second set of local controls.
	var reference := PARALLEL_GYM.instantiate() as Node3D
	var fixtures := [
		"Zone1_FlowAndSlides/StrawberryPickup",
		"Zone1_FlowAndSlides/VaultBar_Low",
		"Zone2_WallRunAndLedges/LedgeBeveled_Trimesh",
		"Zone4_AerialCircuit/Trampoline_01",
		"Zone4_AerialCircuit/ParkourPole_01",
		"Zone4_AerialCircuit/BalanceBeam_01",
		"Zone4_AerialCircuit/SlothLine_01",
		"Zone4_AerialCircuit/ZipLine_01",
		"Zone4_AerialCircuit/RopeSwing_01",
		"ClimbTower", "WindTunnel", "TowerDropCourse", "Zone5_SlopedSwimPool",
	]
	for path: String in fixtures:
		var actual := gym.get_node_or_null(path) as Node3D
		var expected := reference.get_node_or_null(path) as Node3D
		_check(actual != null and expected != null, "Both Gyms contain " + path)
		if actual != null and expected != null:
			_check(_relative_transform(actual, gym).is_equal_approx(_relative_transform(expected, reference)), "Placement matches for " + path)
	_check(gym.get_node_or_null("Zone2_WallRunAndLedges/LedgeGripLips") != null, "Original Gym includes the ledge grip lips")
	_check(gym.get_node_or_null("FootplantCourse") != null, "Original Gym includes the foot placement course")
	reference.free()
	if session != null and session.has_method("return_to_atlas"):
		var returned := {"id": &""}
		session.connect("return_to_atlas_requested", func(id: StringName) -> void: returned["id"] = id)
		current_scene = gym
		MAIN_MENU.request_atlas_return(&"character_practice")
		session.call("return_to_atlas")
		_check(returned["id"] == &"rooftop_gym" and MAIN_MENU._pending_atlas_return_destination == &"rooftop_gym", "Return requests the original Rooftop Gym pin after a prior practice selection")
		await scene_changed
		await process_frame
		var atlas := current_scene.call("get_atlas_preview") as Control if current_scene != null and current_scene.has_method("get_atlas_preview") else null
		_check(atlas != null and StringName(atlas.get("selected_destination_id")) == &"rooftop_gym", "Returned Atlas selects the original Gym pin")
	else:
		_check(false, "Adaptive session provides Atlas return")
		gym.queue_free()
	await process_frame
	print("Adaptive Gym checks: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)


func _relative_transform(node: Node3D, ancestor: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var cursor: Node = node
	while cursor != null and cursor != ancestor:
		if cursor is Node3D:
			result = (cursor as Node3D).transform * result
		cursor = cursor.get_parent()
	return result


func _count_players(node: Node) -> int:
	var count := 1 if node is ChibiPlayer else 0
	for child in node.get_children():
		count += _count_players(child)
	return count


func _check_packed_composition() -> void:
	var fixture := Node3D.new()
	fixture.name = "GymCompositionFixture"
	var zone := Node3D.new()
	zone.name = "Zone2_WallRunAndLedges"
	fixture.add_child(zone)
	zone.owner = fixture
	COMPOSITION.add_course(fixture, fixture)
	COMPOSITION.add_player_and_hud(fixture, fixture)
	var packed := PackedScene.new()
	var error := packed.pack(fixture)
	_check(error == OK, "Adaptive composition packs successfully")
	if error == OK:
		var restored := packed.instantiate()
		for path: String in ["Player", "Player/StationInteractor", "PracticeHUD/TouchControls", "Zone2_WallRunAndLedges/LedgeGripLips", "FootplantCourse"]:
			_check(restored.get_node_or_null(path) != null, "Packed composition retains " + path)
		restored.free()
	fixture.free()
