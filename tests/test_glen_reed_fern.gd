extends "res://tests/sandboxed_test.gd"
## The close bank fans stay rooted and leave the ferry and approaches clear.

const FERN := preload("res://features/hollow/glen/land/reed_fern.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + message)

func _run() -> void:
	var bank := FERN.new()
	root.add_child(bank)
	bank.set_season(2)
	bank.setup()
	_check(not bank.is_processing() and not bank.is_physics_processing(), "No frame processing")
	_check(bank.find_children("*","CollisionObject3D",true,false).is_empty(), "No collision")
	_check(FERN._meshes.size() == 3, "Two frond habits and a berry habit")
	var costs: Array[int] = []
	for mesh: ArrayMesh in FERN._meshes:
		var arrays := mesh.surface_get_arrays(0)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		costs.append(int(float(indices.size())/3.0))
		var valid := true
		for p: Vector3 in vertices:
			valid = valid and p.is_finite() and Vector2(p.x,p.z).length() < 0.41
		_check(valid and mesh.get_aabb().size.y < 0.42, "Small, finite sculpted plants")
	var total := 0
	var kinds: Array[int] = [0,0,0]
	var sides: Array[int] = [0,0]
	for frame: Dictionary in bank.frames():
		var p: Vector2 = frame.point
		var radius: float = frame.radius
		var height: float = frame.height
		var pose: Transform3D = frame.frame
		var kind: int = frame.kind
		kinds[kind] += 1
		sides[0 if float(frame.side) < 0.0 else 1] += 1
		total += costs[kind]
		_check(FERN.clear(p,radius,height), "Full footprint clears docks, paths, bridges and views")
		_check(absf(pose.origin.y-(FERN.ground_y(p)-0.012)) < 0.001,
			"Roots follow the dressed bank")
		_check(p.y-radius >= -36.4 and p.y+radius <= -30.6 and pose.origin.is_finite(),
			"Plants remain in the short bank section")
	_check(kinds[0]+kinds[1] >= 4 and kinds[2] >= 1 and sides[0] >= 3,
		"Fern fans and berry buds are present")
	_check(total == bank.triangles() and total > 0 and total <= FERN.LIMIT, "Total triangle budget")
	_check(bank.get_child_count() <= 3, "Three shared draws at most")
	for draw: MultiMeshInstance3D in bank.get_children():
		_check(draw.visibility_range_end == 15.0 and
			draw.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Near-only visual")
	_check(bank._material.get_shader_parameter(&"season") == 2, "Initial season")
	bank.set_season(99)
	_check(bank._season == 3, "Season is bounded")
	var children := bank.get_child_count()
	bank.setup()
	_check(bank.get_child_count() == children, "Setup is idempotent")
	print("Rain bank fern checks ",checks," failures ",failures," kinds ",kinds,
		" sides ",sides," triangles ",total," prototypes ",costs)
	bank.free()
	quit(1 if failures else 0)
