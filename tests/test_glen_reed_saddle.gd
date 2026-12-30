extends "res://tests/sandboxed_test.gd"
## A passenger stool folds clear of the pots, guide and pennant on either hull.

const SADDLE := preload("res://features/hollow/glen/blooms/reed_saddle.gd")
const HULL := preload("res://features/hollow/glen/blooms/raft_craft.gd")
const FLAG := preload("res://features/hollow/glen/blooms/river_flag.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + detail)

func _run() -> void:
	var seat := SADDLE.new()
	# The mounting side and opening can be set before setup.
	seat.present(2, -1, 0.5)
	root.add_child(seat)
	seat.setup()
	var lash := seat.get_node("SaddleLash") as Node3D
	var pan := lash.get_node("WickerPanHinge") as Node3D
	var foot := lash.get_node("FootHinge") as Node3D
	var pieces: Array[MeshInstance3D] = [
		lash.get_node("Anchors") as MeshInstance3D,
		pan.get_node("QuiltedPetalPan") as MeshInstance3D,
		foot.get_node("LeafBarAndFloat") as MeshInstance3D]
	var vertices: Array[PackedVector3Array] = []
	var triangles := 0
	for piece in pieces:
		var arrays: Array = piece.mesh.surface_get_arrays(0)
		vertices.append(arrays[Mesh.ARRAY_VERTEX])
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		triangles += floori(float(indices.size()) / 3.0)
	_check(triangles < 38000 and triangles > 10000, "Three shared meshes retain the woven detail budget")
	seat.setup()
	_check(seat.get_child_count() == 1, "Setup is idempotent")

	var flag_box: AABB = FLAG._flag().get_aabb().merge(FLAG._mast().get_aabb()).grow(0.022)
	var guide_box: AABB = HULL.perch() * AABB(Vector3(-0.225, -0.02, -0.18), Vector3(0.45, 0.15, 0.32))
	for pots: int in [0, 1, 2]:
		for side: int in [-1, 1]:
			var hull_pots := maxi(1, pots)
			var pennant_box: AABB = FLAG.mount(hull_pots) * flag_box
			for opening: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
				seat.present(pots, side, opening)
				var frames: Array[Transform3D] = [
					lash.transform, lash.transform * pan.transform, lash.transform * foot.transform]
				var bounds := AABB()
				var first := true
				var finite_and_narrow := true
				var pot_clear := true
				for i in pieces.size():
					for v: Vector3 in vertices[i]:
						var p: Vector3 = frames[i] * v
						if not p.is_finite() or absf(p.x) > 0.65 or absf(p.z) > 0.19:
							finite_and_narrow = false
						if first:
							bounds = AABB(p, Vector3.ZERO)
							first = false
						else:
							bounds = bounds.expand(p)
						for j in hull_pots:
							var base: Vector3 = HULL.mount(hull_pots, j).origin - Vector3.UP * 0.165
							var radial := Vector2(p.x - base.x, p.z - base.z).length()
							if p.y >= base.y - 0.002 and p.y <= base.y + 0.192 and radial < 0.179:
								pot_clear = false
				_check(finite_and_narrow, "Folding stays within the narrow hull envelope")
				_check(pot_clear, "The folding seat clears each pottery cylinder")
				_check(not bounds.intersects(pennant_box) and not bounds.intersects(guide_box),
					"The seat clears the pennant and guide perch")
				var hip: Transform3D = seat.seat_pose()
				_check(hip.origin.is_finite() and absf(hip.basis.determinant() - 1.0) < 0.0001,
					"The hip frame is a proper rotation")
				_check(seat.handhold().is_finite(), "The handhold follows the pan")
				var soles: Array[Vector3] = seat.soles()
				_check(soles.size() == 2 and soles[0].is_finite() and soles[1].is_finite(),
					"Both sole contacts follow the foot hinge")
				if opening == 1.0:
					_check(hip.origin.distance_to(Vector3(side * 0.375, 0.307, 0)) < 0.0001
						and (hip.basis * Vector3.BACK).dot(Vector3(side, 0, 0)) > 0.9999,
						"The open seat faces outboard")
					for sole: Vector3 in soles:
						_check(absf(sole.y - 0.07454) < 0.001 and absf(absf(sole.x) - 0.56275) < 0.001,
							"The soles rest on the leaf foot bar")
	var before: Transform3D = seat.seat_pose()
	seat.present(1, 1, NAN)
	_check(seat.seat_pose().origin.x > 0.0 and is_equal_approx(seat.seat_pose().origin.y, before.origin.y),
		"Non-finite opening keeps the last valid opening")
	seat.free()
	if failures == 0:
		print("PASS: Glen passenger saddle geometry, folding and contacts")
	quit(1 if failures else 0)
