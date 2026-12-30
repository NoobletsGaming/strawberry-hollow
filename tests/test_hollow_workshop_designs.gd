extends "res://tests/sandboxed_test.gd"
## Every saved design keeps its colour and pattern, including the pressed dyes.
const WOVEN := preload("res://features/hollow/workshop/woven.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		push_error("FAIL: " + detail)

func _run() -> void:
	var hub := root.get_node("SaveHub")
	_check(DisplayServer.get_name() == "headless" and sandbox_problem(
		OS.get_environment(SANDBOX_ENV), OS.get_user_data_dir()).is_empty()
		and is_inside(ProjectSettings.globalize_path(hub.app.dir), OS.get_environment(SANDBOX_ENV)),
		"Disposable test scope")
	if failures:
		quit(1)
		return
	var seen := {}
	for pattern in WOVEN.PATTERNS:
		for dye in WOVEN.DYES:
			var code := WOVEN.design(pattern, dye)
			seen[code] = true
			_check(WOVEN.pattern_of(code) == pattern and WOVEN.dye_of(code) == dye,
				"Design %d round-trips" % code)
			if pattern < 3 and dye < 3:
				_check(code == pattern * 3 + dye, "Original design %d keeps its saved code" % code)
	_check(seen.size() == WOVEN.code_count() and seen.has(0) and seen.has(23),
		"All 24 designs have distinct codes")
	_check(WOVEN.COLOURS[3][0] == Color("485a9e") and WOVEN.COLOURS[4][0] == Color("cb702f")
		and WOVEN.COLOURS[5][0] == Color("ab88c4"), "Pressed flower dyes retain their base colours")
	_check(WOVEN.acorn(4, 0) and WOVEN.acorn(1, 3) and WOVEN.acorn(4, 7)
		and not WOVEN.acorn(0, 0) and not WOVEN.acorn(1, 7),
		"The acorn has a stem, cup, tapered body and open corners")
	var ground := WOVEN.mesh_for(WOVEN.design(0, 3))
	var acorn := WOVEN.mesh_for(WOVEN.design(3, 3))
	var ground_vertices: PackedVector3Array = ground.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var acorn_vertices: PackedVector3Array = acorn.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_check(acorn_vertices.size() > ground_vertices.size() and acorn == WOVEN.mesh_for(WOVEN.design(3, 3)),
		"The raised supplementary weft is generated once and cached")
	for dye in range(3, WOVEN.DYES):
		var mounted := WOVEN.mounted_for(WOVEN.design(3, dye))
		_check(mounted != null and mounted.get_surface_count() == 1 and WOVEN.rim_for(dye) != null,
			"Pressed dye %d also mounts on the stool" % dye)
	print("HOLLOW_WORKSHOP_DESIGNS ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
