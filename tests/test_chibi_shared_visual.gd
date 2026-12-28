extends "res://tests/sandboxed_test.gd"
## Check the shared visual in its real consumers without starting a story save.

const VISUAL := preload("res://features/character/chibi_visual.tscn")
const ROOFTOP := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const RIDE := preload("res://features/act_opening/ride.gd")
const ROUTE := preload("res://levels/act_i/ride_route.gd")
const LUNCH := preload("res://features/act_opening/lunch.gd")
const JOURNAL := preload("res://ui/menu/journal/journal_scarf_preview.gd")
const AVATAR := preload("res://features/network/session_lan/lan_avatar.gd")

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

	func _init() -> void:
		add_child(runner)
		add_child(stage)
		add_child(sequence_camera)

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


func _run() -> void:
	var gym := ROOFTOP.instantiate()
	root.add_child(gym)
	await physics_frame
	var actor := gym.get_node_or_null("Player/Chibi")
	var player_model := _model(actor)
	_check_model(player_model, "Rooftop player")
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
	ride.advance(1.7)
	_check(_shape_weight(ride_model, "Blink") > 0.95, "Ride blink follows the film clock")
	ride.advance(13.3)
	_check(_shape_weight(ride_model, "Blink") < 0.05, "Ride blink releases")
	_check_undressed(ride_model, "Ride during gesture")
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
	avatar.set_profile({"name": "River", "appearance": {"base": "chibi",
		"styles": {"hair": "jade"}, "colors": {"hair": "#33809b"}}})
	var styled_hair := false
	for part: MeshInstance3D in avatar._model.find_children("*", "MeshInstance3D", true, false):
		if part.get_meta("wardrobe_slot", "") == "hair" and part.get_meta("wardrobe_style", "") == "jade":
			styled_hair = styled_hair or part.is_visible_in_tree()
	_check(styled_hair, "Custom LAN hair remains visible")
	avatar.set_profile({})
	remote_model = _model(avatar._model)
	_check(_shape_weight(remote_model, "BlinkL") >= 0.0, "Returning to default restores the visible LAN face")
	avatar.queue_free()
	for _i in 3:
		await process_frame
	print("CHIBI_SHARED_VISUAL ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
