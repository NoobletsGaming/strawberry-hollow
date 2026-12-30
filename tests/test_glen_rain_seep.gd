extends "res://tests/sandboxed_test.gd"
## Geometry and visibility checks for the two small damp nests. Run through the
## guarded test runner after copying seep.gd into the game.

const SEEP := preload("res://features/hollow/glen/rain/seep.gd")
const RILL := preload("res://features/hollow/glen/rain/runnels.gd")
const LAND := preload("res://features/hollow/glen/rain/landings.gd")
const STONES := preload("res://features/hollow/glen/rain/shore_stones.gd")
const SHAPE := preload("res://features/hollow/glen/rain/shape.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")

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

func _ground(rill: Node3D, p: Vector2) -> float:
	return maxf(float(rill.call("surface_height", p)),
		MAP.turf_height(SHAPE.PLACE+p)-SHAPE.ORIGIN.y)

func _segment_gap(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))

func _walk_gap(p: Vector2) -> float:
	var gap := INF
	for j in SHAPE.AROUND.size():
		gap = minf(gap, _segment_gap(p, SHAPE.AROUND[j-1], SHAPE.AROUND[j]))
	return gap

func _stone_gap(p: Vector2, stones: Array) -> float:
	var gap := INF
	for entry: Dictionary in stones:
		var size: Vector3 = entry.size
		gap = minf(gap, p.distance_to(_xz(entry.at))-maxf(size.x, size.z)*1.08)
	return gap

func _shape_gap(p: Vector2, side: int) -> float:
	var gap := INF
	for j in 121:
		var t := float(j)/120.0
		gap = minf(gap, p.distance_to(_xz(LAND._shape_curve(side, t)))-LAND._shape_width(side, t))
	return gap

func _triangles(mesh: Mesh) -> int:
	var count := 0
	for j in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(j)
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		var n: int = indices.size() if indices != null and indices.size() > 0 else arrays[Mesh.ARRAY_VERTEX].size()
		count += int(float(n)/3.0)
	return count

func _run() -> void:
	var rill := RILL.new()
	root.add_child(rill)
	rill.setup()
	var land := LAND.new()
	root.add_child(land)
	land.setup(rill)
	var stones := STONES.new()
	root.add_child(stones)
	stones.setup(rill)
	var seep := SEEP.new()
	root.add_child(seep)
	seep.setup(rill, land, stones.sites)
	var nodes := seep.get_child_count()
	seep.setup(rill, land, stones.sites)
	_check(nodes == 6 and seep.get_child_count() == nodes, "Setup is idempotent")
	_check(seep.find_children("*", "CollisionObject3D", true, false).is_empty(), "No new blockers")
	_check(not seep.is_processing() and not seep.is_physics_processing(), "Caller owns time")
	var triangles := 0
	for node: Node in seep.get_children():
		if node is MeshInstance3D:
			triangles += _triangles((node as MeshInstance3D).mesh)
		elif node is MultiMeshInstance3D:
			var multi := (node as MultiMeshInstance3D).multimesh
			triangles += _triangles(multi.mesh)*multi.instance_count
	_check(triangles < 14000, "Both nests and traces stay under 14k triangles")
	for i in 2:
		var side := -1 if i == 0 else 1
		var root_mark: Vector3 = seep.anchor(i)
		var crest := LAND._shape_curve(side, SEEP.CREST_T[i])
		var tip: Vector3 = seep.aim_point(i)
		_check(root_mark.is_finite() and tip.is_finite(), "Finite root and aim")
		_check(absf(_xz(root_mark).distance_to(_xz(crest))-SEEP.OFFSET) < 0.001, "Root is 28 cm from crest")
		_check(absf(root_mark.y-_ground(rill, _xz(root_mark))-SEEP.RISE) < 0.001, "Root sits on the soil crown")
		_check(_stone_gap(_xz(root_mark), stones.sites) > 0.15, "Root clears all shore stones")
		_check(_walk_gap(_xz(root_mark)) > SHAPE.BODY+0.15, "Nest clears the walking loop")
		_check(tip.distance_to(LAND.shape_tip(side, 1.0)) < 0.001, "Aim follows the shaped tip")
		_check(float(rill.surface_height(_xz(tip))) < RILL.water_mark(side, 1.0).y, "Tip meets the pool")
		var nest := seep.get_node("DampNest%d" % i) as MeshInstance3D
		var wet := seep.get_node("WetTrace%d" % i) as MeshInstance3D
		var glints := seep.get_node("MovingDrops%d" % i) as MultiMeshInstance3D
		var seated := true
		var clear := true
		var arrays := nest.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for j in range(0, verts.size(), 7):
			var p := verts[j]
			seated = seated and p.y >= _ground(rill, _xz(p))-0.008
			seated = seated and p.y <= _ground(rill, _xz(p))+0.11
			clear = clear and _shape_gap(_xz(p), side) > -0.003
			clear = clear and _stone_gap(_xz(p), stones.sites) > 0.0
		_check(seated, "Every sampled soil and moss vertex follows the real ground")
		_check(clear, "Nest stays outside the shaped bank and stone silhouettes")
		var track: PackedVector3Array = seep._tracks[i]
		var trace_clear := true
		var trace_grounded := true
		for j in track.size():
			var p := track[j]
			trace_clear = trace_clear and _stone_gap(_xz(p), stones.sites) > 0.018
			trace_clear = trace_clear and _walk_gap(_xz(p)) > SHAPE.BODY+0.03
			trace_grounded = trace_grounded and p.y >= _ground(rill, _xz(p))-0.004
			if j > 0:
				trace_grounded = trace_grounded and p.distance_to(track[j-1]) < 0.065
		# The east bank meets the mound on an incline, the west in a flat
		# hollow. Check the actual drop-by-drop slope after leaving the lip.
		var falling := true
		for j in range(15,track.size()):
			falling = falling and track[j].y<=track[j-1].y+.001
		var contact := _xz(track[-1])
		var ahead := contact.move_toward(_xz(root_mark),.005)
		_check(falling and track[-1].y<=_ground(rill,contact)+.006 and track[-1].y<root_mark.y
				and seep._soil_top(i,ahead)>_ground(rill,ahead)+.001,
			"The current reaches the foot of each mound without climbing uphill")
		_check(trace_clear, "Wet trace clears stones and the walking loop")
		_check(trace_grounded, "Wet trace follows the top, side wall and ground without a jump")
		seep.present(i, false, true, 0.5, 0)
		_check(not nest.visible and not wet.visible and not glints.visible, "Unshaped bank has no nest")
		seep.present(i, true, false, 0.5, 1)
		_check(nest.visible and nest.material_override==seep._soil_mat and not wet.visible and not glints.visible, "Dry shaped nest has no trickle")
		seep.present(i, true, true, 0.7, 2)
		_check(nest.visible and nest.material_override==seep._damp_mat and wet.visible and glints.visible, "Overflow moves the small glints")
		for j in SEEP.GLINT_COUNT:
			var pose := glints.multimesh.get_instance_transform(j)
			_check(pose.origin.is_finite(), "Moving glint has a finite pose")
		seep.present(i, true, true, SEEP.GLINT_SECONDS, 3)
		_check(nest.visible and wet.visible and not glints.visible, "Wet ground settles after 2.5 seconds")
		seep.present(i, true, true, -1.0, 0)
		_check(wet.visible and not glints.visible, "Idle wet ground remains without motion")
	seep.present(0, false, false, -1.0, 0)
	_check((seep.get_node("DampNest1") as MeshInstance3D).visible, "The two sides are independent")
	seep.free()
	stones.free()
	land.free()
	rill.free()
	print("Rain seep checks ", checks, " failures ", failures, " triangles ", triangles)
	quit(1 if failures else 0)
