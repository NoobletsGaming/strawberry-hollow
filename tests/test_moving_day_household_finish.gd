extends "res://tests/sandboxed_test.gd"
## The reading lamp, window light and repaired toy share the warm house finish.

const LAMP := preload("res://features/act_opening/domestic_lamp.gd")
const TOY := preload("res://features/act_opening/dormouse_toy.gd")
const QUIET := preload("res://features/act_opening/quiet_house.gd")
const LUNCH := preload("res://features/act_opening/lunch.gd")
const DAYLIGHT := preload("res://features/act_opening/domestic_daylight.gd")
const HOUSE := preload("res://levels/act_i/layout/house_blockout.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var house := HOUSE.instantiate() as Node3D
	host.add_child(house)
	DAYLIGHT.setup(house)
	var ceiling := house.get_node("InteriorFinish/UpperCeiling") as MeshInstance3D
	var window := house.get_node("InteriorFinish/BedroomWindow") as SpotLight3D
	_check(ceiling.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		and window.shadow_enabled, "The bedroom has a shaded ceiling and a shadowed window light")
	var oak := false
	for node: Node in house.get_node("Shell/floor_ground").find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part and part.mesh and part.mesh.get_surface_count() > 0:
			oak = oak or part.get_surface_override_material(0) is ShaderMaterial
	_check(oak, "The floor has a local oak finish")
	var printed := LUNCH.printed_map()
	_check(printed != null and printed.get_parent() == null and printed.get_child_count() == 3,
		"The printed map is available without starting lunch")
	if printed:
		var middle := printed.get_child(1) as Node3D
		_check(middle != null and is_equal_approx(middle.position.x, 0.099)
			and middle.get_child_count() > 1, "The centre panel contains Mum's ink")
		printed.free()
	var lamp := LAMP.new()
	host.add_child(lamp)
	var glow := lamp.get_node_or_null("LinenGlow") as OmniLight3D
	_check(glow != null and glow.light_energy > 0.0 and glow.omni_range < 2.5,
		"The reading lamp has a warm, local light")
	var shade := false
	for node in lamp.get_children():
		if node is MeshInstance3D:
			var material := node.material_override as StandardMaterial3D
			shade = shade or (material != null and material.vertex_color_use_as_albedo
				and material.cull_mode == BaseMaterial3D.CULL_DISABLED)
	_check(shade, "The pleated shade is visible from both sides")
	var toy := TOY.new()
	host.add_child(toy)
	var plush := false
	for node in toy.get_children():
		if node is MeshInstance3D and node.material_override is ShaderMaterial:
			plush = true
	_check(plush, "The repaired toy uses a cloth finish")
	var quiet := QUIET.new()
	host.add_child(quiet)
	quiet._build_sun_patch()
	_check(quiet._sun_patch != null and quiet._sun_material is ShaderMaterial,
		"The window light has a soft, patterned surface")
	quiet.advance(0.5, false, Vector3.ZERO, false)
	_check(absf(float(quiet._sun_material.get_shader_parameter("breeze"))) > 0.0,
		"The leaf shadow moves with the room breeze")
	# The temporary chair only changes the scripted lunch, and restores the
	# original furniture for free play.
	var opening := Node3D.new()
	host.add_child(opening)
	var branch: Node3D = opening
	for label: String in ["Survey", "House", "CommonRooms"]:
		var next := Node3D.new()
		next.name = label
		branch.add_child(next)
		branch = next
	var original: Array[Node3D] = []
	for label: String in ["Chair00", "Chair10"]:
		var chair := Node3D.new()
		chair.name = label
		branch.add_child(chair)
		original.append(chair)
	var lunch := LUNCH.new()
	opening.add_child(lunch)
	lunch._opening = opening
	var berries := lunch._make_berry_box()
	var fruit_count := 0
	for piece: Node in berries.get_children():
		if str(piece.name).begins_with("FruitBerry"):
			fruit_count += 1
	_check(fruit_count == 4, "The shared box contains four small strawberries")
	lunch._arrange_chairs()
	_check(lunch._lunch_chair != null and lunch._lunch_chair.position.is_equal_approx(LUNCH.CHILD_SEAT)
		and not original[0].visible and not original[1].visible, "Chibi has a chair at the table end")
	lunch._restore_chairs()
	_check(original[0].visible and original[1].visible and not lunch._lunch_chair.visible,
		"The original chairs return after lunch")
	host.queue_free()
	await host.tree_exited
	await process_frame
	print("MOVING_DAY_HOUSEHOLD_FINISH ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
