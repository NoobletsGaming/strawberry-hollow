extends "res://tests/sandboxed_test.gd"
## Check the procedural moss without a renderer. The live pass still needs
## a view from the path, since these tests cannot judge material appearance.

const WALK:=preload("res://features/hollow/trail/scenery/moss_walk.gd")
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func _check(ok:bool,detail:String)->void:
	if not ok:
		failures+=1
		push_error("FAIL: "+detail)

func _scatter(walk:WALK)->void:
	walk._seeds.seed=320922
	for i in 113:
		var x:=10.1+i*.188
		for j in 51:
			walk._plot(x+walk._seeds.randf_range(-.085,.085),
				29.86+j*.187+walk._seeds.randf_range(-.084,.084))

func _run()->void:
	for kind in 6:
		var mesh:=WALK._model(kind)
		var again:=WALK._model(kind)
		_check(mesh.get_surface_count()==1,"One shared surface per moss type")
		if mesh.get_surface_count()!=1:continue
		var arrays:=mesh.surface_get_arrays(0)
		var repeat:=again.surface_get_arrays(0)
		var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		_check(vertices==repeat[Mesh.ARRAY_VERTEX],"Moss geometry is deterministic")
		_check(vertices.size()==normals.size() and indices.size()%3==0,
			"Moss has a complete indexed surface")
		_check(indices.size()<6000,"Shared moss types stay within the triangle budget")
		var low:=INF
		var high:=-INF
		for i in vertices.size():
			_check(vertices[i].is_finite() and normals[i].is_finite(),"Finite moss geometry")
			_check(absf(normals[i].length()-1.)<.02,"Unit surface normals")
			low=minf(low,vertices[i].y)
			high=maxf(high,vertices[i].y)
		_check(low<0. and high>0. and high<.27,"Rooted plants stay in the intended height range")
		for index in indices:
			_check(index>=0 and index<vertices.size(),"Valid moss triangle index")
	var walk:=WALK.new()
	_scatter(walk)
	var first:Dictionary=walk._sprays.duplicate(true)
	var count:=0
	for key:Vector3i in first:
		for tr:Transform3D in first[key]:
			count+=1
			var p:=Vector2(tr.origin.x,-tr.origin.z)
			_check(absf(tr.origin.y-(WALK.GROUND-.002))<.0001,"Sprays meet the soil datum")
			for clear:Vector3 in WALK.CLEAR:
				_check(p.distance_to(Vector2(clear.x,clear.y))>=clear.z-.001,
					"Sprays respect reserved interaction space")
	_check(count>100 and count<5000,"Scatter remains sparse and bounded")
	walk._sprays.clear()
	_scatter(walk)
	_check(first==walk._sprays,"Moss scatter is repeatable")
	_check(WALK._lane(20.,31.1)<.4 and WALK._lane(20.,33.5)>1.,"The path remains open")
	walk.free()
	print("HOLLOW_MOSS_WALK ","PASS" if failures==0 else "FAIL"," failures=",failures)
	quit(0 if failures==0 else 1)
