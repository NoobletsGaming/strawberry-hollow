extends RefCounted
## Millimetres in the unprinted margin of the middle panel. The pen follows
## this same continuous list of strokes as Mum draws them at the table.
const PRINT := preload("res://features/hollow/bank/ink.gdshader")
var points: Array[Vector4] = []
var width := PackedFloat32Array()

func _stroke(path: Array, size: float) -> void:
	var start: Vector2 = path[0]
	for i in range(1,path.size()):
		var a: Vector2 = path[maxi(0,i-2)]
		var b: Vector2 = path[i-1]
		var c: Vector2 = path[i]
		var d: Vector2 = path[mini(path.size()-1,i+1)]
		var steps := clampi(ceili(b.distance_to(c)/2.21),1,10)
		for k in steps:
			var v := (k+1.)/steps
			var end := b.lerp(c,v).lerp(b.cubic_interpolate(c,a,d,v),.71)
			_tap(start,end,size)
			start = end

func _tap(start: Vector2, end: Vector2, size: float) -> void:
	points.append(Vector4(start.x,start.y,end.x,end.y)*.001)
	width.append(size*.0005)

func _house() -> void:
	_stroke([Vector2(7.6,68.7),Vector2(12.87,64.04),Vector2(18.7,58.93),Vector2(22.1,56.32),
		Vector2(24.85,58.65),Vector2(30.08,63.67),Vector2(36.75,69.89)],1.61)
	_stroke([Vector2(12.27,65.6),Vector2(12.42,73.18),Vector2(12.21,85.44)],1.56)
	_stroke([Vector2(11.27,85.59),Vector2(18.44,85.28),Vector2(25.14,85.86),Vector2(32.06,85.68)],1.45)
	_stroke([Vector2(31.68,85.3),Vector2(31.4,75.03),Vector2(31.61,65.82)],1.38)
	_stroke([Vector2(28.3,61.0),Vector2(28.38,57.4),Vector2(32.12,57.29),Vector2(32.02,65.11)],1.19)
	_stroke([Vector2(15.78,84.89),Vector2(15.51,76.22),Vector2(16.89,74.8),
		Vector2(21.23,74.92),Vector2(21.72,80.27),Vector2(21.67,85.43)],1.17)
	_stroke([Vector2(19.49,80.),Vector2(19.68,80.23)],1.23)
	_stroke([Vector2(24.26,76.77),Vector2(24.28,71.86),Vector2(28.75,71.79),
		Vector2(28.67,76.22),Vector2(23.93,76.63)],1.1)
	_stroke([Vector2(26.52,72.),Vector2(26.51,76.44)],.73)
	_stroke([Vector2(24.4,74.1),Vector2(28.77,74.03)],.73)
	_stroke([Vector2(8.46,86.27),Vector2(13.92,86.08),Vector2(25.44,85.7),Vector2(35.57,85.35)],.86)

func _clock() -> void:
	const CENTRE := Vector2(66,75.8)
	var last := Vector2.ZERO
	for i in 43:
		var a := (float(i)/41.)*TAU-1.798
		var radius := Vector2(12.9,12.39)+Vector2(.214*sin(5.*a+.18),.24*cos(4.*a))
		var next := CENTRE+Vector2.from_angle(a)*radius
		if i: _tap(last,next,1.49)
		last = next
	for i in [3,6,9]:
		var radial := Vector2.from_angle(i*TAU/12.-PI*.5)
		_tap(CENTRE+9.09*radial,CENTRE+10.34*radial,.98)
	_stroke([Vector2(65.77,65.62),Vector2(66.04,70.37),Vector2(66.08,76.05)],1.44)
	_stroke([Vector2(66.09,75.96),Vector2(68.53,77.45),Vector2(72.45,79.16)],1.76)
	_tap(CENTRE,CENTRE+Vector2(.15,.15),2.63)

func build(panel: Node3D, ink: Color) -> ShaderMaterial:
	_house()
	_clock()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in points.size():
		var a := Vector2(points[i].x,points[i].y)
		var b := Vector2(points[i].z,points[i].w)
		var dir := a.direction_to(b)
		var across := dir.orthogonal()
		var around := PackedVector2Array()
		for j in 8:
			var angle := (float(j)/7.-.5)*PI
			around.append(b+width[i]*(.96+.153*sin(i*.376))*(dir*cos(angle)+across*sin(angle)))
		for j in 8:
			var angle := (float(j)/7.-.5)*PI
			around.append(a-width[i]*(.96+.153*sin((i-1)*.376))*(dir*cos(angle)+across*sin(angle)))
		var weight := .5+.48*sin(i*.313)
		st.set_color(Color(weight,.0,.0))
		for k in 16:
			for pt: Vector2 in [(a+b)*.5,around[k],around[(k+1)%16]]:
				st.set_uv(Vector2((pt-a).dot(across)/width[i],float(i)/points.size()))
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(pt.x,.00228,pt.y))
	var mark := MeshInstance3D.new()
	mark.name = "BackAtFour"
	mark.mesh = st.commit()
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := ShaderMaterial.new()
	paint.shader = PRINT
	paint.set_shader_parameter(&"teal",ink)
	mark.material_override = paint
	panel.add_child(mark)
	return paint
