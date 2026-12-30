extends "res://tests/sandboxed_test.gd"
## Checks the two leaves and their ground marks without mounting the game.

const TURN := preload("res://features/hollow/glen/copselane/turn.gd")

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
	var turn := TURN.new()
	root.add_child(turn)
	turn.pose(2.0, Vector2.ZERO, Vector2.ZERO, 0, -1)
	turn.setup()
	_check(turn.get_child_count() == 3, "Two leaves and one ground batch")
	turn.setup()
	_check(turn.get_child_count() == 3, "Setup is idempotent")
	_check(not turn.is_processing() and not turn.is_physics_processing(), "No frame processing")
	_check(turn.find_children("*", "CollisionObject3D", true, false).is_empty(), "No colliders")
	_check(turn.bed(0).x > 0.0 and turn.bed(1).x < 0.0, "Left from -Z is +X")
	_check(is_equal_approx(turn.bed(0).x, 0.228) and is_equal_approx(turn.bed(1).x, -0.228), "Beds are centred")
	var total := 0
	for side in 2:
		var bed: Vector3 = turn.bed(side)
		var pivot: Vector3 = TURN._pivot(side)
		var centre: Vector3 = TURN._blade(side, 0.0, 0.0)
		_check(absf(bed.y - TURN._ground(Vector2(bed.x, bed.z)) - 0.004) < 0.0001, "Bed touches terrain")
		_check(pivot.distance_to(TURN._blade(side, 0.0, 1.0)) < 0.004, "Hinge rests on rear lobe")
		_check(TURN.tent_weight(side, centre) > 0.99, "The centre tents over the animal")
		_check(TURN.tent_weight(side, pivot) < 0.001, "Rear edge stays pinned")
		var draw := turn.get_child(side) as MeshInstance3D
		_check(draw != null and draw.mesh != null, "Leaf batch exists")
		if draw == null or draw.mesh == null:
			continue
		var arrays := draw.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var weights: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		total += int(indices.size() / 3.0)
		_check(normals.size() == verts.size() and weights.size() == verts.size(), "All vertices have normals and weights")
		for i in verts.size():
			_check(verts[i].is_finite() and normals[i].is_finite(), "Finite leaf vertex and normal")
			_check(weights[i].x >= 0.0 and weights[i].x <= 1.001, "Valid tent weight")
			var rest := verts[i] + pivot
			if weights[i].y < 3.5:
				if rest.z>=0.311:
					_check(weights[i].x < 0.0001, "The full rear edge stays put as the bed fills")
				_check(absf(weights[i].x - TURN.tent_weight(side, rest)) < 0.001, "Vertex and CPU tent weights agree")
			_check(rest.x >= -0.45 and rest.x <= 0.45, "Leaves remain within their two narrow beds")
		for index in indices:
			_check(index >= 0 and index < verts.size(), "Valid triangle index")
		# Compare the actual moving mesh to the hand target in closed, partial,
		# occupied and open poses. The target is on the petiole surface.
		for amount: float in [0.0, 0.45, 1.0]:
			for occupied: float in [0.0, 0.5, 1.0]:
				var lift := Vector2(amount, 0.0) if side == 0 else Vector2(0.0, amount)
				var tent := Vector2(occupied, 0.0) if side == 0 else Vector2(0.0, occupied)
				turn.pose(1.0, lift, tent, 2, side)
				var hand: Vector3 = turn.grip(side)
				var nearest := INF
				for i in verts.size():
					if weights[i].y < 2.5:
						continue
					var local := verts[i]
					local.y += TURN.TENT_HEIGHT * occupied * weights[i].x
					nearest = minf(nearest, (draw.transform * local).distance_to(hand))
				_check(nearest < 0.018, "Hand follows the real petiole")
				_check((draw.transform * Vector3.ZERO).distance_to(pivot) < 0.0001, "Hinge remains fixed")
		turn.pose(0.0, Vector2.ZERO, Vector2.ZERO, 0, -1)
		var closed: Vector3 = turn.grip(side)
		var open_lift := Vector2.RIGHT if side == 0 else Vector2.DOWN
		turn.pose(0.0, open_lift, Vector2.ZERO, 0, -1)
		var opened: Vector3 = turn.grip(side)
		_check(opened.y > closed.y + 0.35, "Lifting visibly raises the handle")
		_check(opened.z > closed.z + 0.07, "The handle arcs toward the hinge")
		var away := 1.0 if side==0 else -1.0
		var last := opened
		for n in 11:
			var free := n/10.
			turn.pose(.0,open_lift,Vector2.ZERO,0,-1,open_lift*free)
			var current := turn.grip(side)
			_check(current.distance_to(last)<.04 and (current.x-last.x)*away>=-.0001, "No jump on release")
			_check(draw.transform.origin.distance_to(pivot)<.0001, "Side roll keeps the heel on the ground")
			_check(current.distance_to(draw.transform*(TURN._stem(side, TURN.GRIP_T)-pivot+Vector3.UP*.008))<.0001,
				"Visible stem position matches the roll")
			last = current
		_check((last.x-opened.x)*away>.25,"The released leaf springs clear of the scarf")
		turn.pose(0.0, Vector2.ZERO, Vector2.ZERO, 0, -1)
	var ground := turn.get_child(2) as MeshInstance3D
	_check(ground != null and ground.mesh != null, "Ground details are batched")
	if ground != null and ground.mesh != null:
		var floor_arrays := ground.mesh.surface_get_arrays(0)
		var floor_verts: PackedVector3Array = floor_arrays[Mesh.ARRAY_VERTEX]
		var floor_indices: PackedInt32Array = floor_arrays[Mesh.ARRAY_INDEX]
		total += int(floor_indices.size() / 3.0)
		for p in floor_verts:
			var clearance := p.y - TURN._ground(Vector2(p.x, p.z))
			_check(p.is_finite() and clearance >= -0.013 and clearance <= 0.025, "Marks sit on the terrain")
	_check(total >= 12000 and total <= 23000, "The whole scene stays within its triangle budget")
	_check(TURN.trail_point(0.0).distance_to(Vector2(1.1, -3.45)) < 0.0001, "Trail starts at the oak walk")
	_check(TURN.trail_point(1.0).distance_to(Vector2(0.0, -0.55)) < 0.0001, "Trail reaches the stems")
	turn.pose(NAN, Vector2(INF, -1.0), Vector2(2.0, NAN), 99, 42)
	_check(turn.grip(0).is_finite() and turn.grip(1).is_finite(), "Malformed pose inputs remain finite")
	print("Maple turn: ", checks, " checks, ", failures, " failures, ", total, " triangles")
	turn.queue_free()
	quit(1 if failures else 0)
