extends "res://tests/sandboxed_test.gd"
## Geometry and lifetime checks for the walking-lens cutaway. Visual proof
## uses the archived frame_run loom mark and a second weaving-camera capture.
const BENCH := preload("res://features/hollow/workshop/bench.gd")
const WORK := preload("res://features/hollow/workshop/workshop.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	# Actual eye/feet from the 923 x 426 walking camera, including its pitch.
	var feet := Vector3(12.55, 2.24, -34.51)
	var eye := Vector3(14.60193, 3.484754, -34.73376)
	var post := Vector3(WORK.SITE.x + 0.90, 2.62, WORK.SITE.z + 0.54)
	var ok := BENCH.sight_coverage(eye, feet, post) > 0.95
	ok = ok and BENCH.sight_coverage(eye, feet, post - Vector3.UP * 0.40) > 0.95
	# The previous elliptical mask still cut through the headband.
	ok = ok and BENCH.sight_coverage(eye, feet, post + Vector3.UP * 0.80) > 0.95
	ok = ok and BENCH.sight_coverage(eye, feet, post + Vector3.UP * 1.25) < 0.01
	ok = ok and BENCH.sight_coverage(eye, feet, post + Vector3.FORWARD * 0.58) < 0.01
	ok = ok and BENCH.sight_coverage(eye, feet, Vector3(12.20, 2.62, -34.49)) == 0.0
	ok = ok and BENCH.sight_coverage(feet, feet, post) == 0.0
	# Reverse and sideways views must not cut a post behind the lens.
	ok = ok and BENCH.sight_coverage(Vector3(11.8, 3.09, -34.51), feet, post) == 0.0
	var work := WORK.new()
	root.add_child(work)
	work.setup()
	var bench = work.get_node("BriarsShelter")
	var upright = bench.get_node("HazelUprights")
	var shadow = bench.get_node("UprightShadows")
	var old_contact: int = work.contacts.get_rid().get_id()
	ok = ok and upright.mesh == shadow.mesh
	ok = ok and shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	ok = ok and not bool(bench._sight.get_shader_parameter(&"sight_enabled"))
	bench.sight(eye, feet, true)
	ok = ok and bool(bench._sight.get_shader_parameter(&"sight_enabled"))
	ok = ok and bench._sight.get_shader_parameter(&"feet_world") == feet
	bench.sight(Vector3.ZERO, Vector3.ZERO, false)
	ok = ok and not bool(bench._sight.get_shader_parameter(&"sight_enabled"))
	ok = ok and work.contacts.get_rid().get_id() == old_contact
	work.free()
	var player := Node3D.new()
	var lens := Camera3D.new()
	root.add_child(player)
	root.add_child(lens)
	player.position = WORK.SITE + Vector3.UP * 0.42
	lens.position = Vector3(10.152, 3.837, -36.582)
	lens.make_current()
	var placed := WORK.new()
	root.add_child(placed)
	placed.setup(player, lens)
	placed._process(0.0)
	var frame = placed.get_node("BriarsShelter")
	var sample = placed.get_node("BriarsSample")
	for part in ["SplitHazel", "OverlappingLeafRoof", "CordAndShavings"]:
		ok = ok and frame.get_node(part).get_active_material(0) == frame._sight
	ok = ok and sample.material_override == placed._samples
	ok = ok and placed._samples == placed._display.material_override
	ok = ok and placed._samples != WORK.WOVEN.solid()
	# The cloth at this point is on the line to the real back of the loom,
	# so the post and the sample both need to clear the walking view.
	var rack := Vector3(-0.55, 0.94, -0.505) + WORK.SITE
	var coverage := BENCH.sight_coverage(lens.position, player.position, rack)
	print("Rack at walking height ", coverage, " restored materials ", ok, " walking ", placed._sight_live)
	ok = ok and coverage > 0.95
	for surface: ShaderMaterial in [frame._sight, placed._samples, placed._cut]:
		ok = ok and bool(surface.get_shader_parameter(&"sight_enabled"))
		ok = ok and surface.get_shader_parameter(&"eye_world") == lens.position
	player.position = WORK.SITE + Vector3.FORWARD * 5.0
	placed._process(0.0)
	for surface: ShaderMaterial in [frame._sight, placed._samples, placed._cut]:
		ok = ok and not bool(surface.get_shader_parameter(&"sight_enabled"))
	placed.free()
	lens.free()
	player.free()
	print("HOLLOW LOOM SIGHT ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
