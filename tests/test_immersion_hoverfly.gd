extends "res://tests/sandboxed_test.gd"
## The complete hoverfly in authored units. No scene, clock or renderer is needed.

const HOVER := preload("res://features/hollow/immersion/orchard/hoverfly.gd")
const LEGS := preload("res://features/hollow/immersion/orchard/tarsi.gd")
var checks := 0
var faults := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		faults += 1
		if faults < 8:
			push_error(message)


func _finite_frame(frame: Transform3D) -> bool:
	return frame.origin.is_finite() and frame.basis.x.is_finite() \
		and frame.basis.y.is_finite() and frame.basis.z.is_finite()


func _mesh_checks(rig: HOVER) -> void:
	var triangles := 0
	var valid := true
	var parts := rig.find_children("*", "MeshInstance3D", true, false)
	for part: MeshInstance3D in parts:
		var mesh := part.mesh
		valid = valid and mesh != null and mesh.get_surface_count() == 1
		var arrays := mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		valid = valid and points.size() == normals.size() and indices.size() % 3 == 0
		for i in points.size():
			valid = valid and points[i].is_finite() and normals[i].is_finite()
			valid = valid and absf(normals[i].length() - 1.0) < 0.002
		for index in indices:
			valid = valid and index >= 0 and index < points.size()
		triangles += floori(float(indices.size()) / 3.0)
	_expect(valid, "All five surfaces have finite, unit normals and valid triangles")
	_expect(parts.size() == 5 and triangles < 6500, "One body, one head, two wings and one set of legs")
	_expect(rig.find_children("*", "Light3D", true, false).is_empty(), "No hardware lights")
	_expect(rig.find_children("*", "GPUParticles3D", true, false).is_empty()
		and rig.find_children("*", "CPUParticles3D", true, false).is_empty()
		and rig.find_children("*", "Timer", true, false).is_empty(), "No particles or timers")
	_expect(rig.find_children("*", "", true, false).size() == 7, "No extra scene nodes")


func _face_checks(rig: HOVER) -> void:
	var arrays := rig.head.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var eye_counts := Vector2i.ZERO
	var embedded := Vector2i.ZERO
	var exposed := Vector2i.ZERO
	var mouth_count := 0
	var feeler_count := 0
	var clear_finish := true
	for i in points.size():
		var p := points[i]
		if uv[i].x > 2.5:
			var side := 0 if p.x < 0.0 else 1
			eye_counts[side] += 1
			# Implicit surface of the tapered face oval, in head space.
			var y := p.y / 0.046
			var k := 1.0 + 0.06 * y
			var shell := pow(p.x / (0.049 * k), 2.0) + pow(p.z / (0.044 * k), 2.0) + y*y
			if shell < 0.98:
				embedded[side] += 1
			if shell > 1.02:
				exposed[side] += 1
		# Mouth and feelers must carry their own finish tag, independent of
		# the UVs produced by the tube and oval helpers.
		if p.y < -0.050:
			mouth_count += 1
			clear_finish = clear_finish and absf(uv[i].x) < 0.001
		if p.z < -0.050 and p.y > -0.005:
			feeler_count += 1
			clear_finish = clear_finish and absf(uv[i].x) < 0.001
	_expect(eye_counts.x > 50 and eye_counts.y > 50 and embedded.x > 0 and embedded.y > 0
		and exposed.x > 0 and exposed.y > 0, "Both eyes intersect the face and remain visible")
	_expect(mouth_count > 10 and feeler_count > 0 and clear_finish,
		"Mouth and feelers use a consistent dark finish")
	var trunk := rig.get_node("Honey") as MeshInstance3D
	for sip: float in [0.0, 0.5, 1.0]:
		for glance: float in [-1.0, 0.0, 1.0]:
			rig.pose(0.0, 0.0, sip, glance)
			var head_box: AABB = rig.head.transform * rig.head.mesh.get_aabb()
			_expect(trunk.mesh.get_aabb().intersects(head_box), "Head remains joined to thorax")
			_expect(rig.face().is_finite() and rig.mouth().is_finite(), "Face anchors stay finite")
	rig.pose(0.0, 0.0, 1.0, -1.0)
	var mouth: Vector3 = rig.mouth()
	_expect(absf(mouth.y + HOVER.STAND) < 0.0015 and mouth.z < -0.085 and mouth.z > -0.097,
		"The lapping pad reaches the flower plane ahead of the feet")
	var full_sip: Transform3D = rig.head.transform
	rig.pose(0.0, 0.0, 1.0, 1.0)
	_expect(rig.head.transform.is_equal_approx(full_sip), "A full sip keeps the mouth planted")
	rig.pose(0.0, 1.0, 1.0, 0.0)
	var flying_head: Transform3D = rig.head.transform
	rig.pose(0.0, 0.0, 0.0, 0.0)
	_expect(rig.head.transform.is_equal_approx(flying_head), "Flight suppresses the sip")
	var support := PackedVector2Array()
	var soles_ok := true
	for side: float in [-1.0, 1.0]:
		for leg in 3:
			for hand: float in [-1.0, 1.0]:
				for mode in [0, 2]:
					var path := LEGS._claw_path(side, leg, mode, hand)
					var tip := path[path.size() - 1]
					soles_ok = soles_ok and absf(tip.y + HOVER.STAND) < 0.00001
					if mode == 0:
						support.append(Vector2(tip.x, tip.z))
	var footprint := Geometry2D.convex_hull(support)
	_expect(soles_ok and Geometry2D.is_point_in_polygon(Vector2.ZERO, footprint),
		"Six planted tarsi surround the thorax on the same plane in rest and sip")


func _pose_checks(rig: HOVER) -> void:
	var finite := true
	for phase: float in [0.0, PI * 0.5, PI, PI * 1.5]:
		for air: float in [0.0, 0.25, 1.0]:
			for sip: float in [0.0, 0.5, 1.0]:
				for glance: float in [-1.0, 0.0, 1.0]:
					rig.pose(phase, air, sip, glance)
					finite = finite and _finite_frame(rig.head.transform)
					for wing: MeshInstance3D in rig.wings._wings:
						finite = finite and _finite_frame(wing.transform)
	_expect(finite, "All flight, sip and glance combinations remain finite")
	rig.pose(0.0, 0.0, 0.0, 0.0)
	var head_rest: Transform3D = rig.head.transform
	var left_rest: Transform3D = rig.wings._wings[0].transform
	var right_rest: Transform3D = rig.wings._wings[1].transform
	var legs_rest: Vector4 = rig.legs._motion
	var safe := true
	for bad: float in [NAN, INF, -INF]:
		rig.pose(bad, bad, bad, bad)
		safe = safe and rig.head.transform.is_equal_approx(head_rest)
		safe = safe and rig.wings._wings[0].transform.is_equal_approx(left_rest)
		safe = safe and rig.wings._wings[1].transform.is_equal_approx(right_rest)
		safe = safe and rig.legs._motion.is_equal_approx(legs_rest)
	_expect(safe, "Non-finite inputs return to the settled pose")
	rig.pose(0.0, -3.0, 7.0, 4.0)
	var clamped: Transform3D = rig.head.transform
	rig.pose(0.0, 0.0, 1.0, 1.0)
	_expect(rig.head.transform.is_equal_approx(clamped), "Out-of-range pose inputs clamp")


func _run() -> void:
	var rig := HOVER.new()
	root.add_child(rig)
	rig.setup()
	var other := HOVER.new()
	root.add_child(other)
	other.setup()
	var body := rig.get_node("Honey") as MeshInstance3D
	var other_body := other.get_node("Honey") as MeshInstance3D
	var mat := body.mesh.surface_get_material(0) as ShaderMaterial
	_expect(body.mesh == other_body.mesh and rig.head.mesh == other.head.mesh,
		"Body and head geometry is shared")
	_expect(mat != null and mat == rig.head.mesh.surface_get_material(0), "One shared body finish")
	var wing_mat := rig.wings._wings[0].material_override as ShaderMaterial
	_expect(wing_mat != null and wing_mat == rig.wings._wings[1].material_override
		and wing_mat == other.wings._wings[0].material_override, "One shared membrane finish")
	_expect(wing_mat != null and wing_mat.shader.code.contains("ALPHA")
		and wing_mat.shader.code.contains("depth_draw_never"), "Membranes blend without writing depth")
	var before: Transform3D = other.head.transform
	var count := rig.get_child_count()
	rig.setup()
	rig.pose(1.2, 0.8, 0.4, -0.9)
	_expect(rig.get_child_count() == count and other.head.transform.is_equal_approx(before),
		"Setup is idempotent and each visitor has its own pose")
	_mesh_checks(rig)
	_face_checks(rig)
	_pose_checks(rig)
	other.free()
	rig.free()
	print("HOVERFLY ", checks, " checks, ", faults, " failures")
	quit(1 if faults else 0)
