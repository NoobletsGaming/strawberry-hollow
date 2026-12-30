extends "res://tests/sandboxed_test.gd"
## The folding desk keeps its original contact plane and one opaque draw.

const DESK := preload("res://features/hollow/glen/rain/fold_mat.gd")
const TISSUE := preload("res://features/hollow/glen/rain/fold_mat.gdshader")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var desk := DESK.new()
	root.add_child(desk)
	desk.set_season(2)
	desk.setup()
	var part := desk.get_node("LeafDesk") as MeshInstance3D
	_check(part != null and desk.get_child_count() == 1, "One combined draw")
	if part == null:
		desk.free()
		quit(1)
		return
	var material := part.mesh.surface_get_material(0) as ShaderMaterial
	_check(material != null and material.shader == TISSUE, "The desk uses the tissue shader")
	if material != null:
		_check(int(material.get_shader_parameter(&"season")) == 2, "Season set before setup")
		desk.set_season(99)
		_check(int(material.get_shader_parameter(&"season")) == 3, "Season is clamped")
	var arrays: Array = part.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	_check(vertices.size() == colours.size() and indices.size() > 0
		and indices.size() < 72000, "Combined geometry stays within budget")
	var wood := false
	var veins := false
	var top := false
	var underside := false
	for colour: Color in colours:
		wood = wood or absf(colour.a - 0.20) < 0.015
		veins = veins or absf(colour.a - 0.46) < 0.015
		top = top or colour.a > 0.98
		underside = underside or absf(colour.a - 0.72) < 0.015
	_check(wood and veins and top and underside, "All four tissues are present")
	var centre: Vector3 = desk._surface(0.5, 0.0)
	var lower: Vector3 = desk._surface(0.5, 0.0, false)
	_check(absf(centre.y + 0.007157) < 0.00005 and absf(centre.y - lower.y - 0.022) < 0.0001,
		"The original sheet support and underside remain aligned")
	desk.place(-1)
	_check(desk.position.is_equal_approx(Vector3(-1.66, 0.485, -3.23))
		and absf(desk.rotation.y + 1.09) < 0.0001, "Original left desk frame")
	desk.place(1)
	desk.setup()
	_check(desk.position.is_equal_approx(Vector3(1.66, 0.485, -3.23))
		and absf(desk.rotation.y - 1.09) < 0.0001 and desk.get_child_count() == 1,
		"Original right desk frame and idempotent setup")
	desk.free()
	if failures == 0:
		print("PASS: Glen folding leaf")
	quit(1 if failures else 0)
