extends "res://tests/sandboxed_test.gd"
## The plants are rooted on dry ground, outside all walking marks and water.

const EDGE := preload("res://features/hollow/glen/rain/edge.gd")
const RILL := preload("res://features/hollow/glen/rain/runnels.gd")
const M := preload("res://features/hollow/glen/rain/shape.gd")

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

func _slope(p: Vector2) -> float:
	return 0.12 + p.x * 0.08

func _run() -> void:
	var rill := RILL.new()
	root.add_child(rill)
	rill.setup()
	var edge := EDGE.new()
	rill.add_child(edge)
	edge.set_season(2)
	edge.setup(rill)
	var count := edge.get_child_count()
	edge.setup(rill)
	_check(count > 0 and count <= EDGE.KINDS and edge.get_child_count() == count, "Shared batches and idempotent setup")
	_check(edge.find_children("*", "CollisionObject3D", true, false).is_empty(), "No gameplay collision")
	_check(not edge.is_processing() and not edge.is_physics_processing(), "Caller owns presentation")
	var frames: Array[Dictionary] = edge.frames()
	var kinds := PackedInt32Array()
	kinds.resize(EDGE.KINDS)
	var base_count := 0
	var cove_count := 0
	var landing_count := 0
	for site: Dictionary in frames:
		var p: Vector2 = site.point
		var frame: Transform3D = site.frame
		var radius: float = site.radius
		var kind: int = site.kind
		kinds[kind] += 1
		_check(EDGE.is_safe(p, radius), "Dry, off-path and clear of the props")
		_check(absf(frame.origin.y + 0.005 - edge.ground_height(p)) < 0.0002, "Root follows the actual ground")
		_check(frame.basis.determinant() > 0.0 and frame.origin.is_finite(), "Finite upright frame")
		_check(frame.basis.y.normalized().dot(Vector3.UP) > 0.97, "Plants remain upright")
		# Independently sample the water centre lines. No stem can be planted
		# in a channel even when the flow is switched off.
		for side: int in [-1, 1]:
			for j in 21:
				var t := float(j) / 20.0
				_check(p.distance_to(_xz(RILL.channel_point(side, t))) > RILL.half_width(t) - 0.015,
					"Root clears the channel")
		if p.x > 0.3 and p.y > -1.0:
			base_count += 1
		if absf(p.x) < 0.95 and absf(p.y + 3.73) < 0.70:
			cove_count += 1
		if absf(p.x) > 1.5 and p.y < -6.75:
			landing_count += 1
	for kind in EDGE.KINDS:
		_check(kinds[kind] > 0, "All six botanical forms occur")
	_check(base_count >= 3 and cove_count >= 3 and landing_count >= 2, "Key views have small colonies")
	for side: int in [-1, 1]:
		_check(not EDGE.is_dry(Vector2(float(side) * RILL.POOL_X, RILL.POOL_Z)), "Pool excluded")
		_check(not EDGE.is_dry(_xz(RILL.channel_point(side, 0.55))), "Channel excluded")
	for mark: Vector2 in M.AROUND:
		_check(not EDGE.is_safe(mark, 0.01), "Walking marks remain clear")
	var triangles := 0
	for child: Node in edge.get_children():
		var draw := child as MultiMeshInstance3D
		_check(draw != null, "Only shared MultiMesh draws")
		if draw == null:
			continue
		var arrays := draw.multimesh.mesh.surface_get_arrays(0)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		triangles += int(float(indices.size()) / 3.0) * draw.multimesh.instance_count
		_check(arrays[Mesh.ARRAY_NORMAL] != null, "Sculpted forms have normals")
		var mat := draw.material_override as ShaderMaterial
		_check(mat != null and int(mat.get_shader_parameter(&"season")) == 2, "Season applied")
	_check(triangles > 0 and triangles <= EDGE.BUDGET, "Complete bank stays within budget")
	edge.set_season(99)
	var first := edge.get_child(0) as MultiMeshInstance3D
	_check(int((first.material_override as ShaderMaterial).get_shader_parameter(&"season")) == 3, "Season clamped")
	# Other banks can supply their own safe sites and height field.
	var custom := EDGE.new()
	root.add_child(custom)
	custom.setup(null, [{"point": Vector2(1, 2), "kind": EDGE.Kind.CLOVER, "size": 1.0, "turn": 0.2},
		{"point": Vector2.ZERO, "kind": -1}], Callable(self, "_slope"))
	var custom_frames := custom.frames()
	_check(custom_frames.size() == 1, "Invalid custom sites are ignored")
	if custom_frames.size() == 1:
		var frame: Transform3D = custom_frames[0].frame
		_check(absf(frame.origin.y - 0.195) < 0.0002, "Custom sampler seats the root")
	custom.free()
	rill.free()
	print("Rain edge checks ", checks, " failures ", failures, " triangles ", triangles, " sites ", frames.size())
	quit(1 if failures else 0)
