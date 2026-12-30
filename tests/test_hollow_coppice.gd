extends "res://tests/sandboxed_test.gd"
## Silhouettes viewed from the car, the bedroom and the playing field.
const TREES := preload("res://features/hollow/art/coppice.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok:bool, label:String) -> void:
	if ok:
		print("PASS: ",label)
	else:
		push_error("FAIL: " + label)
		failures += 1

func _run() -> void:
	_check(DisplayServer.get_name()=="headless" and sandbox_problem(
		OS.get_environment(SANDBOX_ENV), OS.get_user_data_dir()).is_empty(),"Private capture")
	if failures:
		quit(1)
		return
	for mode in 3:
		var mesh: ArrayMesh = TREES.new().crown_mesh(mode==1) if mode<2 else TREES.new()._hilltop()
		_check(mesh.get_surface_count()==1, "One batch per crown type")
		var arrays:=mesh.surface_get_arrays(0)
		var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		var good:=points.size()==normals.size()
		for i in points.size():
			good=good and points[i].is_finite() and normals[i].is_finite() and normals[i].length_squared()>.95
		_check(good,"Normalised stems, sprays and leaf tips")
		var empty:=0
		for i in range(0,indices.size(),3):
			var a:=points[indices[i]]
			var b:=points[indices[i+1]]
			var c:=points[indices[i+2]]
			if (a-b).cross(a-c).length_squared()<1e-16:empty+=1
		_check(empty==0,"No collapsed pole triangles")
		var cost:=floori(indices.size()/3.0)
		_check(cost<=(1206 if mode<2 else 290),"No extra primitives for leaf sprays, %d drawn"%cost)
		_check(mesh.get_aabb().size.length()<3.5,"Survey canopy remains compact")
	print("HOLLOW_COPPICE ", "PASS" if failures==0 else "FAIL")
	quit(1 if failures else 0)
