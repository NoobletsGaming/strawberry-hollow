extends "res://tests/sandboxed_test.gd"
## Check the Rainwater woodland’s roots, clearances and instance budget.

const THICKET := preload("res://features/hollow/glen/land/rain_thicket.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const WOOD := preload("res://features/hollow/glen/land/rain_wood_growth.gd")

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + message)

## Conservative range-only estimate. Frustum culling can only reduce it.
func _range_cost(thicket: THICKET, eye: Vector3, costs: Array[int]) -> int:
	var total := 0
	for draw: MultiMeshInstance3D in thicket._batches:
		var box := draw.multimesh.get_aabb()
		var q := Vector3(clampf(eye.x,box.position.x,box.end.x),
			clampf(eye.y,box.position.y,box.end.y),clampf(eye.z,box.position.z,box.end.z))
		if q.distance_to(eye) <= THICKET.DRAW_RANGE+2.0:
			var key := str(draw.name).get_slice("_",3).to_int()
			if key >= 0 and key < costs.size():
				total += costs[key]*draw.multimesh.instance_count
	return total

func _run() -> void:
	var thicket := THICKET.new()
	root.add_child(thicket)
	thicket.set_season(2)
	thicket.setup()
	_check(not thicket.is_processing() and not thicket.is_physics_processing(), "No per-frame script work")
	_check(thicket.find_children("*","CollisionObject3D",true,false).is_empty(), "Decoration has no collision")
	_check(THICKET._meshes.size() == 8, "Four habits have two detail levels")
	var costs: Array[int] = []
	for i in THICKET._meshes.size():
		var mesh: ArrayMesh = THICKET._meshes[i]
		var arrays := mesh.surface_get_arrays(0)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		costs.append(int(float(indices.size())/3.0))
		var valid := true
		var extent := 0.0
		for p: Vector3 in vertices:
			valid = valid and p.is_finite()
			extent = maxf(extent,Vector2(p.x,p.z).length())
		_check(valid and extent <= float(THICKET.REACH[i%THICKET.LOW_DETAIL]), "Plant geometry fits its clearance radius")
		_check(mesh.get_aabb().size.y > 0.35 and mesh.get_aabb().size.y < 1.25, "Plant height is appropriate to the bank")
		_check(not indices.is_empty() and indices.size()%3 == 0, "Plant triangles are indexed")
	var counts: Array[int] = [0,0,0,0]
	var total := 0
	for item: Dictionary in thicket.frames():
		var p: Vector2 = item.point
		var frame: Transform3D = item.frame
		var radius: float = item.radius
		var kind: int = item.kind
		var proto: int = item.prototype
		counts[kind] += 1
		total += costs[proto]
		_check(THICKET.clear(p,radius), "Whole plant clears water, the walk and the view")
		_check(THICKET.water_gap(p) >= 1.30+radius and MAP.trail_distance(p) >= 1.17+radius,
			"No leaf reaches the water or trail")
		_check(absf(frame.origin.y-(THICKET.ground_y(p)-0.035)) < 0.001 and frame.basis.determinant() > 0.0,
			"Roots sit on the bank")
	# On the exposed eastern ridge the actual grid vertex has an exact height.
	var corner := Vector2(119.0,-69.0+62.0*22.0/43.0)
	_check(absf(THICKET.ground_y(corner)-WOOD.ridge_height(corner)) < 0.0001,
		"Ridge sampling agrees at a rendered vertex")
	_check(counts[0] > 5 and counts[1] > 3 and counts[2] > 2 and counts[3] > 2,
		"Both fern habits and both flower colours occur")
	_check(total == thicket.triangles() and total <= THICKET.MAX_TRIANGLES, "Total instance budget")
	_check(thicket._batches.size() <= 80, "Plants share spatial MultiMesh batches")
	for draw: MultiMeshInstance3D in thicket._batches:
		_check(draw.visibility_range_end == THICKET.DRAW_RANGE and
			draw.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Range-cull each sector")
	_check(thicket._material.get_shader_parameter("season_tint") != null, "Season can be set before setup")
	thicket.set_season(99)
	_check(thicket._season == 3, "Season is bounded")
	var children := thicket.get_child_count()
	thicket.setup()
	_check(thicket.get_child_count() == children, "Setup is idempotent")
	var other := THICKET.new()
	other.setup()
	_check(other.frames() == thicket.frames(), "Placements are repeatable")
	other.free()
	var estimates: Array[int] = []
	for eye: Vector3 in [Vector3(106,9.8,-32),Vector3(106,9.8,-41),Vector3(111,11,-37.5)]:
		estimates.append(_range_cost(thicket,eye,costs))
	thicket.free()
	print("Rain thicket checks ",checks," failures ",failures," habits ",counts,
		" prototype triangles ",costs," total ",total," range-only estimates ",estimates)
	quit(1 if failures else 0)
