extends "res://tests/sandboxed_test.gd"
## The rim is tucked into the adult's actual mesh at every aperture.
## A glossy eye does not move, stretch a glint or inherit another bird's blink.

const WREN := preload("res://features/hollow/immersion/wren/wren.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)


func _patch(bird: Node3D, socket: Node3D) -> PackedVector3Array:
	# Retain only potentially facing triangles in the region of the eye,
	# discarding fibres and the far side of the head.
	var local := (Transform3D(Basis.IDENTITY, WREN.HEAD_PIVOT) * socket.transform).affine_inverse()
	var arr: Array = bird._skin.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var ids: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var tris := PackedVector3Array()
	for i in range(0,ids.size(),3):
		if colors[ids[i]].a < .8:
			continue
		var a: Vector3 = local * points[ids[i]]
		if a.length_squared() < .17*.17:
			tris.append(a)
			tris.append(local * points[ids[i+1]])
			tris.append(local * points[ids[i+2]])
	return tris


func _height(tris: PackedVector3Array, p: Vector3, side: float) -> float:
	var short := INF
	for i in range(0,tris.size(),3):
		var a := tris[i]
		var ab := tris[i+1]-a
		var ac := tris[i+2]-a
		var cross := ab.y*ac.z-ab.z*ac.y
		if absf(cross) < 1.0e-11:
			continue
		var u := ((p.y-a.y)*ac.z-(p.z-a.z)*ac.y)/cross
		var v := (ab.y*(p.z-a.z)-ab.z*(p.y-a.y))/cross
		if u >= -.00005 and v >= -.00005 and u+v <= 1.00005:
			var h := side*(p.x-a.x-u*ab.x-v*ac.x)
			short = minf(short,h)
	return short


func _eye(bird: Node3D, i: int) -> void:
	var socket: Node3D = bird._eyes[i]
	var side := signf(socket.position.x)
	var tris := _patch(bird,socket)
	var surface: Array = bird._corneas[i].mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var shape: PackedVector2Array = surface[Mesh.ARRAY_TEX_UV]
	var slopes: PackedVector2Array = surface[Mesh.ARRAY_TEX_UV2]
	var ids: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
	_check(tris.size()>90 and pos.size()==273 and shape.size()==pos.size() and slopes.size()==pos.size(),
		"The socket is surrounded by the head at rest and has a matching lid")
	_check(ids.size()==480*3,"The visible surface fits within the old 520-triangle shell")
	var highest := -INF
	var rise := INF
	var out := 1.
	for step in 21:
		var travel := step*.05
		var bent := PackedVector3Array()
		for j in pos.size():
			var end := Vector3(shape[j].x,shape[j].y,pos[j].z*.84375)
			var p := pos[j].lerp(end,travel)
			bent.append(p)
			if j<21 or j>=252 or j%21==0 or j%21==20:
				highest = maxf(highest,_height(tris,p,side))
			elif j==136:
				rise = minf(rise,_height(tris,p,side))
		for j in range(0,ids.size(),3):
			var a := bent[ids[j]]
			var u := bent[ids[j+1]]-a
			var v := bent[ids[j+2]]-a
			out = minf(out,-side*u.cross(v).normalized().x)
	print("LID RIM ",highest," CENTRE ",rise," WINDING ",out)
	_check(highest<-.0001 and rise>.002,"Upper and lower rims stay in the cheek throughout the blink")
	_check(out>0.,"No triangle folds across the eye")


func _run() -> void:
	var bird := WREN.new()
	var other := WREN.new()
	root.add_child(bird)
	root.add_child(other)
	bird.setup(0)
	other.setup(1)
	other.pose(.9,.13,.22,.0,.0,.0,.0,.0,.0)
	for i in 2:
		_eye(bird,i)
	var correct := true
	for step in 41:
		var t := step/40.
		bird.pose(2.,-.32,.14,.2,.0,.0,.0,t,.0)
		var f := smoothstep(.0,.94,t)
		for i in 2:
			correct = correct and bird._eyes[i].scale == Vector3.ONE \
				and bird._eyes[i].visible == (f<1.) and bird._lids[i].visible == (f>=1.) \
				and is_equal_approx(bird._corneas[i].get_instance_shader_parameter(&"closing"),f) \
				and is_equal_approx(bird._skin.get_instance_shader_parameter(&"eye_open"),1.-f) \
				and is_zero_approx(other._corneas[i].get_instance_shader_parameter(&"closing"))
	_check(correct,"The two sides move together and the other bird can keep watching")
	bird.free()
	other.free()
	quit(1 if failures else 0)
