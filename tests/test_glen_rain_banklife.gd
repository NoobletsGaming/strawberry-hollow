extends "res://tests/sandboxed_test.gd"
## Dry-crest placement, geometry and lifecycle checks. The staged continuous
## runnels.gd is required. This test does not build the full hollow.

const BANK := preload("res://features/hollow/glen/rain/banklife.gd")
const RILL := preload("res://features/hollow/glen/rain/runnels.gd")

const STONES := preload("res://features/hollow/glen/rain/shore_stones.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var rill := RILL.new()
	for side: int in [0, -1, 1]:
		rill._paths.append(rill._path(side))
	root.add_child(rill)
	var bank := BANK.new()
	rill.add_child(bank)
	bank.set_season(2)
	bank.setup(null)
	_check(bank.get_child_count() == 0, "An absent rill does not build")
	_check(not BANK.anchor(rill, 0, 0.0, 0.1).is_finite(), "Invalid side is rejected")
	_check(not BANK.clear_site(Vector2.ZERO, -0.1), "Negative envelopes are rejected")
	for side: int in [-1, 1]:
		_check(not BANK.clear_site(Vector2(float(side) * RILL.POOL_X, RILL.POOL_Z), 0.0),
			"The pool and boat turn remain clear")
		_check(not BANK.clear_site(Vector2(float(side) * 1.92, -5.93), 0.0), "Pegs stay clear")
		_check(not BANK.clear_site(Vector2(float(side) * 1.61, -6.10), 0.0), "Landings stay clear")
	_check(not BANK.clear_site(Vector2(0.0, -3.73), 0.0), "The guest's cup stays clear")
	var by_side := [0, 0]
	var kinds := {"moss": 0, "fan": 0, "clover": 0, "flower": 0}
	var pads := 0
	for group: Array in BANK.GROUPS:
		var side := int(group[0])
		var angle := float(group[1])
		var p := BANK.anchor(rill, side, angle, 0.13)
		if not p.is_finite():
			continue
		by_side[0 if side < 0 else 1] += 1
		kinds[String(group[2])] += 1
		_check(BANK.clear_site(p, 0.13), "Plant envelope leaves routes and props clear")
		_check(float(rill.surface_height(p)) >= BANK.DRY_Y, "Roots sit above the high water")
		for offset: float in [0.0, -0.075, 0.065]:
			var q := BANK.anchor(rill, side, angle + offset, 0.115)
			if q.is_finite():
				pads += 1
				_check(BANK.clear_site(q, 0.115), "Cushion envelope stays clear")
				_check(float(rill.surface_height(q)) >= BANK.DRY_Y, "Cushions sit on the crest")
	_check(by_side[0] >= 5 and by_side[1] >= 5, "Both pools have broken colonies")
	for kind: String in kinds:
		_check(int(kinds[kind]) > 0, "The " + kind + " form occurs")
	_check(pads >= 24, "There are enough separate moss cushions")
	bank.setup(rill)
	_check(bank.get_child_count() == 1, "One shared draw")
	bank.setup(rill)
	_check(bank.get_child_count() == 1, "Setup is idempotent")
	_check(not bank.is_processing() and not bank.is_physics_processing(), "No per-frame processing")
	_check(bank.find_children("*", "CollisionObject3D", true, false).is_empty(), "No collision")
	var draw := bank.get_child(0) as MeshInstance3D if bank.get_child_count() else null
	if draw == null:
		_check(false, "The crest mesh exists")
	else:
		_check(draw.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "No fine-detail shadow pass")
		var arrays := draw.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var triangles := int(float(indices.size()) / 3.0)
		_check(triangles > 4000 and triangles <= BANK.BUDGET, "Geometry stays within budget")
		_check(normals.size() == verts.size(), "Every vertex has a normal")
		var weights: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var rooted := 0
		var free := 0
		var ok := weights.size()==verts.size()
		for weight: Vector2 in weights:
			ok = ok and weight.is_finite() and weight.x>=0.0 and weight.x<=1.0
			if weight.x<=.0001:
				rooted += 1
			if weight.x>.9:
				free += 1
		_check(ok and rooted>150 and free>50, "The breeze lifts the tips and leaves the roots in place")
		for v: Vector3 in verts:
			_check(v.is_finite(), "Finite geometry")
		var mat := draw.material_override as ShaderMaterial
		_check(mat != null and int(mat.get_shader_parameter(&"season")) == 2, "Initial season is applied")
		bank.set_season(99)
		_check(mat != null and int(mat.get_shader_parameter(&"season")) == 3, "Season is clamped")
		print("Rain banklife triangles ", triangles, " groups ", by_side, " cushions ", pads)
	var stones := STONES.new()
	rill.add_child(stones)
	stones.setup(rill)
	var actual := BANK.new()
	rill.add_child(actual)
	actual.setup(rill, stones.sites)
	for patch: Node3D in [bank,actual]:
		print("Bells beside the pool ",patch.bell_roots)
		_check(patch.bell_roots.size() in [1,2,3], "Only a few bellflowers grow here")
		for foot: Vector2 in patch.bell_roots:
			_check(BANK.clear_site(foot, .135), "The hanging heads leave the boat and walk clear")
			if patch==actual:
				_check(BANK._stone_gap(foot, stones.sites)>=.0219, "A bell does not grow through a stone")
	rill.free()
	print("Rain banklife checks ", checks, " failures ", failures)
	quit(1 if failures else 0)
