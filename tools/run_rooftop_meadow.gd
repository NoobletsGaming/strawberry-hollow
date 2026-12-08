extends SceneTree

const TITLE_SCENE_PATH := "res://ui/menu/main_menu.tscn"
const ROOFTOP_SCENE_PATH := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"
const SettingsStore := preload("res://settings/game_settings.gd")
const LANDSCAPE_DESKTOP := Vector2i(1280, 720)
const LANDSCAPE_TOUCH := Vector2i(844, 390)
const GRASS_INTERACTION_LAYER := 17
const REACTIVE_GRASS_SHADER := "res://features/vegetation/reactive_grass/reactive_grass_tinted.gdshader"
const PLANT_RESPONSE_SCRIPT := "res://features/vegetation/plant_response/plant_proximity_response.gd"
const FOLIAGE_SHADER := "res://assets/environment/woodland/foliage.gdshader"
const FOLIAGE_SHADER_RESOURCE: Shader = preload("res://assets/environment/woodland/foliage.gdshader")
const PEBBLE_SCENE_PATH := "res://assets/environment/woodland/valley_understory/painted_pebbles.glb"
const DESKTOP_ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_forward", &"move_back"]

var _touch_input := false
var _capture := false
var _response_enabled := true
var _output_dir := ""
var _runner: ParkourController
var _gym: Node3D
var _field: Node3D
var _patch: Node3D
var _grass_system: Node
var _interaction_owner: Node
var _proxy: MeshInstance3D
var _plant_response: Node
var _pebble_control: Node3D
var _decorative_visual_snapshots: Array[Dictionary] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	_touch_input = arguments.has("--mobile-menu") or arguments.has("--simulated-landscape-touch")
	_capture = arguments.has("--capture")
	_response_enabled = not arguments.has("--vegetation-response=off")
	_output_dir = _argument_value(arguments, "--output=")
	if _output_dir.is_empty():
		_output_dir = "user://rooftop-meadow-%s-%d" % ["on" if _response_enabled else "off", OS.get_process_id()]
	if _touch_input or DisplayServer.get_name() == "headless":
		root.size = LANDSCAPE_TOUCH if _touch_input else LANDSCAPE_DESKTOP
	else:
		root.size = LANDSCAPE_DESKTOP
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_output_dir))
	print("ROOFTOP MEADOW CONFIG input=", "landscape-touch" if _touch_input else "desktop",
		" response=", "on" if _response_enabled else "off", " capture=", _capture,
		" viewport=", root.size, " output=", ProjectSettings.globalize_path(_output_dir))

	if not await _launch_rooftop_from_startup():
		_fail("Startup → Title → Atlas → Rooftop Gym did not complete.")
		return
	_gym = current_scene
	_runner = _gym.get_node_or_null("ChibiRunner") as ParkourController
	_field = _gym.get_node_or_null("RaisedMeadow") as Node3D
	_patch = _field.get_node_or_null("GrassPatch") as Node3D if _field != null else null
	_grass_system = root.get_node_or_null("SimpleGrass")
	_interaction_owner = _field.get_node_or_null("GrassInteraction") if _field != null else null
	if not _check(_runner != null and _field != null and _patch != null
			and _interaction_owner != null and _grass_system != null,
			"Rooftop Gym should contain RaisedMeadow, its grass patch and interaction owner, and SimpleGrass."):
		return
	_plant_response = _find_method_node(_gym, "get_registered_plant_count")
	if not _check(_plant_response != null and _plant_response.get_script() != null
			and str(_plant_response.get_script().resource_path) == PLANT_RESPONSE_SCRIPT,
			"Rooftop Gym should bind the shared PlantProximityResponse manager."):
		return
	if not _check(int(_plant_response.call("get_registered_plant_count")) >= 3,
			"Both small mushrooms and the bellflowers should register when the meadow binds its runner."):
		return
	if not _check(_runner.global_position.distance_to(Vector3(0.0, _runner.global_position.y, 6.0)) < 1.5,
			"The regression should begin at Rooftop Gym's normal runner spawn."):
		return
	if _capture and DisplayServer.get_name() == "headless":
		_fail("--capture requires a graphical Godot run.")
		return
	_runner.chibi_input.set_touch_mode(_touch_input)
	_runner.touch_hud.hide()
	for _frame in range(45):
		await physics_frame
	if not _check(_runner.is_on_floor(), "Chibi should settle on the Rooftop Gym spawn deck."):
		return
	_print_renderer_info()
	if not await _check_patch_assets():
		return
	if not await _check_plant_stage_registration():
		return
	if not await _setup_decorative_controls():
		return

	# The clear plaza line ends at the foot of the east-side ramp. Keep this as
	# real runner input so slope, collision and activation are covered together.
	var approach := Vector3(_field.global_position.x + 9.2, 0.0, _field.global_position.z)
	if not await _move_to(approach, false, 1200):
		_fail("Chibi could not walk from the normal spawn to the meadow ramp approach.")
		return
	if not await _check_stable_contact(0.0, 0.18, "ramp approach deck"):
		return

	var field_center := _field.global_position
	var entry := Vector3(field_center.x + 4.65, 0.65, field_center.z)
	if not await _move_to(entry, false, 720):
		_fail("Chibi could not walk up the east ramp onto the raised bed.")
		return
	if not await _check_stable_contact(0.65, 0.20, "raised meadow top"):
		return
	if not await _check_ray_hits("GroundCollision/BodyShape", entry, 0.65, "raised soil top"):
		return
	if not await _wait_for_interaction_state(true):
		return

	var patch_center := _patch.global_position
	patch_center.y = 0.65
	if not await _move_to(patch_center, false, 900):
		_fail("Chibi could not travel from the ramp into the grass patch.")
		return
	if not await _wait_for_interaction_state(true):
		return
	if not await _check_grass_response_state(true):
		return
	var far_patch_point := patch_center + Vector3(-3.0, 0.0, 0.0)
	if not await _move_to(far_patch_point, true, 600):
		_fail("Chibi could not sprint across the grass patch.")
		return
	if not await _jump_and_land(0.65):
		return
	if not await _move_to(patch_center, false, 600):
		_fail("Chibi could not return to the meadow center after landing.")
		return
	if not _check_decorative_controls_unchanged("grass route"):
		return
	if _capture and not await _capture_fixed_views(patch_center):
		return
	if not await _check_fungus_and_growables(patch_center):
		return
	if not _check_decorative_controls_unchanged("fungus and small-growable route"):
		return

	# Check the complete rock shape, then drop Chibi over the cap to measure
	# stable support independently of the angle or timing of a jump.
	var stone_shape := _field.get_node_or_null("MossStoneCollision/StoneShape") as CollisionShape3D
	if not _check(stone_shape != null and stone_shape.shape != null,
			"The Olive Cushion must retain its authored StoneShape collision."):
		return
	var stone_bounds := _global_collision_aabb(stone_shape)
	if not _check(stone_bounds.size.x > 0.8 and stone_bounds.size.y > 0.35 and stone_bounds.size.z > 0.55,
			"The Olive Cushion collision should include its full stone body, not only a thin top surface."):
		return
	var stone_side_y := stone_bounds.position.y + stone_bounds.size.y * 0.5
	var side_start := Vector3(stone_bounds.end.x + 0.8, stone_side_y, stone_bounds.get_center().z)
	var side_end := Vector3(stone_bounds.position.x - 0.8, stone_side_y, stone_bounds.get_center().z)
	if not await _check_ray_between_hits_body(side_start, side_end,
			stone_shape.get_parent() as StaticBody3D, "Olive Cushion side"):
		return
	var stone_approach := Vector3(stone_bounds.get_center().x + 1.15, 0.65, stone_bounds.get_center().z)
	if not await _move_to(stone_approach, false, 720):
		_fail("Chibi could not reach the approach beside the Olive Cushion.")
		return
	var stone_top := Vector3(stone_bounds.get_center().x, stone_bounds.end.y, stone_bounds.get_center().z)
	_runner.reset_for_respawn(stone_top + Vector3.UP * 0.18)
	for _frame in range(35):
		await physics_frame
	if not await _check_stable_contact(stone_bounds.end.y, 0.24, "Olive Cushion top"):
		return
	if not await _check_ray_hits("MossStoneCollision/StoneShape", stone_top, stone_bounds.end.y, "Olive Cushion top"):
		return
	if not _check_decorative_controls_unchanged("Olive Cushion contact"):
		return

	# Walk back onto the grass, leave the bed on the ramp, confirm the render
	# pass releases at distance, and return through the same ordinary route.
	if not await _move_to(patch_center, false, 720):
		_fail("Chibi could not leave the stone and return to the meadow surface.")
		return
	var deck_departure := Vector3(field_center.x + 16.5, 0.0, field_center.z)
	if not await _move_to(deck_departure, false, 900):
		_fail("Chibi could not leave the raised bed by its ramp.")
		return
	if not await _wait_for_interaction_state(false):
		return
	if not await _move_to(entry, false, 900):
		_fail("Chibi could not return to the raised meadow by its ramp.")
		return
	if not await _wait_for_interaction_state(true):
		return
	if not await _check_stable_contact(0.65, 0.20, "meadow return"):
		return
	if not await _move_to(patch_center, false, 600) \
			or not await _move_to(patch_center + Vector3(0.0, -0.65, 4.5), false, 600):
		_fail("Chibi could not step off the low side of the grass bed onto the rooftop deck.")
		return
	for _frame in range(22):
		await physics_frame
	if not await _check_stable_contact(0.0, 0.15, "deck below the low meadow edge"):
		return

	_set_move(Vector2.ZERO)
	_runner.touch_hud.show()
	var proxy_path := str(_proxy.get_path()) if is_instance_valid(_proxy) else "<not present>"
	_action(&"ui_cancel", true)
	await process_frame
	_action(&"ui_cancel", false)
	if not await _wait_until(func() -> bool:
		var resume := _runner.touch_hud.find_child("ResumeButton", true, false) as BaseButton
		return resume != null and resume.is_visible_in_tree()
	, 180):
		_fail("The gameplay pause journal should open before leaving Rooftop Gym.")
		return
	var options_tab := _runner.touch_hud.find_child("OptionsTabButton", true, false) as BaseButton
	if options_tab == null:
		_fail("The gameplay journal should expose Options.")
		return
	await _click(_center(options_tab), _touch_input)
	var quit_button := _runner.touch_hud.find_child("QuitToMainMenuButton", true, false) as Button
	if quit_button == null or not quit_button.is_visible_in_tree():
		_fail("Options should expose Quit to Main Menu.")
		return
	await _click(_center(quit_button), _touch_input)
	if not await _wait_for_scene(TITLE_SCENE_PATH, 600):
		_fail("Quit to Main Menu should leave Rooftop Gym through its normal level exit.")
		return
	for _frame in range(2):
		await process_frame
	var cleaned := not bool(_grass_system.call("is_interactive")) \
		and not _grass_system.is_processing() \
		and not is_instance_valid(_gym)
	print("EXIT cleanup=", cleaned, " prior_proxy=", proxy_path,
		" pass_active=", _grass_system.call("is_interactive"), " pass_processing=", _grass_system.is_processing())
	if not _check(cleaned, "Leaving Rooftop Gym should free the field and release every grass interaction pass."):
		return
	var title := current_scene
	var play := title.get_node_or_null("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	if play == null:
		_fail("Title should provide Play after leaving Rooftop Gym.")
		return
	await _click(_center(play), _touch_input)
	if not await _wait_until(func() -> bool:
		var atlas := title.get_node_or_null("AtlasPreview") as Control
		return atlas != null and atlas.is_visible_in_tree()
	, 180):
		_fail("Play should return to the Atlas after meadow cleanup.")
		return
	_print_run_summary()
	quit(0)


func _launch_rooftop_from_startup() -> bool:
	var startup_path := str(ProjectSettings.get_setting("application/run/main_scene"))
	print("ENTRY startup=", startup_path)
	if startup_path.is_empty() or change_scene_to_file(startup_path) != OK:
		print("ENTRY failed to queue Startup")
		return false
	if not await _wait_for_scene(TITLE_SCENE_PATH, 1200):
		print("ENTRY timed out waiting for Title; scene=", current_scene.scene_file_path if current_scene != null else "<none>")
		return false
	await process_frame
	var title := current_scene
	print("ENTRY title=", title.scene_file_path)
	var settings := root.get_node_or_null("GameSettings") as SettingsStore
	if settings != null:
		settings.settings_path_override = "user://rooftop-meadow-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
		print("SETTINGS isolated=", settings.settings_path_override)
	var play := title.get_node_or_null("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	if play == null:
		print("ENTRY missing Play control")
		return false
	print("ENTRY Play visible=", play.is_visible_in_tree(), " focus=", play.has_focus(), " center=", _center(play))
	await _click(_center(play), _touch_input)
	if not await _wait_until(func() -> bool:
		var atlas := title.get_node_or_null("AtlasPreview") as Control
		return atlas != null and atlas.is_visible_in_tree() and not bool(title.get("_transitioning"))
	, 180):
		print("ENTRY Play did not expose Atlas")
		return false
	var atlas := title.get_node_or_null("AtlasPreview") as Control
	var world_map := atlas.get_node_or_null("DesignCanvas/MapViewport/WorldMap") as Control
	var postcard := atlas.get_node_or_null("DesignCanvas/Postcard") as Control
	var pin := world_map.get_node_or_null("RooftopGymPin") as BaseButton if world_map != null else null
	var launch := postcard.get_node_or_null("LaunchButton") as BaseButton if postcard != null else null
	if pin == null or launch == null:
		print("ENTRY missing rooftop pin/launch pin=", pin, " launch=", launch)
		return false
	# The menu regression owns atlas panning and pin input. Activate the real pin here.
	pin.emit_signal("destination_activated", &"rooftop_gym")
	if not await _wait_until(func() -> bool:
		return StringName(atlas.get("selected_destination_id")) == &"rooftop_gym" and not launch.disabled
	, 180):
		print("ENTRY rooftop pin selection failed selected=", atlas.get("selected_destination_id"), " disabled=", launch.disabled)
		return false
	launch.pressed.emit()
	if not await _wait_for_scene(ROOFTOP_SCENE_PATH, 900):
		print("ENTRY launch timed out; scene=", current_scene.scene_file_path if current_scene != null else "<none>")
		return false
	for _frame in range(240):
		if root.get_node_or_null("AtlasCloudTransition") == null \
				and root.get_node_or_null("TransitionRevealOwner") == null:
			break
		await process_frame
	return current_scene != null and current_scene.scene_file_path == ROOFTOP_SCENE_PATH


func _check_patch_assets() -> bool:
	var expected_size := Vector2(7.2, 5.2)
	var patch_size: Variant = _patch.get("patch_size")
	if typeof(patch_size) == TYPE_VECTOR2 and not _check(Vector2(patch_size).distance_to(expected_size) < 0.05,
			"The authored grass patch should keep its 7.2 × 5.2 m coverage."):
		return false
	var grass := _patch.get_node_or_null("Grass") as MultiMeshInstance3D
	var material := grass.material_override as ShaderMaterial if grass != null else null
	if not _check(material != null and material.shader != null
			and material.shader.resource_path == REACTIVE_GRASS_SHADER
			and grass.multimesh != null and grass.multimesh.instance_count > 1200,
			"The raised bed should populate the patch with the shared reactive grass shader."):
		return false
	if not _check(_field.has_method("bind_runner") and _interaction_owner.has_method("bind_runner"),
			"The field and shared interaction owner should expose their runner binding APIs."):
		return false
	print("FIELD position=", _field.global_position, " patch=", _patch.global_position,
		" patch_size=", patch_size, " material=", material.shader.resource_path)
	return true


func _check_plant_stage_registration() -> bool:
	var standing_height := _runner.config.capsule_height * _runner.global_basis.y.length()
	if not _check(bool(_plant_response.call("is_stage_eligible", standing_height - 0.001))
			and not bool(_plant_response.call("is_stage_eligible", standing_height))
			and not bool(_plant_response.call("is_stage_eligible", standing_height + 0.001)),
			"Growable stage eligibility should use a strict cutoff at Chibi's scaled standing height."):
		return false
	var count_before: int = int(_plant_response.call("get_registered_plant_count"))
	var root := Node3D.new()
	root.name = "DynamicGrowableRegistrationProbe"
	root.position = Vector3(0.0, 0.65, 50.0)
	_field.add_child(root)
	var mesh := MeshInstance3D.new()
	mesh.mesh = SphereMesh.new()
	var foliage_material := ShaderMaterial.new()
	foliage_material.shader = FOLIAGE_SHADER_RESOURCE
	mesh.material_override = foliage_material
	root.add_child(mesh)
	var meshes: Array[MeshInstance3D] = [mesh]
	await process_frame
	if not _check(bool(_plant_response.call("register_plant", root, meshes, standing_height - 0.001))
			and int(_plant_response.call("get_registered_plant_count")) == count_before + 1,
			"A small growable placed after level load should register through the shared scene API."):
		root.queue_free()
		return false
	mesh.set_instance_shader_parameter("creek_contact_bend", Vector3(0.12, 0.0, 0.0))
	if not _check(not bool(_plant_response.call("set_plant_stage", root, meshes, standing_height))
			and int(_plant_response.call("get_registered_plant_count")) == count_before
			and _instance_bend_is_zero(mesh),
			"Changing a growable to the exact standing-height stage should unregister its response."):
		root.queue_free()
		return false
	if not _check(not bool(_plant_response.call("register_plant", root, meshes, standing_height + 0.001))
			and int(_plant_response.call("get_registered_plant_count")) == count_before,
			"A growable taller than Chibi should stay outside the small-plant response."):
		root.queue_free()
		return false
	if not _check(bool(_plant_response.call("set_plant_stage", root, meshes, standing_height - 0.001))
			and int(_plant_response.call("get_registered_plant_count")) == count_before + 1,
			"Changing a dynamic growable back below the cutoff should register the new stage."):
		root.queue_free()
		return false
	_plant_response.call("unregister_plant", root)
	var removed := int(_plant_response.call("get_registered_plant_count")) == count_before
	root.queue_free()
	await process_frame
	return _check(removed, "Removing a dynamically registered growable should leave no stale registration.")


func _check_fungus_and_growables(patch_center: Vector3) -> bool:
	var fungus := _field.get_node_or_null("FungusBlock") as Node3D
	var shape_node := _field.get_node_or_null("FungusBlock/SolidBody/CollisionShape3D") as CollisionShape3D
	if not _check(fungus != null and shape_node != null and shape_node.shape is ConvexPolygonShape3D,
			"The reusable fungus step should expose its full convex collider in the meadow."):
		return false
	var bounds := _global_collision_aabb(shape_node)
	if not _check(bounds.size.x > 0.70 and bounds.size.y > 0.55 and bounds.size.z > 0.70,
			"The fungus collider should cover the cap's full side and top, not a thin landing plane."):
		return false
	var top := Vector3(bounds.get_center().x, bounds.end.y, bounds.get_center().z)
	if not await _check_ray_hits("FungusBlock/SolidBody/CollisionShape3D", top, bounds.end.y, "fungus block top"):
		return false
	var side_y := bounds.position.y + bounds.size.y * 0.50
	var side_start := Vector3(bounds.end.x + 0.45, side_y, bounds.get_center().z)
	var side_end := Vector3(bounds.position.x - 0.45, side_y, bounds.get_center().z)
	var body := shape_node.get_parent() as StaticBody3D
	if not await _check_ray_between_hits_body(side_start, side_end, body, "fungus block side"):
		return false
	print("FUNGUS bounds=", bounds, " collider=", shape_node.shape.get_class())

	# Walk the clear grass line opposite the ramp first. This confirms the new
	# feature leaves the established straight crossing open.
	var field_center := _field.global_position
	var clear_end := Vector3(field_center.x - 3.8, 0.65, field_center.z)
	if not await _move_to(clear_end, false, 720):
		_fail("Chibi could not walk the clear straight grass line opposite the ramp.")
		return false
	if not await _check_stable_contact(0.65, 0.20, "clear grass line beside fungus step"):
		return false
	if not await _move_to(patch_center, false, 600):
		_fail("Chibi could not return to the grass after the clear-line check.")
		return false

	var mushroom_a := _field.get_node_or_null("SmallMushroomA") as Node3D
	var mushroom_b := _field.get_node_or_null("SmallMushroomB") as Node3D
	var bellflowers := _field.get_node_or_null("SmallBellflowers") as Node3D
	if not _check(mushroom_a != null and mushroom_b != null and bellflowers != null,
			"The raised meadow should include two small mushrooms and rooted bellflowers."):
		return false
	if not await _check_growable_response(mushroom_a, "small mushroom A", true):
		return false
	if not await _check_growable_response(mushroom_b, "small mushroom B", false):
		return false
	if not await _check_growable_response(bellflowers, "small bellflowers", false):
		return false

	# Walk up from the plant cluster and use the actual collider as a landing
	# surface. The swept side and downward ray above check the other two faces.
	var approach := fungus.global_position + Vector3(1.05, 0.0, 0.0)
	approach.y = 0.65
	if not await _move_to(approach, false, 720):
		_fail("Chibi could not reach the fungus step from the grass side.")
		return false
	_runner.reset_for_respawn(top + Vector3.UP * 0.18)
	for _frame in range(35):
		await physics_frame
	if not await _check_stable_contact(bounds.end.y, 0.24, "fungus block top"):
		return false
	if not await _check_ray_hits("FungusBlock/SolidBody/CollisionShape3D", top, bounds.end.y, "fungus block landing"):
		return false
	if not await _move_to(patch_center, false, 720):
		_fail("Chibi could not step back down from the fungus block to the grass.")
		return false
	return await _check_decorative_controls_unchanged("fungus block support")


func _check_growable_response(plant_root: Node3D, label: String, capture_view: bool) -> bool:
	var meshes := _mesh_instances_under(plant_root)
	if not _check(not meshes.is_empty(), "%s should provide mesh instances to the shared response." % label):
		return false
	var has_foliage_shader := false
	var mesh_transforms: Array[Transform3D] = []
	for mesh in meshes:
		mesh_transforms.append(mesh.transform)
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface) as ShaderMaterial
			if material != null and material.shader == FOLIAGE_SHADER_RESOURCE:
				has_foliage_shader = true
	if not _check(has_foliage_shader,
			"%s should use the shared foliage shader for its opted-in bend." % label):
		return false
	var anchored := plant_root.global_transform
	var start := plant_root.global_position + Vector3(1.55, 0.0, 0.0)
	var near := plant_root.global_position + Vector3(0.10, 0.0, 0.0)
	var leave := plant_root.global_position + Vector3(3.2, 0.0, 0.0)
	start.y = 0.65
	near.y = 0.65
	leave.y = 0.65
	if not await _move_to(start, false, 800):
		_fail("Chibi could not reach the approach beside %s." % label)
		return false
	if not await _move_to(near, false, 360):
		_fail("Chibi could not walk close enough to %s." % label)
		return false
	var peak := 0.0
	for _frame in range(20):
		await physics_frame
		peak = maxf(peak, _growable_bend_size(meshes))
	var expected_to_bend := _response_enabled
	if expected_to_bend and not _check(peak > 0.008, "%s should bend as Chibi pauses nearby (peak %.4f)." % [label, peak]):
		return false
	if not expected_to_bend and not _check(peak < 0.006, "%s should stay still with response disabled." % label):
		return false
	print("GROWABLE label=", label, " peak_bend=", peak, " root=", plant_root.global_position)
	if capture_view and _capture and not await _capture_fungus_view():
		return false
	if not await _move_to(leave, false, 720):
		_fail("Chibi could not leave %s after the proximity check." % label)
		return false
	var settled := 0.0
	for _frame in range(72):
		await physics_frame
		settled = _growable_bend_size(meshes)
	if not _check(settled < 0.006, "%s should return to its rooted rest pose after Chibi moves away (bend %.4f)." % [label, settled]):
		return false
	if not _check(plant_root.global_transform.is_equal_approx(anchored), "%s should keep its root anchored." % label):
		return false
	for index in meshes.size():
		if not _check(is_instance_valid(meshes[index])
				and meshes[index].transform.is_equal_approx(mesh_transforms[index]),
				"%s should bend through the foliage shader while keeping authored mesh transforms." % label):
			return false
	return true


func _growable_bend_size(meshes: Array[MeshInstance3D]) -> float:
	var size := 0.0
	for mesh in meshes:
		if not is_instance_valid(mesh):
			continue
		var bend: Variant = mesh.get_instance_shader_parameter("creek_contact_bend")
		if bend is Vector3:
			size = maxf(size, (bend as Vector3).length())
	return size


func _capture_fungus_view() -> bool:
	var fungus := _field.get_node("FungusBlock") as Node3D
	var original_camera := _runner.camera_ctrl.active_camera
	var camera := Camera3D.new()
	camera.name = "FungusAndGrowablesCaptureCamera"
	camera.fov = 45.0
	camera.set_cull_mask_value(GRASS_INTERACTION_LAYER, false)
	_gym.add_child(camera)
	var focus := fungus.global_position + Vector3(0.0, 0.38, 0.25)
	camera.global_position = focus + Vector3(3.1, 2.35, 3.5)
	camera.look_at(focus)
	camera.make_current()
	var suffix := "response-on" if _response_enabled else "response-off"
	var path := _output_dir.path_join("fungus-step-small-foliage-%s.png" % suffix)
	if not await _save_view(path):
		camera.queue_free()
		return false
	if is_instance_valid(original_camera):
		original_camera.make_current()
	camera.queue_free()
	var metadata := FileAccess.open(_output_dir.path_join("fungus-step-small-foliage-%s.txt" % suffix), FileAccess.WRITE)
	if metadata != null:
		metadata.store_line("mode=" + suffix)
		metadata.store_line("input=" + ("landscape-touch" if _touch_input else "desktop"))
		metadata.store_line("godot=" + str(Engine.get_version_info().get("string", "unknown")))
		metadata.store_line("platform=" + OS.get_name())
		metadata.store_line("rendering_method=" + str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "unknown")))
		metadata.store_line("adapter_name=" + RenderingServer.get_video_adapter_name())
		metadata.store_line("viewport=%s" % str(root.size))
		metadata.store_line("fungus=%s" % str(fungus.global_position))
		metadata.close()
	return true


func _setup_decorative_controls() -> bool:
	var moss_rock := _field.get_node_or_null("CreekBankMat") as Node3D
	var stone := _field.get_node_or_null("MossStoneCollision/OliveCushionStone") as Node3D
	var pebble_scene := load(PEBBLE_SCENE_PATH) as PackedScene
	if not _check(moss_rock != null and stone != null and pebble_scene != null,
			"The raised meadow should load its moss-covered rock and a decorative pebble control."):
		return false
	_pebble_control = pebble_scene.instantiate() as Node3D
	if not _check(_pebble_control != null, "The decorative pebble control should instantiate as a 3D scene."):
		return false
	_pebble_control.name = "DecorativePebbleRegressionControl"
	_pebble_control.position = Vector3(-2.2, 0.657, 0.6)
	_pebble_control.scale = Vector3.ONE * 0.25
	_field.add_child(_pebble_control)
	await process_frame
	await process_frame
	var registered_before: int = int(_plant_response.call("get_registered_plant_count"))
	if not _remember_decorative_visuals("painted pebble", _pebble_control) \
			or not _remember_decorative_visuals("Olive Cushion stone", stone) \
			or not _remember_decorative_visuals("Creek Bank moss cover", moss_rock):
		return false
	if not _check(int(_plant_response.call("get_registered_plant_count")) == registered_before,
			"Adding decorative pebbles should not auto-register them as responsive plants."):
		return false
	if not _check_non_foliage_rejected("painted pebble", _pebble_control) \
			or not _check_non_foliage_rejected("Olive Cushion stone", stone) \
			or not _check_non_foliage_rejected("Creek Bank moss cover", moss_rock):
		return false
	return true


func _check_non_foliage_rejected(label: String, root_node: Node3D) -> bool:
	var meshes := _mesh_instances_under(root_node)
	var registered_before: int = int(_plant_response.call("get_registered_plant_count"))
	var standing_height := _runner.config.capsule_height * _runner.global_basis.y.length()
	var accepted: bool = bool(_plant_response.call("register_plant", root_node, meshes, standing_height - 0.001))
	if not _check(not accepted and int(_plant_response.call("get_registered_plant_count")) == registered_before,
			"The shared manager should reject the %s without an opted-in foliage shader." % label):
		return false
	for mesh in meshes:
		if not _check(_instance_bend_is_zero(mesh),
				"The %s should keep a zero plant-bend parameter after rejected registration." % label):
			return false
	return true


func _remember_decorative_visuals(label: String, root_node: Node3D) -> bool:
	var meshes := _mesh_instances_under(root_node)
	if not _check(not meshes.is_empty(), "%s should expose its authored meshes for the structural check." % label):
		return false
	var mesh_states: Array[Dictionary] = []
	for mesh in meshes:
		var materials: Array[Material] = []
		var surface_count := mesh.mesh.get_surface_count() if mesh.mesh != null else 0
		for surface in surface_count:
			var material := mesh.get_active_material(surface)
			materials.append(material)
			if material is ShaderMaterial and material.shader != null \
					and str(material.shader.resource_path) == FOLIAGE_SHADER:
				return _check(false, "%s should not use the small-growable foliage shader." % label)
		var bend: Variant = mesh.get_instance_shader_parameter("creek_contact_bend")
		if bend != null and not (bend is Vector3 and (bend as Vector3).is_zero_approx()):
			return _check(false, "%s should not have a plant bend before the player reaches the meadow." % label)
		mesh_states.append({"mesh": mesh, "transform": mesh.transform, "materials": materials})
	_decorative_visual_snapshots.append({
		"label": label,
		"root": root_node,
		"transform": root_node.transform,
		"meshes": mesh_states,
	})
	return true


func _check_decorative_controls_unchanged(context: String) -> bool:
	for snapshot in _decorative_visual_snapshots:
		var label: String = str(snapshot.get("label", "decorative control"))
		var root_node := snapshot.get("root") as Node3D
		if not _check(is_instance_valid(root_node)
				and root_node.transform.is_equal_approx(snapshot.get("transform", Transform3D.IDENTITY)),
				"%s transform should stay unchanged during the %s." % [label, context]):
			return false
		for mesh_state in snapshot.get("meshes", []):
			var mesh := mesh_state.get("mesh") as MeshInstance3D
			if not _check(is_instance_valid(mesh)
					and mesh.transform.is_equal_approx(mesh_state.get("transform", Transform3D.IDENTITY)),
					"%s mesh geometry should keep its transform during the %s." % [label, context]):
				return false
			var materials: Array = mesh_state.get("materials", [])
			for surface in materials.size():
				if not _check(mesh.mesh != null and surface < mesh.mesh.get_surface_count()
						and mesh.get_active_material(surface) == materials[surface],
						"%s materials should remain the same during the %s." % [label, context]):
					return false
			var bend: Variant = mesh.get_instance_shader_parameter("creek_contact_bend")
			if not _check(bend == null or (bend is Vector3 and (bend as Vector3).is_zero_approx()),
					"%s should not receive small-growable deformation during the %s." % [label, context]):
				return false
	return true


func _instance_bend_is_zero(mesh: MeshInstance3D) -> bool:
	var bend: Variant = mesh.get_instance_shader_parameter("creek_contact_bend")
	return bend == null or (bend is Vector3 and (bend as Vector3).is_zero_approx())


func _mesh_instances_under(root_node: Node) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	if root_node is MeshInstance3D:
		meshes.append(root_node)
	for descendant in root_node.find_children("*", "MeshInstance3D", true, false):
		var mesh := descendant as MeshInstance3D
		if mesh != null:
			meshes.append(mesh)
	return meshes


func _find_method_node(root_node: Node, method_name: String) -> Node:
	if root_node.has_method(method_name):
		return root_node
	for child in root_node.get_children():
		var found := _find_method_node(child, method_name)
		if found != null:
			return found
	return null


func _move_to(destination: Vector3, sprint: bool, max_ticks: int) -> bool:
	var best_distance := INF
	var stalled := 0
	for _tick in range(max_ticks):
		var delta := Vector2(destination.x - _runner.global_position.x, destination.z - _runner.global_position.z)
		if delta.length() < 0.32:
			_set_move(Vector2.ZERO)
			_set_sprint(false)
			return true
		if delta.length() < best_distance - 0.025:
			best_distance = delta.length()
			stalled = 0
		else:
			stalled += 1
		var forward := _runner.camera_ctrl.get_forward_xz().normalized()
		var right := _runner.camera_ctrl.get_right_xz().normalized()
		var desired := delta.normalized()
		var right_2d := Vector2(right.x, right.z)
		var forward_2d := Vector2(forward.x, forward.z)
		var local_move := Vector2(desired.dot(right_2d), -desired.dot(forward_2d))
		if local_move.length_squared() > 1.0:
			local_move = local_move.normalized()
		_set_move(local_move)
		_set_sprint(sprint)
		await physics_frame
		if stalled > 210:
			_set_move(Vector2.ZERO)
			_set_sprint(false)
			return false
	_set_move(Vector2.ZERO)
	_set_sprint(false)
	return false


func _set_move(move: Vector2) -> void:
	if _touch_input:
		_runner.chibi_input.set_touch_move(move)
		return
	if move != Vector2.ZERO:
		var deadzone := InputMap.action_get_deadzone(&"move_right")
		move = move.normalized() * lerpf(deadzone, 1.0, move.length())
	var strengths := [-move.x, move.x, -move.y, move.y]
	for index in DESKTOP_ACTIONS.size():
		var action := DESKTOP_ACTIONS[index]
		var strength: float = strengths[index]
		if strength > 0.0:
			Input.action_press(action, strength)
		else:
			Input.action_release(action)


func _set_sprint(pressed: bool) -> void:
	if pressed:
		Input.action_press(&"sprint")
	else:
		Input.action_release(&"sprint")


func _set_jump(pressed: bool) -> void:
	if _runner == null:
		return
	if _touch_input:
		_runner.chibi_input.set_touch_jump(pressed)
	elif pressed:
		Input.action_press(&"jump")
	else:
		Input.action_release(&"jump")


func _jump_and_land(expected_surface_y: float) -> bool:
	var airborne := false
	var grounded_ticks := 0
	_set_move(Vector2.ZERO)
	_set_jump(true)
	await physics_frame
	_set_jump(false)
	for _frame in range(180):
		await physics_frame
		airborne = airborne or not _runner.is_on_floor()
		if airborne and _runner.is_on_floor():
			grounded_ticks += 1
		else:
			grounded_ticks = 0
		if grounded_ticks >= 18:
			break
	if not _check(airborne and grounded_ticks >= 18
			and absf(_runner.global_position.y - expected_surface_y) < 0.20,
			"Chibi should jump and land stably on the raised grass surface."):
		return false
	print("JUMP_LAND position=", _runner.global_position, " grounded_ticks=", grounded_ticks)
	return true


func _check_stable_contact(expected_y: float, tolerance: float, label: String) -> bool:
	var first_y := _runner.global_position.y
	var last_y := first_y
	var grounded_ticks := 0
	for _frame in range(24):
		await physics_frame
		last_y = _runner.global_position.y
		if _runner.is_on_floor():
			grounded_ticks += 1
	if not _check(grounded_ticks >= 20 and absf(last_y - expected_y) <= tolerance
			and absf(last_y - first_y) < 0.08,
			"Chibi should keep stable floor contact on %s (y %.3f, expected %.3f; grounded %d/24)." % [label, last_y, expected_y, grounded_ticks]):
		return false
	print("CONTACT ", label, " position=", _runner.global_position, " grounded_ticks=", grounded_ticks)
	return true


func _wait_for_interaction_state(expected_active: bool) -> bool:
	var should_be_active := expected_active and _response_enabled and DisplayServer.get_name() != "headless"
	var reached := false
	for _frame in range(90):
		await process_frame
		var active := bool(_grass_system.call("is_interactive"))
		if active == should_be_active:
			reached = true
			break
	if not _check(reached, "SimpleGrass interaction state should become %s as Chibi moves relative to the patch." % ("active" if should_be_active else "idle")):
		return false
	return await _check_grass_response_state(expected_active)


func _check_grass_response_state(expected_active: bool) -> bool:
	var active := bool(_grass_system.call("is_interactive"))
	if not _check(active == (expected_active and _response_enabled and DisplayServer.get_name() != "headless"),
			"The SimpleGrass pass should match response mode and whether rendering is available."):
		return false
	if DisplayServer.get_name() == "headless":
		return true
	if _response_enabled and expected_active:
		if not is_instance_valid(_proxy):
			_proxy = _runner.get_node_or_null("GrassInteractionProxy") as MeshInstance3D
		var camera := _runner.camera_ctrl.active_camera
		if not _check(is_instance_valid(_proxy) and _proxy.visible and _proxy.is_visible_in_tree()
				and _proxy.get_layer_mask_value(GRASS_INTERACTION_LAYER)
				and camera != null and not camera.get_cull_mask_value(GRASS_INTERACTION_LAYER)
				and _field.get_node("GrassInteraction").is_processing(),
				"Nearby rendering should activate the hidden layer-17 proxy and grass pass while keeping the proxy out of the player camera."):
			return false
	elif not _check(not active and (not is_instance_valid(_proxy) or not _proxy.visible),
			"The response-off or far-away state should not render the interaction proxy."):
		return false
	return true


func _check_ray_hits(relative_path: String, target: Vector3, expected_surface_y: float, label: String) -> bool:
	var from := Vector3(target.x, expected_surface_y + 2.0, target.z)
	var to := Vector3(target.x, expected_surface_y - 1.0, target.z)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [_runner.get_rid()]
	var result := _gym.get_world_3d().direct_space_state.intersect_ray(query)
	var expected := _field.get_node_or_null(relative_path)
	if not _check(not result.is_empty() and expected != null
			and _is_same_or_ancestor(expected, result.collider as Node)
			and absf((result.position as Vector3).y - expected_surface_y) < 0.14,
			"A downward physics ray should hit %s at its authored %s height." % [label, str(expected_surface_y)]):
		return false
	return true


func _check_ray_between_hits_body(from: Vector3, to: Vector3, expected_body: StaticBody3D, label: String) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [_runner.get_rid()]
	var result := _gym.get_world_3d().direct_space_state.intersect_ray(query)
	return _check(not result.is_empty() and (result.collider == expected_body
			or _is_same_or_ancestor(expected_body, result.collider as Node)),
		"A horizontal mid-height physics ray should hit the complete %s collider." % label)


func _is_same_or_ancestor(expected_descendant: Node, candidate_ancestor: Node) -> bool:
	if not is_instance_valid(expected_descendant) or not is_instance_valid(candidate_ancestor):
		return false
	var current: Node = expected_descendant
	while current != null:
		if current == candidate_ancestor:
			return true
		current = current.get_parent()
	return false


func _global_collision_aabb(shape_node: CollisionShape3D) -> AABB:
	var debug_mesh := shape_node.shape.get_debug_mesh()
	if debug_mesh == null:
		return AABB()
	var local_bounds := debug_mesh.get_aabb()
	var minimum := Vector3(INF, INF, INF)
	var maximum := Vector3(-INF, -INF, -INF)
	for x in [local_bounds.position.x, local_bounds.end.x]:
		for y in [local_bounds.position.y, local_bounds.end.y]:
			for z in [local_bounds.position.z, local_bounds.end.z]:
				var point := shape_node.global_transform * Vector3(x, y, z)
				minimum = minimum.min(point)
				maximum = maximum.max(point)
	return AABB(minimum, maximum - minimum)


func _capture_fixed_views(look_at: Vector3) -> bool:
	var suffix := "response-on" if _response_enabled else "response-off"
	var original_camera := _runner.camera_ctrl.active_camera
	var camera := Camera3D.new()
	camera.name = "RooftopMeadowCaptureCamera"
	camera.fov = 49.0
	camera.set_cull_mask_value(GRASS_INTERACTION_LAYER, false)
	_gym.add_child(camera)
	var overview_target := _field.global_position + Vector3(0.0, 0.8, 0.0)
	camera.global_position = _field.global_position + Vector3(13.0, 10.5, 11.5)
	camera.look_at(overview_target)
	camera.make_current()
	if not await _save_view(_output_dir.path_join("meadow-overview-%s.png" % suffix)):
		camera.queue_free()
		return false
	camera.global_position = look_at + Vector3(3.0, 2.15, 3.6)
	camera.look_at(look_at + Vector3(0.0, 0.55, 0.0))
	if not await _save_view(_output_dir.path_join("meadow-bend-%s.png" % suffix)):
		camera.queue_free()
		return false
	if is_instance_valid(original_camera):
		original_camera.make_current()
	camera.queue_free()
	var metadata := FileAccess.open(_output_dir.path_join("meadow-%s.txt" % suffix), FileAccess.WRITE)
	if metadata != null:
		metadata.store_line("mode=" + suffix)
		metadata.store_line("input=" + ("landscape-touch" if _touch_input else "desktop"))
		metadata.store_line("godot=" + str(Engine.get_version_info().get("string", "unknown")))
		metadata.store_line("platform=" + OS.get_name())
		metadata.store_line("rendering_method=" + str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "unknown")))
		metadata.store_line("adapter_name=" + RenderingServer.get_video_adapter_name())
		metadata.store_line("adapter_api=" + RenderingServer.get_video_adapter_api_version())
		metadata.store_line("viewport=%s" % str(root.size))
		metadata.store_line("runner=%s" % str(_runner.global_position))
		metadata.store_line("field=%s" % str(_field.global_position))
		metadata.close()
	return true


func _save_view(path: String) -> bool:
	for _frame in range(8):
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var error := image.save_png(path)
	if error != OK:
		_fail("Could not save meadow capture: " + path)
		return false
	print("CAPTURE ", path)
	return true


func _print_renderer_info() -> void:
	print("RENDERER godot=", Engine.get_version_info().get("string", "unknown"),
		" platform=", OS.get_name(), " method=", ProjectSettings.get_setting("rendering/renderer/rendering_method", "unknown"),
		" adapter=", RenderingServer.get_video_adapter_name(),
		" adapter_api=", RenderingServer.get_video_adapter_api_version())


func _print_run_summary() -> void:
	print("ROOFTOP MEADOW PASS mode=", "response-on" if _response_enabled else "response-off",
		" input=", "landscape-touch" if _touch_input else "desktop",
		" platform=", OS.get_name(), " viewport=", root.size)


func _wait_for_scene(path: String, max_frames: int) -> bool:
	for _frame in range(max_frames):
		if current_scene != null and current_scene.scene_file_path == path:
			return true
		await process_frame
	return false


func _wait_until(predicate: Callable, max_frames: int) -> bool:
	for _frame in range(max_frames):
		if predicate.call():
			return true
		await process_frame
	return predicate.call()


func _click(position: Vector2, touch_input: bool) -> void:
	if touch_input:
		for pressed in [true, false]:
			var finger := InputEventScreenTouch.new()
			finger.index = 1
			finger.position = position
			finger.pressed = pressed
			root.push_input(finger, true)
	else:
		for pressed in [true, false]:
			var mouse := InputEventMouseButton.new()
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
			mouse.position = position
			mouse.global_position = position
			mouse.pressed = pressed
			root.push_input(mouse, true)
	await process_frame


func _center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)


func _argument_value(arguments: PackedStringArray, prefix: String) -> String:
	for argument in arguments:
		if argument.begins_with(prefix):
			return argument.trim_prefix(prefix)
	return ""


func _action(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	root.push_input(event)


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	_fail(message)
	return false


func _fail(message: String) -> void:
	printerr("FAIL: ", message)
	quit(1)
