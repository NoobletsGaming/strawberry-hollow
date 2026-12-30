extends "res://tests/sandboxed_test.gd"
## The underside is visible from the path. Verify both poles, the lip and
## the same head flex all the way out to the pollen in a single draw.
const TUFTS := preload("res://features/hollow/immersion/tufts.gd")
const FORM := preload("res://features/hollow/art/forms.gd")


func _closed(form:FORM) -> bool:
	var edges := {}
	for i in range(0,form.triangles.size(),3):
		var a := form.triangles[i]
		var b := form.triangles[i+1]
		var c := form.triangles[i+2]
		var face := (form.vertices[c]-form.vertices[a]).cross(form.vertices[b]-form.vertices[a])
		if face.dot(form.normals[a]+form.normals[b]+form.normals[c]) <= 0.:
			return false
		for edge in [Vector2i(a,b),Vector2i(b,c),Vector2i(c,a)]:
			if edges.has(edge):
				return false
			edges[edge] = true
	for edge:Vector2i in edges:
		if not edges.has(Vector2i(edge.y,edge.x)):
			return false
	for i in form.vertices.size():
		if not form.vertices[i].is_finite() or not is_equal_approx(form.normals[i].length(),1.) \
				or not is_equal_approx(form.coords[i].x,.65):
			return false
	return not edges.is_empty()


func _initialize() -> void:
	var tuft := TUFTS.new()
	var faults := 0
	var heart := FORM.new()
	tuft._heart(heart,Vector3.ZERO,Vector3.UP,Vector3.RIGHT,.10)
	if not _closed(heart):
		faults += 1
	for rays in range(9,12):
		for reach:float in [.82,1.02]:
			var form := FORM.new()
			var limit := tan(PI/float(rays))
			tuft._petal(form,Vector3.RIGHT*.0105,Vector3.RIGHT,Vector3.UP,
				reach*.10,.0255,rays==10,.0105,.96*limit)
			if not _closed(form):
				faults += 1
			for p in form.vertices:
				if absf(p.z) >= p.x*limit:
					faults += 1
	var ribbon := tuft._ribbon()
	var count := ribbon.surface_get_array_index_len(0)
	if ribbon.get_surface_count()!=1 or count >= 75000:
		faults += 1
	tuft.free()
	print("CUPS OF LIGHT indices ",count," failures ",faults)
	quit(int(faults>0))
