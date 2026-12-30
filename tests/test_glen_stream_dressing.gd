extends "res://tests/sandboxed_test.gd"
## Stream-bank geometry, raft clearance and bounded batch costs.

const BANK := preload("res://features/hollow/glen/land/stream_dressing.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const WATER := preload("res://features/hollow/glen/land/reach_water.gdshader")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

func _rigid(p: Transform3D) -> bool:
	return p.origin.is_finite() and p.basis.x.is_finite() and p.basis.y.is_finite() and \
		p.basis.z.is_finite() and absf(p.basis.determinant() - 1.0) < 0.001

func _triangles(mesh: Mesh) -> int:
	var result := 0
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		result += (indices.size() if indices != null and indices.size() > 0 else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return result

func _run() -> void:
	var dock := BANK.dock_pose()
	var stance := BANK.dock_stance()
	_check(_rigid(dock) and _rigid(stance), "finite dock and stance frames")
	_check(absf(dock.origin.y - MAP.water_y(dock.origin.z)) < 0.001, "raft floats at the water surface")
	_check(MAP.contains(stance.origin, true, false, false), "dock stance is on the east bank")
	var sq := _xz(stance.origin)
	_check(absf(sq.x - MAP.stream_x(sq.y) - MAP.stream_width(sq.y) - 1.03) < 0.001, "stance clears the walking edge")
	_check(sq.distance_to(MAP.VIEWS[1]) < 3.0, "dock is close to the east overlook")
	var bow := dock * Vector3(0, 0, 0.92)
	_check(Vector2(stance.basis.z.x, stance.basis.z.z).dot((_xz(bow) - sq).normalized()) > 0.999,
		"stance faces the bow")
	# Use the leaf's tapered outline, rather than a rectangular bounding box.
	for i in 41:
		var t := float(i) / 40.0
		var width := 0.51 * pow(maxf(0.0, sin(PI * t)), 0.68)
		for sign_side: float in [-1.0, 1.0]:
			var p := dock * Vector3(sign_side * width, 0, lerpf(-0.92, 0.92, t))
			_check(BANK._ground_y(_xz(p)) < MAP.water_y(p.z) - 0.04, "leaf hull clears the bank")
	for side: float in [-1.0, 1.0]:
		for bridge_index in MAP.BRIDGE_Z.size():
			var bridge := float(MAP.BRIDGE_Z[bridge_index])
			_check(not BANK._free(bridge, side, 0.0), "bridge dressing is clear")
			var z := bridge
			var p := Vector2(MAP.stream_x(z) + side * (MAP.stream_width(z) + 0.18), z)
			_check(BANK._ground_y(p) < MAP.bridge_y(p, bridge_index) - 0.08, "substrate stays below the bridge")
		for i in 731:
			var z := lerpf(BANK.Z0, BANK.Z1, float(i) / 730.0)
			var edge := BANK._edge_x(z, side)
			var distance := absf(edge - MAP.stream_x(z)) - MAP.stream_width(z)
			_check(distance >= -0.10 and distance <= 0.26, "water edge stays near the existing channel at %s on side %s (offset %s)" % [z,side,distance])
			var p := Vector2(MAP.stream_x(z) + side * (MAP.stream_width(z) + 0.82), z)
			_check(absf(BANK._base_y(p) - MAP.turf_height(p)) < 0.0001, "bank uses rendered turf")
			_check(BANK._ground_y(p) - BANK._base_y(p) <= 0.046, "walking capsule stays on original ground")
		# Small changes along the shore remain continuous and stay in the channel.
		for i in 220:
			var z := lerpf(BANK.Z0 + 0.04, BANK.Z1 - 0.04, float(i) / 219.0)
			var edge := BANK._edge_x(z, side)
			var next := BANK._edge_x(z + 0.04, side)
			_check(absf(next - edge) < 0.18, "shore edge has no abrupt steps")
	_check(not BANK._free(BANK.DOCK_Z, 1.0, 0.0), "dock cradle is reserved")
	# The channel follows these route equations. UVs refine the two water edges.
	for i in 129:
		var z := lerpf(-70.0, -6.0, float(i) / 128.0)
		var centre := 83.0 + 0.55 * sin((z + 38.0) * 0.33)
		var width := 0.82 + 0.08 * sin(z * 1.2) + 0.06 * cos(z * 0.54)
		var height := 7.65 - 0.012 * (z + 48.0)
		_check(absf(centre - MAP.stream_x(z)) < 0.0001, "water centre matches channel")
		_check(absf(width - MAP.stream_width(z)) < 0.0001, "water width matches channel")
		_check(absf(height - MAP.water_y(z)) < 0.0001, "water plane matches channel")
	_check(WATER != null, "water shader is available")
	var parent := Node3D.new()
	root.add_child(parent)
	var worker := BANK.new()
	for i in 6:
		_check(worker.prepare(parent) == (i == 5), "incremental build phase")
	var children := parent.get_child_count()
	_check(worker.prepare(parent) and parent.get_child_count() == children, "build is idempotent")
	worker.set_season(2)
	var ground := parent.find_child("LoamAndMoss", true, false) as MeshInstance3D
	_check(ground != null, "bank surface is mounted")
	if ground != null:
		var mat := ground.mesh.surface_get_material(0) as ShaderMaterial
		_check(mat != null and mat.get_shader_parameter("season_tint") != Vector3.ONE, "bank follows the season")
	var roots := parent.find_child("RootFingersAndCradle", true, false) as MeshInstance3D
	_check(roots != null, "root ridges are batched")
	if roots != null:
		var root_mat := roots.mesh.surface_get_material(0) as ShaderMaterial
		_check(root_mat != null and root_mat.get_shader_parameter("surface_kind") == 4,
			"root ridges use the moss and wood material")
		_check(root_mat != null and root_mat.get_shader_parameter("season_tint") != Vector3.ONE,
			"root moss follows the season")
	_check(parent.find_children("*", "CollisionObject3D", true, false).is_empty(), "no new collision")
	_check(parent.find_children("*", "CollisionShape3D", true, false).is_empty(), "no collision shapes")
	_check(not parent.is_processing() and not parent.is_physics_processing(), "no frame work")
	var draws := 0
	var triangles := 0
	for node: Node in parent.find_children("*", "MeshInstance3D", true, false):
		if node is MeshInstance3D:
			draws += node.mesh.get_surface_count()
			triangles += _triangles(node.mesh)
			_check(node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no extra shadow pass")
	_check(draws <= 7, "at most seven batched surfaces")
	_check(triangles <= 35000, "shore remains within the triangle budget")
	parent.free()
	print("Stream dressing checks ", checks, " with ", failures, " failures, ", draws, " surfaces and ", triangles, " triangles")
	quit(1 if failures else 0)
