extends "res://tests/sandboxed_test.gd"
## Check the new art against the existing boat, walking and camera envelopes.

const LAND := preload("res://features/hollow/glen/land/raft_landings.gd")
const LANE := preload("res://features/hollow/glen/land/raft_lane.gd")
const MAP := LANE.MAP
const REEDS := preload("res://features/hollow/glen/land/reed_bank.gd")

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

func _hull_gap(frame: Transform3D, p: Vector3) -> float:
	var on_water := Vector3(p.x, MAP.water_y(p.z), p.z)
	var local := frame.affine_inverse() * on_water
	return Vector2(maxf(0.0, absf(local.x) - LANE.HALF_WIDTH),
		maxf(0.0, absf(local.z) - LANE.HALF_LENGTH)).length()

func _segment_gap(p: Vector3, a: Vector3, b: Vector3) -> float:
	var d := b - a
	var t := clampf((p - a).dot(d) / maxf(d.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + d * t)

func _run() -> void:
	var land := LAND.new()
	root.add_child(land)
	land.set_season(2)
	land.setup()
	land.setup()
	_check(land.get_child_count() == 4, "Four static batches, built once")
	_check(land.find_children("*", "CollisionObject3D", true, false).is_empty(), "No new collision")
	_check(not land.is_processing() and not land.is_physics_processing(), "No frame work")
	var frames: Array[Transform3D] = []
	var views: Array[Dictionary] = []
	for i in 33:
		var t := float(i) / 32.0
		frames.append(LANE.pose(t))
		views.append(LANE.camera_mark(t))
	for i in 2:
		_check(LAND.approach_pose(i).is_equal_approx(LANE.shore_pose(i)), "Standing frame remains unchanged")
		_check(LAND.focus_pose(i).origin.is_finite() and LAND.mooring_point(i).is_finite(), "Mooring marks are finite")
		var tie := REEDS.tie_point(i)
		_check(LAND.focus_pose(i).origin.distance_to(tie) < 0.04, "Focus sits at the actual binding")
		for j in 25:
			var t := float(j) / 24.0
			for strand in 4:
				var reed := REEDS._reed_at(i, t, (float(strand) - 1.5) * (0.022 + 0.012 * t))
				var xz := _xz(reed)
				_check(reed.y >= REEDS._hero_y(xz, i) + 0.036, "Reed follows the raised cushion")
				_check(reed.y >= MAP.water_y(reed.z) + 0.034, "Reed clears the water")
		var stance := LAND.approach_pose(i)
		var focus := LAND.focus_pose(i)
		var tip := LAND.mooring_point(i)
		_check(stance.origin.is_equal_approx(LANE.shore_pose(i).origin), "stance matches the lane")
		_check(MAP.contains(stance.origin, true, false, false), "stance is on dry bank")
		_check(focus.origin.is_finite() and tip.is_finite(), "finite focus and contact")
		_check(absf(focus.basis.determinant() - 1.0) < 0.001, "rigid focus frame")
		_check(tip.distance_to(LANE.position(float(i))) < 1.8, "mooring is beside its endpoint")
		for frame: Transform3D in frames:
			_check(_hull_gap(frame, tip) > 0.10, "free tip is outside the swept hull")
	_check(not REEDS.lens_near(Vector2(90, -33), 1.0), "Other districts remain untouched")
	var middle: Dictionary = LANE.camera_mark(0.5)
	var lens_a := _xz(middle.eye)
	var lens_b := _xz(middle.aim)
	var lens_q := lens_a.lerp(lens_b, 0.45)
	_check(REEDS.lens_near(lens_q, 0.01), "Local camera corridor is recognized")
	var triangles := 0
	var surfaces := 0
	for child: Node in land.get_children():
		var instance := child as MeshInstance3D
		if not _check_mesh(instance):
			continue
		var mesh := instance.mesh
		for i in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(i)
			var indices: Variant = arrays[Mesh.ARRAY_INDEX]
			triangles += (indices.size() if indices != null and indices.size() > 0 else arrays[Mesh.ARRAY_VERTEX].size()) / 3
			surfaces += 1
		var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for j in range(0, vertices.size(), 13):
			var p := vertices[j]
			_check(p.is_finite(), "Finite geometry")
			if instance.name == "ReedsAndBankPlants" or instance.name == "MossFibreDetail":
				_check(p.x >= 80.999 and p.x <= 85.001 and p.z >= -36.301 and p.z <= -30.999, "Detail stays in the mooring area")
				for i in 2:
					var stance := LANE.shore_pose(i).origin
					_check(Vector2(p.x-stance.x,p.z-stance.z).length() > 0.34, "Plants clear the standing capsule")
				for frame: Transform3D in frames:
					var q := frame.affine_inverse() * Vector3(p.x, p.y, p.z)
					_check(absf(q.x) > LANE.HALF_WIDTH or absf(q.z) > LANE.HALF_LENGTH, "Plants clear the swept hull")
				for view: Dictionary in views:
					_check(_segment_gap(p,view.eye,view.aim) > 0.12, "Plants clear the camera view")
			for k in 2:
				var z := float(MAP.BRIDGE_Z[k])
				_check(absf(p.x-MAP.stream_x(z)) >= 2.2 or absf(p.z-z) >= float(MAP.BRIDGE_HALF[k]),
					"Art leaves the crossing boards clear")
	var detail := land.get_node("MossFibreDetail") as MeshInstance3D
	_check(is_equal_approx(detail.visibility_range_end, 18.0), "Fine detail has a distance limit")
	_check(surfaces == 4 and triangles < 65000, "Four surfaces under the triangle budget")
	land.set_season(3)
	land.free()
	print("Reed bank checks ", checks, " failures ", failures, " surfaces ", surfaces, " triangles ", triangles)
	quit(1 if failures else 0)

func _check_mesh(instance: MeshInstance3D) -> bool:
	_check(instance != null and instance.mesh != null, "Static mesh")
	if instance == null or instance.mesh == null:
		return false
	_check(instance.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "No additional shadow pass")
	return true
