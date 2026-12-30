extends "res://tests/sandboxed_test.gd"
## The clipping and petal follow the front of the cradle. They must remain
## independent of one another, including during reload and an invalid dress.

const REMNANT := preload("res://features/hollow/immersion/family/remnant.gd")
const LINING := preload("res://features/hollow/immersion/nesting/lining.gd")
const WOVEN := preload("res://features/hollow/workshop/woven.gd")
const BOOK := preload("res://features/hollow/glen/seed_book.gd")

var _checks := 0
var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)

func _mesh_ok(mesh: ArrayMesh, label: String) -> int:
	if mesh == null or mesh.get_surface_count() != 1:
		_expect(false, label + " is one mesh surface")
		return 0
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	_expect(points.size() > 0 and normals.size() == points.size(), label + " has normals")
	_expect(indices.size() % 3 == 0, label + " has complete triangles")
	var finite := true
	for p in points:
		finite = finite and p.is_finite()
	_expect(finite, label + " has finite points")
	var outward := true
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var cross := (points[b] - points[a]).cross(points[c] - points[a])
		outward = outward and cross.dot(normals[a] + normals[b] + normals[c]) <= 0.00000001
	_expect(outward, label + " is clockwise from outside")
	_expect(mesh.get_aabb().end.z < LINING.BASE.z, label + " stays in front of the cup centre")
	return floori(float(indices.size()) / 3.0)

func _run() -> void:
	var remnant := REMNANT.new()
	root.add_child(remnant)
	remnant.setup()
	remnant.setup()
	_expect(remnant.get_child_count() == 2, "setup is idempotent and uses two instances")
	var cloth := remnant.get_node("Cloth") as MeshInstance3D
	var petal := remnant.get_node("Petal") as MeshInstance3D
	_expect(not cloth.visible and not petal.visible, "initially hidden")
	remnant.dress(0, 0, "0124")
	_expect(not cloth.visible and not petal.visible, "stage zero hides both")
	remnant.dress(3, 0, "0124")
	_expect(cloth.visible and petal.visible, "both keepsakes visible")
	var cloth_mesh := cloth.mesh as ArrayMesh
	var petal_mesh := petal.mesh as ArrayMesh
	var total := _mesh_ok(cloth_mesh, "cloth") + _mesh_ok(petal_mesh, "petal")
	_expect(total < 2500, "combined triangle budget")
	remnant.dress(3, 0, "0124")
	_expect(cloth.mesh == cloth_mesh and petal.mesh == petal_mesh, "unchanged dress reuses meshes")
	remnant.dress(2, -1, "0124")
	_expect(not cloth.visible and petal.visible, "petal alone")
	remnant.dress(1, 23, "")
	_expect(cloth.visible and not petal.visible, "cloth alone")
	_expect(_mesh_ok(cloth.mesh as ArrayMesh, "early cloth") < 2500, "early cloth budget")
	remnant.dress(2, 24, "6666")
	_expect(not cloth.visible and not petal.visible, "out-of-range codes are absent")
	remnant.dress(9, 0, "0000")
	_expect(not cloth.visible and not petal.visible, "invalid stage is absent")
	for code in ["", "012", "01234", "0x24", "-123", "０１２４", "0５24", "5065", "6666"]:
		remnant.dress(3, 0, code)
		_expect(cloth.visible and not petal.visible, "invalid petal: " + code)
	for code in ["5555", "5055", "0125", "5000", "4503", "5432"]:
		remnant.dress(2, -1, code)
		_expect(BOOK.valid(code) and petal.visible and not cloth.visible, "valid petal: " + code)
		_expect(_mesh_ok(petal.mesh as ArrayMesh, code) < 2500, "mixed petal budget")
	_expect(REMNANT.DARKS[5] == Color("438365") and REMNANT.LIGHTS[5] == Color("a9d2a2"),
		"mint uses the pressed Snowcup colours")
	for stage in [2, 3]:
		var tucked: Vector3 = remnant._cloth_at(0.5, 0.0, stage)
		var brow: Vector3 = remnant._cloth_at(0.5, 0.30, stage)
		var corner: Vector3 = remnant._cloth_at(0.5, 1.0, stage)
		_expect(brow.y > tucked.y and brow.z < tucked.z and corner.z < brow.z,
			"cloth rises over the brow and drapes forward")
		var low: Vector3 = remnant._petal_at(0.5, 0.80, stage, "5055")
		var tip: Vector3 = remnant._petal_at(0.5, 1.0, stage, "5055")
		_expect(tip.y > low.y and tip.z < low.z, "petal tip curls up and out")
	for code in range(24):
		remnant.dress(3, code, "")
		_expect(cloth.visible and not petal.visible and cloth.mesh != null, "cloth code %d" % code)
	for dye in WOVEN.DYES:
		var plain := WOVEN.design(2, dye)
		var embroidered := WOVEN.design(3, dye)
		_expect(WOVEN.dye_of(embroidered) == dye and WOVEN.pattern_of(embroidered) == 3,
			"workshop dye and pattern round trip")
		remnant.dress(3, plain, "")
		var plain_count := _mesh_ok(cloth.mesh as ArrayMesh, "plain cloth")
		remnant.dress(3, embroidered, "5555")
		var stitch_count := _mesh_ok(cloth.mesh as ArrayMesh, "embroidered cloth")
		var petal_count := _mesh_ok(petal.mesh as ArrayMesh, "mint petal")
		_expect(stitch_count > plain_count and stitch_count + petal_count < 2500,
			"acorn and satin prints fit the combined budget")
	_expect(WOVEN.acorn(4, 0) and not WOVEN.acorn(0, 0), "workshop acorn chart is available")
	for digit in range(6):
		var code := "%d%d%d%d" % [digit, digit, digit, digit]
		remnant.dress(2, -1, code)
		_expect(petal.visible and not cloth.visible, "petal code " + code)
		_expect(_mesh_ok(petal.mesh as ArrayMesh, code) < 2500, "petal budget")
	remnant.advance(NAN, INF)
	remnant.free()
	print("test_immersion_remnant: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
