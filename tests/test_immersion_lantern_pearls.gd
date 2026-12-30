extends "res://tests/sandboxed_test.gd"
## Wetness grows attached beads; all optics stay local to their batch.

const PEARLS := preload("res://features/hollow/immersion/lantern/pearls.gd")

var _checks := 0
var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)

func _run() -> void:
	var a := PEARLS.new()
	var b := PEARLS.new()
	root.add_child(a)
	root.add_child(b)
	a.setup(19)
	a.setup(19)
	b.setup(19)
	var view_a := a.get_node("DewBeads") as MultiMeshInstance3D
	var view_b := b.get_node("DewBeads") as MultiMeshInstance3D
	_expect(a.get_child_count() == 1 and b.get_child_count() == 1, "one draw per leafbed")
	_expect(view_a.multimesh.mesh == view_b.multimesh.mesh, "shared bead geometry")
	_expect(view_a.material_override == view_b.material_override, "shared optics material")
	var mesh := view_a.multimesh.mesh as ArrayMesh
	if mesh != null:
		var arrays := mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		_expect(float(indices.size())/3.0*PEARLS.COUNT < 2400.0, "three-bead triangle budget")
		var finite := true
		var winding := true
		for i in points.size():
			finite = finite and points[i].is_finite() and normals[i].is_finite()
		for i in range(0, indices.size(), 3):
			var x := indices[i]
			var y := indices[i + 1]
			var z := indices[i + 2]
			var cross := (points[y] - points[x]).cross(points[z] - points[x])
			winding = winding and cross.dot(normals[x] + normals[y] + normals[z]) <= 0.00000001
		_expect(finite and winding, "finite clockwise surface")
		_expect(is_equal_approx(mesh.get_aabb().end.y, 0.06) and mesh.get_aabb().position.y < -2.30,
			"neck touches above the origin and bulb hangs below")
	else:
		_expect(false, "bead mesh exists")
	var sites := PackedVector3Array([Vector3(-0.1, 0.5, -0.3), Vector3(-0.4, 0.6, 0.1), Vector3(0.4, 0.65, 0.1)])
	a.pose(0.0, sites, 0.0, 1.0)
	_expect(not view_a.visible and a.centers().is_empty(), "dry leaf has no beads")
	a.pose(1.0, sites, 0.2, 0.4)
	_expect(view_a.multimesh.visible_instance_count == 2, "wetness grows beads at different thresholds")
	a.pose(2.0, sites, 1.0, 0.7)
	b.pose(2.0, sites, 1.0, 0.7)
	var centres: PackedVector3Array = a.centers()
	_expect(centres.size() == 3 and centres == b.centers(), "same seed gives the same full beads")
	if centres.size() == 3:
		# MultiMesh readback requires a real renderer. Verify geometric
		# contacts in both modes, plus uploaded matrices and data on GPU.
		var gpu := DisplayServer.get_name()!="headless"
		for i in 3:
			var drop := centres[i] - sites[i]
			_expect(absf(drop.x)<.0001 and absf(drop.z)<.0001 and drop.y<-.025 and drop.y>-.068,
					"the bulb hangs below the underside contact")
			if not gpu: continue
			var tr: Transform3D = view_a.multimesh.get_instance_transform(i)
			_expect(tr.origin.is_equal_approx(sites[i]), "neck meets its supplied underside site")
			_expect(centres[i].is_equal_approx(sites[i] + Vector3.UP*PEARLS.BULB_Y*tr.basis.y.length()),
				"reported centre matches the hanging bulb")
			_expect(tr.basis.x.length() >= 0.022 and tr.basis.x.length() <= 0.05, "bead radius range")
		var external := a.centers()
		external[0] = Vector3.ZERO
		_expect(a.centers()[0] != Vector3.ZERO, "centres are returned by value")
		a.pose(2.0, sites, 1.0, 0.0, centres[0], 1.0)
		if gpu:
			var near_data := view_a.multimesh.get_instance_custom_data(0)
			var other_data := view_b.multimesh.get_instance_custom_data(0)
			_expect(near_data.a > 0.9 and other_data.a == 0.0, "visitor reflection is local")
	var broken := PackedVector3Array([Vector3.INF, sites[1], Vector3(NAN, 0, 0)])
	a.pose(NAN, broken, 1.0, INF, Vector3.INF, NAN)
	_expect(a.centers().size() == 1 and view_a.multimesh.visible_instance_count == 1,
		"invalid sites are skipped without leaving holes")
	a.pose(0.0, sites, NAN, 1.0)
	_expect(not view_a.visible and a.centers().is_empty(), "invalid wetness clears the batch")
	a.setup(20)
	_expect(a.centers().is_empty() and not view_a.visible, "reseeding clears old contacts")
	a.free()
	b.free()
	print("test_immersion_pearls: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
