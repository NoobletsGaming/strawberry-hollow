extends "res://tests/sandboxed_test.gd"
## Check the shared visual in its real consumers without starting a story save.

const VISUAL := preload("res://features/character/chibi_visual.tscn")
const ROOFTOP := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const RIDE := preload("res://features/act_opening/ride.gd")
const RIDE_FIT := preload("res://features/act_opening/ride_chibi_fit.gd")
const ROUTE := preload("res://levels/act_i/ride_route.gd")
const LUNCH := preload("res://features/act_opening/lunch.gd")
const HOME := preload("res://features/act_opening/home_discovery.gd")
const JOURNAL := preload("res://ui/menu/journal/journal_scarf_preview.gd")
const AVATAR := preload("res://features/network/session_lan/lan_avatar.gd")
const ACTOR := preload("res://features/character/chibi.tscn")
const IDENTITY := preload("res://features/adventure_identity/adventure_identity.gd")
const MUM_MODEL := "res://assets/characters/family/Mum.glb"
const DAD_MODEL := "res://assets/characters/family/Dad.glb"

var failures := 0


## Only the stage and camera used by the lunch performance are needed here.
class StageFixture extends Node3D:
	var mother := Node3D.new()
	var father := Node3D.new()
	var door_hinge := Node3D.new()

	func _init() -> void:
		add_child(mother)
		add_child(father)
		add_child(door_hinge)

	func close_door(_amount: float) -> void:
		pass


class OpeningFixture extends Node3D:
	var runner := Node3D.new()
	var stage := StageFixture.new()
	var sequence_camera := Camera3D.new()
	var gameplay_camera := Camera3D.new()

	func _init() -> void:
		add_child(runner)
		add_child(stage)
		add_child(sequence_camera)
		add_child(gameplay_camera)

	func player_position() -> Vector3:
		return runner.position

	func _disable_runner() -> void:
		runner.hide()


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", detail)


func _model(parent: Node) -> Node3D:
	if parent == null:
		return null
	if parent.scene_file_path == VISUAL.resource_path:
		return parent as Node3D
	for child in parent.get_children():
		var found := _model(child)
		if found != null:
			return found
	return null


func _check_retired_assets() -> void:
	# These are strings so the test cannot introduce dependencies on retired assets.
	var retired := {
		"res://assets/characters/chibi_runner.glb": "uid://q2oqrdsblhp5",
		"res://assets/characters/wardrobe/chibi.glb": "uid://b6bxyuihrvg3c",
		"res://assets/hollow/wardrobe/portrait_rig.glb": "uid://bsxrgurvhs1dr",
		"res://assets/characters/wardrobe/jade.glb": "uid://gudpo7atlnca",
		"res://assets/characters/wardrobe/shaun.glb": "uid://c307bnfxmcv8a",
	}
	for path: String in retired:
		_check(not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".import"),
			"Retired asset and import sidecar are absent: " + path)
		var uid: String = retired[path]
		var id := ResourceUID.text_to_id(uid)
		if ResourceUID.has_id(id):
			var resolved := ResourceUID.get_id_path(id)
			_check(not (FileAccess.file_exists(resolved) and ResourceLoader.exists(uid)),
				"Retired UID does not resolve to a live resource: " + uid)


func _check_saved_profiles() -> void:
	var settings := root.get_node("GameSettings")
	var previous_path: String = settings.settings_path_override
	var path := "user://one-chibi-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var identity_path := path + "-identity"
	settings.settings_path_override = path
	var scope := SaveScope.new(identity_path)
	var identity := IDENTITY.new()
	scope.register(identity._participant)
	var draft := {"name": "River", "base": "jade",
		"styles": {"face": "shaun", "hair": "chibi", "scarf": "hidden"},
		"colors": {"hair": "#33809b", "skin": "#c28e73"}}
	var saved: Dictionary = settings.save_custom_chibi(draft, true)
	var id := str(saved.get("id", ""))
	_check(not id.is_empty() and identity.select_character(id), "Save a mixed legacy profile and its adventure")
	var chibi_id: String = identity.chibi_id()
	var home_id: String = identity.home_adventure_id()
	for stock: String in ["jade", "shaun"]:
		_check(settings.select_chibi(stock) and identity.select_character(stock), "Select legacy " + stock)
		var legacy_actor := ACTOR.instantiate() as Node3D
		root.add_child(legacy_actor)
		_check_model(_model(legacy_actor), "Legacy " + stock + " actor")
		legacy_actor.queue_free()
	# Reload the settings and identity from their saved files as on a restart.
	_check(settings.select_chibi(id), "Select the mixed profile again")
	settings.settings_path_override = path + "-empty"
	settings.settings_path_override = path
	scope.close()
	identity.free()
	scope = SaveScope.new(identity_path)
	identity = IDENTITY.new()
	scope.register(identity._participant)
	var reloaded: Dictionary = settings.get_custom_chibi(id)
	_check(reloaded == saved and settings.get_selected_chibi() == id, "Mixed profile survives reload")
	_check(identity.select_character(id) and identity.chibi_id() == chibi_id
		and identity.home_adventure_id() == home_id, "Mixed profile keeps its adventure after reload")
	var mixed_actor := ACTOR.instantiate() as Node3D
	root.add_child(mixed_actor)
	var mixed_model := _model(mixed_actor)
	_check_model(mixed_model, "Mixed profile actor")
	var presenter := mixed_actor.get_node_or_null("AnimationPresenter")
	var gear: ChibiDiveGear = presenter.get("dive_gear") as ChibiDiveGear if presenter != null else null
	_check(gear != null, "Mixed profile has functional dive gear")
	if gear != null and mixed_model != null:
		var band := mixed_model.find_child("Soft lilac goggle band", true, false) as MeshInstance3D
		gear.advance(1.0, "PoolSwim", 1.0)
		_check(gear.progress > 0.99 and gear.mouthpiece_weight > 0.99 and band != null and not band.visible,
			"Swimming deploys the snorkel and hides the dry band")
		gear.advance(1.0, "Locomotion", 0.0)
		_check(gear.progress < 0.01 and band != null and band.visible,
			"Leaving water restores the equipped Chibi")
	mixed_actor.queue_free()
	var avatar := AVATAR.new()
	root.add_child(avatar)
	var colors: Dictionary = reloaded.get("colors", {})
	var wire_colors := {}
	for channel: String in colors:
		wire_colors[channel] = "#" + (colors[channel] as Color).to_html(true)
	var appearance := {"base": reloaded.get("base"), "styles": reloaded.get("styles"), "colors": wire_colors}
	var lan := root.get_node("ColonyLan")
	var profile: Dictionary = lan._sanitize_profile({"name": reloaded.get("name"),
		"appearance": {"base": reloaded.get("base"), "styles": reloaded.get("styles"), "colors": colors}})
	_check(profile.get("appearance") == appearance, "LAN validation retains saved colors and styles")
	_check(avatar.configure(43, profile), "Configure mixed LAN profile")
	avatar.apply_pose(Transform3D.IDENTITY)
	_check_model(_model(avatar._model), "Mixed LAN profile")
	_check(avatar.map_marker_profile() == {"display_name": "River", "appearance": appearance},
		"LAN retains the saved name and appearance metadata")
	avatar.queue_free()
	scope.close()
	identity.free()
	settings.settings_path_override = previous_path


func _check_model(model: Node3D, label: String, display := false) -> void:
	if model == null:
		_check(false, label + " uses the shared visual")
		return
	_check(model.scene_file_path == VISUAL.resource_path, label + " uses the shared visual")
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty():
		_check(false, label + " has a skeleton")
		return
	var rig := rigs[0] as Skeleton3D
	var previous := rig.find_bone("ahoge_driver")
	_check(previous >= 0, label + " has a tuft driver")
	for i in range(1, 8):
		var bone := rig.find_bone("ahoge_0" + str(i))
		_check(bone >= 0 and rig.get_bone_parent(bone) == previous, label + " tuft joint " + str(i))
		previous = bone
	var visible_skin := false
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.skin != null and part.is_visible_in_tree() and part.layers != 0:
			visible_skin = true
	_check(visible_skin, label + " has visible skinned geometry")
	if display:
		_check(model.find_children("*", "CharacterBody3D", true, false).is_empty()
			and model.find_children("*", "AnimationTree", true, false).is_empty(),
			label + " does not add a gameplay controller")


func _shape_weight(model: Node, shape: String) -> float:
	if model == null:
		return -1.0
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or not part.is_visible_in_tree() or part.layers == 0:
			continue
		for i in part.mesh.get_blend_shape_count():
			if str(part.mesh.get_blend_shape_name(i)) == shape:
				return part.get_blend_shape_value(i)
	return -1.0


func _wardrobe_kind(label: String) -> String:
	var name_lower := label.to_lower()
	# The similarly named ribbing belongs to the shirt and cuffs.
	if "ribbing" in name_lower:
		return ""
	if "scarf" in name_lower:
		return "scarf"
	if "goggle" in name_lower or "eyewear" in name_lower:
		return "goggles"
	if ("sneaker" in name_lower or "everyday soles" in name_lower
			or "everyday laces" in name_lower or "crossed lace" in name_lower):
		return "trainers"
	return ""


func _check_undressed(model: Node3D, label: String) -> void:
	if model == null:
		return
	var counts := {"scarf": 0, "goggles": 0, "trainers": 0, "stripes": 0}
	var trims := 0
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if "ribbing and goggle frame" in str(part.name).to_lower():
			trims += 1
			_check(part.is_visible_in_tree() and part.layers != 0, label + " keeps " + str(part.name))
		var kind := _wardrobe_kind(str(part.name))
		if kind.is_empty():
			continue
		counts[kind] += 1
		if "lavender stripes" in str(part.name).to_lower():
			counts.stripes += 1
		_check(not part.is_visible_in_tree() or part.layers == 0, label + " hides " + str(part.name))
	for kind: String in counts:
		_check(counts[kind] >= (2 if kind == "stripes" else 1), label + " includes " + kind)
	_check(trims >= 2, label + " includes shirt and cuff trims")


func _rig(model: Node3D) -> Skeleton3D:
	if model == null:
		return null
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	return rigs[0] as Skeleton3D if not rigs.is_empty() else null


func _rest_span(model: Node3D) -> float:
	var rig := _rig(model)
	if rig == null:
		return -1.0
	var head := rig.find_bone("head")
	var foot := rig.find_bone("foot_l")
	if head < 0 or foot < 0:
		return -1.0
	return rig.to_global(rig.get_bone_global_rest(head).origin).distance_to(
		rig.to_global(rig.get_bone_global_rest(foot).origin))


func _bone_point(rig: Skeleton3D, bone: String) -> Vector3:
	var index := rig.find_bone(bone)
	if index < 0:
		_check(false, "Missing bone " + bone)
		return Vector3.INF
	return rig.to_global(rig.get_bone_global_pose(index).origin)


## Follow the top of the authored hair bounds with its nearest pose joint.
## This is a conservative clearance proxy for the skinned hair and tuft.
func _hair_top(model: Node3D, rig: Skeleton3D, frame: Node3D, mesh_name: String, bones: Array) -> float:
	var mesh := model.find_child(mesh_name, true, false) as MeshInstance3D
	if mesh == null:
		_check(false, "Missing hair mesh " + mesh_name)
		return INF
	var mesh_to_rig := rig.global_transform.affine_inverse() * mesh.global_transform
	var bounds: AABB = mesh_to_rig * mesh.get_aabb()
	var top := Vector3(bounds.get_center().x, bounds.end.y, bounds.get_center().z)
	var nearest := -1
	var distance := INF
	for bone: String in bones:
		var index := rig.find_bone(bone)
		if index < 0:
			continue
		var d := rig.get_bone_global_rest(index).origin.distance_squared_to(top)
		if d < distance:
			nearest = index
			distance = d
	if nearest < 0:
		_check(false, "Missing hair joint for " + mesh_name)
		return INF
	var posed_top := rig.get_bone_global_pose(nearest) * rig.get_bone_global_rest(nearest).affine_inverse() * top
	return frame.to_local(rig.to_global(posed_top)).y


func _check_seated(model: Node3D, reference_span: float, frame: Node3D, seat_top: float,
		reaching_hand: String, label: String, roof_bottom := INF, visual_scale := 1.0,
		tucked_feet := false) -> void:
	var rig := _rig(model)
	if rig == null:
		_check(false, label + " has a seated rig")
		return
	var span := _rest_span(model)
	_check(reference_span > 0.0 and absf(span - reference_span * visual_scale) < 0.025,
		label + " keeps the expected Chibi body proportions and size")
	var pelvis := _bone_point(rig, "pelvis")
	var head := _bone_point(rig, "head")
	var foot := _bone_point(rig, "foot_l")
	var chest := _bone_point(rig, "spine_02")
	var forward := rig.global_basis.orthonormalized().z
	var pelvis_height := frame.to_local(pelvis).y
	_check(pelvis_height >= seat_top - 0.06 and pelvis_height <= seat_top + 0.15,
		label + " sits at the seat height")
	if tucked_feet:
		# In the car both socks rest on the cushion, near hip height. The
		# dining pose below has the feet hanging down from the chair.
		var feet_on_cushion := true
		for side: String in ["foot_l", "foot_r"]:
			var ankle := _bone_point(rig, side)
			var local_ankle := frame.to_local(ankle)
			var local_hip := frame.to_local(pelvis)
			feet_on_cushion = feet_on_cushion and \
				absf(local_ankle.y - 0.057 * visual_scale - seat_top) < 0.045 * visual_scale \
				and local_ankle.z >= 0.86 and local_ankle.z < local_hip.z \
				and (ankle - pelvis).dot(forward) > 0.06 * visual_scale
		_check(head.y > pelvis.y + 0.25 * visual_scale and feet_on_cushion,
			label + " stays upright with both socks tucked onto the cushion")
	else:
		_check(head.y > pelvis.y + 0.25 * visual_scale and foot.y < pelvis.y - 0.07 * visual_scale
			and (foot - pelvis).dot(forward) > 0.06 * visual_scale, label + " has an upright seated pose")
	for hand: String in ["hand_l", "hand_r"]:
		var wrist := _bone_point(rig, hand)
		_check((wrist - chest).dot(forward) > 0.05, label + " keeps " + hand + " in front of the torso")
		if hand == reaching_hand:
			_check(wrist.y > chest.y, label + " lifts the reaching hand off her lap")
	if is_finite(roof_bottom):
		var crown := _hair_top(model, rig, frame, "Group Hero Chestnut", ["head"])
		var tuft_bones := ["ahoge_01", "ahoge_02", "ahoge_03", "ahoge_04", "ahoge_05", "ahoge_06", "ahoge_07"]
		var tuft := _hair_top(model, rig, frame, "Sprout", tuft_bones)
		_check(maxf(crown, tuft) < roof_bottom - 0.06, label + " clears the roof with hair and tuft")


func _key(name: String) -> String:
	return name.to_lower().replace(".", "").replace("_", "").replace(" ", "")


func _parent_point(rig: Skeleton3D, name: String) -> Vector3:
	for i in rig.get_bone_count():
		if _key(str(rig.get_bone_name(i))) == name:
			return rig.to_global(rig.get_bone_global_pose(i).origin)
	_check(false, "Missing parent bone " + name)
	return Vector3.INF


func _check_parent(actor: Node3D, path: String, bones: int, frame: Node3D,
		seat: Vector3, label: String, fitted_size := 1.0) -> Skeleton3D:
	if actor == null:
		_check(false, label + " is present")
		return null
	_check(actor.scene_file_path == path, label + " uses the studio model")
	_check(actor.global_basis.get_scale().is_equal_approx(Vector3.ONE * fitted_size),
		label + " keeps the intended uniform proportions")
	var rigs := actor.find_children("*", "Skeleton3D", true, false)
	if rigs.size() != 1:
		_check(false, label + " has one rig")
		return null
	var rig := rigs[0] as Skeleton3D
	_check(rig.get_bone_count() == bones, label + " has the studio bones")
	var hip := _parent_point(rig, "hips")
	var foot := _parent_point(rig, "footl")
	var head := _parent_point(rig, "head")
	var hip_in_frame := frame.to_local(hip)
	_check(Vector2(hip_in_frame.x - seat.x, hip_in_frame.z - seat.z).length() < 0.45
		and absf(hip_in_frame.y - seat.y) < 0.18, label + " sits over the seat")
	_check(head.y > hip.y + 0.35 and foot.y < hip.y - 0.14
		and (foot - hip).dot(actor.global_basis.orthonormalized().z) > 0.15,
		label + " has an upright seated pose")
	return rig


func _parent_blinks(actor: Node3D) -> Vector2:
	var result := Vector2(-1, -1)
	if actor == null:
		return result
	for part: MeshInstance3D in actor.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or not part.is_visible_in_tree():
			continue
		for i in part.mesh.get_blend_shape_count():
			var key := _key(str(part.mesh.get_blend_shape_name(i)))
			var weight := part.get_blend_shape_value(i)
			if key == "blink" or key == "blinkl":
				result.x = maxf(result.x, weight)
			if key == "blink" or key == "blinkr":
				result.y = maxf(result.y, weight)
	return result


## Sample longer than either blink cycle so the check tolerates timing changes.
func _check_parent_blinks(scene: Node, mum: Node3D, dad: Node3D, label: String) -> void:
	var low := [Vector2.ONE, Vector2.ONE]
	var high := [Vector2.ZERO, Vector2.ZERO]
	for _step in 72:
		scene.call("advance", 0.08)
		for i in 2:
			var blink := _parent_blinks(mum if i == 0 else dad)
			low[i] = (low[i] as Vector2).min(blink)
			high[i] = (high[i] as Vector2).max(blink)
	for i in 2:
		var least: Vector2 = low[i]
		var most: Vector2 = high[i]
		_check(least.x >= 0.0 and least.y >= 0.0 and least.x < 0.2 and least.y < 0.2
			and most.x > 0.65 and most.y > 0.65,
			label + (" Mum" if i == 0 else " Dad") + " blinks and opens both eyes")


func _check_home_parent(actor: Node3D, path: String, bones: int, floor_frame: Node3D, label: String) -> void:
	if actor == null:
		_check(false, label + " is present")
		return
	_check(actor.scene_file_path == path and actor.global_basis.get_scale().is_equal_approx(Vector3.ONE),
		label + " uses the studio model at its authored size")
	var rigs := actor.find_children("*", "Skeleton3D", true, false)
	if rigs.size() != 1:
		_check(false, label + " has one rig")
		return
	var rig := rigs[0] as Skeleton3D
	_check(rig.get_bone_count() == bones, label + " uses the studio rig")
	for side: String in ["footl", "footr"]:
		var height := floor_frame.to_local(_parent_point(rig, side)).y
		_check(height >= -0.07 and height <= 0.23, label + " keeps " + side + " near the floor")


func _check_home_parents() -> void:
	var opening := OpeningFixture.new()
	root.add_child(opening)
	var home := HOME.new()
	root.add_child(home)
	home.opening = opening
	home._build_shoes()
	home._build_parents()
	home.enter()
	home.advance(0.0, &"inside")
	var loose_angle: float = home.loose_shoe.rotation.y
	home.advance(1.7, &"inside")
	_check_home_parent(home.mum, MUM_MODEL, 43, home, "Home Mum")
	_check_home_parent(home.dad, DAD_MODEL, 40, home, "Home Dad")
	if home.mum != null:
		var shoe_point: Vector3 = home.loose_shoe.to_global(Vector3(0, 0.17, -0.03))
		var toward := (shoe_point - home.mum.global_position).slide(Vector3.UP).normalized()
		_check(home.mum.global_basis.orthonormalized().z.dot(toward) > 0.85,
			"Home Mum faces the shoe")
		_check(home.mother.hand("r").distance_to(shoe_point) < 0.02, "Home Mum reaches the loose shoe")
	home.advance(0.5, &"inside")
	_check(absf(home.loose_shoe.rotation.y) < absf(loose_angle) * 0.05, "Mum straightens the shoe")
	home.entry_time = 0.0
	var low := [Vector2.ONE, Vector2.ONE]
	var high := [Vector2.ZERO, Vector2.ZERO]
	for _step in 75:
		home.advance(0.08, &"inside")
		for i in 2:
			var blink := _parent_blinks(home.mum if i == 0 else home.dad)
			low[i] = (low[i] as Vector2).min(blink)
			high[i] = (high[i] as Vector2).max(blink)
	for i in 2:
		var least: Vector2 = low[i]
		var most: Vector2 = high[i]
		_check(least.x >= 0.0 and least.y >= 0.0 and least.x < 0.2 and least.y < 0.2
			and most.x > 0.65 and most.y > 0.65, "Home parent blinks and opens both eyes")
	home.leave_for_lunch()
	_check(not home.parents.visible, "Home parents leave before lunch")
	home.queue_free()
	opening.queue_free()


func _run() -> void:
	_check_retired_assets()
	_check_home_parents()
	var gym := ROOFTOP.instantiate()
	root.add_child(gym)
	await physics_frame
	var actor := gym.get_node_or_null("Player/Chibi")
	var player_model := _model(actor)
	_check_model(player_model, "Rooftop player")
	var reference_span := _rest_span(player_model)
	_check(reference_span > 0.0, "Measure the playable Chibi's body size")
	if actor != null and player_model != null:
		var face = actor.get_node_or_null("HeroFace")
		_check(face != null, "Rooftop has a face controller")
		if face != null:
			face.automatic_blink = false
			face.transition_seconds = 0.0
			face.set_expression("blink")
			face.advance_face(0.01)
			_check(_shape_weight(player_model, "Blink") > 0.95, "Rooftop blink deforms the visible face")
			face.set_expression("neutral")
			face.set_control("BlinkL", 1.0)
			face.advance_face(0.01)
			_check(_shape_weight(player_model, "BlinkL") > 0.95
				and _shape_weight(player_model, "BlinkR") >= 0.0
				and _shape_weight(player_model, "BlinkR") < 0.05, "Rooftop can wink independently")
	gym.queue_free()

	var ride := RIDE.new()
	ride.automatic = false
	ride.route_curve = ROUTE.make_curve()
	root.add_child(ride)
	var ride_model := _model(ride._chibi)
	_check_model(ride_model, "Ride", true)
	_check_undressed(ride_model, "Ride")
	ride.advance(3.22)
	_check(_shape_weight(ride_model, "BlinkL") > 0.95 and _shape_weight(ride_model, "BlinkR") > 0.95,
		"Ride closes both eyes on the authored blink")
	ride.advance(0.60)
	_check(_shape_weight(ride_model, "BlinkL") < 0.05 and _shape_weight(ride_model, "BlinkR") < 0.05,
		"Ride opens both eyes after the blink")
	_check_undressed(ride_model, "Ride during gesture")
	# Headless tests sample the same pose explicitly because the skeleton
	# modifier is evaluated by the renderer's animation pass.
	var ride_rig := _rig(ride_model)
	var fit := ride._chibi.get_node("PassengerFit") as Node3D
	_check(fit != null and fit.scale.is_equal_approx(Vector3.ONE * RIDE_FIT.SEATED_SCALE),
		"Ride uses the fitted visual scale")
	if ride_rig != null:
		ride_rig.reset_bone_poses()
		ride.apply_child_pose(ride_rig)
	# Cushion and roof dimensions are measured in the chassis frame.
	_check_seated(ride_model, reference_span, ride._cab, 0.86, "hand_r", "Ride reach", 1.76, RIDE_FIT.SEATED_SCALE, true)
	var ride_mum := _check_parent(ride._mum, MUM_MODEL, 43, ride._cab,
		Vector3(0.49, RIDE.CAR_SEAT_HIP, -1.05) + RIDE.CABIN_SHIFT, "Ride Mum")
	var ride_dad := _check_parent(ride._dad, DAD_MODEL, 40, ride._cab,
		Vector3(-0.49, RIDE.CAR_SEAT_HIP, -1.05) + RIDE.CABIN_SHIFT, "Ride Dad", RIDE.DRIVER_SEAT_SCALE)
	_check(ride_mum != null and ride_dad != null and ride_mum != ride_dad, "Ride parents have distinct rigs")
	_check_parent_blinks(ride, ride._mum, ride._dad, "Ride")
	ride.queue_free()

	var opening := OpeningFixture.new()
	root.add_child(opening)
	var lunch := LUNCH.new()
	root.add_child(lunch)
	lunch.start(opening)
	var lunch_model := _model(lunch._child)
	_check_model(lunch_model, "Lunch", true)
	_check_undressed(lunch_model, "Lunch")
	lunch.advance(1.0)
	_check_undressed(lunch_model, "Lunch during walk")
	lunch.advance(5.0)
	_check(_shape_weight(lunch_model, "Happy") > 0.5, "Chibi joins the family joke")
	lunch.advance(3.15)
	# The dining chair's seat is approximately 0.477 m above the floor.
	_check_seated(lunch_model, reference_span, lunch, 0.477, "hand_r", "Lunch reach")
	var lunch_mum := _check_parent(lunch._mum, MUM_MODEL, 43, lunch, Vector3(2.05, 0.477, -5.78), "Lunch Mum")
	var lunch_dad := _check_parent(lunch._dad, DAD_MODEL, 40, lunch, Vector3(3.05, 0.477, -5.78), "Lunch Dad")
	_check(lunch_mum != null and lunch_dad != null and lunch_mum != lunch_dad
		and lunch_mum != ride_mum and lunch_dad != ride_dad, "Lunch parents have independent rigs")
	_check_parent_blinks(lunch, lunch._mum, lunch._dad, "Lunch")
	lunch.queue_free()
	opening.queue_free()

	var journal := JOURNAL.new()
	root.add_child(journal)
	_check_model(_model(journal._chibi_model), "Journal gear preview", true)
	var band := journal._chibi_model.find_child("Soft lilac goggle band", true, false) as MeshInstance3D
	_check(band != null and band.visible, "The journal starts with the original goggle band")
	journal.set_selected_item(1)
	_check_model(_model(journal._chibi_model), "Journal swim preview", true)
	_check(band != null and not band.visible, "The swim strap replaces the dry band")
	journal.set_selected_item(0)
	_check(band != null and band.visible, "Leaving swim restores the original band")
	journal.queue_free()

	var avatar := AVATAR.new()
	root.add_child(avatar)
	_check(avatar.configure(42), "Configure default LAN avatar")
	avatar.apply_pose(Transform3D.IDENTITY)
	var remote_model := _model(avatar._model)
	_check_model(remote_model, "Default LAN avatar", true)
	_check(_shape_weight(remote_model, "BlinkL") >= 0.0, "Default LAN face remains visible")
	var original_model: Node3D = avatar._model
	avatar.set_profile({"name": "River", "appearance": {"base": "chibi",
		"styles": {"hair": "jade"}, "colors": {"hair": "#33809b"}}})
	_check(avatar._model == original_model, "Custom LAN profile keeps the shared visual")
	_check_model(_model(avatar._model), "Custom LAN avatar", true)
	avatar.set_profile({})
	remote_model = _model(avatar._model)
	_check(_shape_weight(remote_model, "BlinkL") >= 0.0, "Returning to default restores the visible LAN face")
	avatar.queue_free()
	_check_saved_profiles()
	for _i in 3:
		await process_frame
	print("CHIBI_SHARED_VISUAL ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
