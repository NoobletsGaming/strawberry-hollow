extends RefCounted
## The acorn, folded parcel and its leaf cover use independent local frames.

const FORMS = preload("res://features/hollow/glen/visitors/hazel/forms.gd")
var _f := FORMS.new()
var _ribbon := StandardMaterial3D.new()

func _init() -> void:
	_ribbon.albedo_color = Color("bc667b")
	_ribbon.roughness = 0.48
	_ribbon.cull_mode = BaseMaterial3D.CULL_DISABLED

func ribbon(tint: Color) -> void:
	_ribbon.albedo_color = tint

func _round(value: float, exponent: float) -> float:
	return signf(value) * pow(absf(value), exponent)

func _paper(parent: Node3D) -> void:
	var mat := _f.material(Color("c99b60"), 0.86)
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROWS := 18
	const SIDES := 32
	for i in range(ROWS + 1):
		var phi := PI * float(i) / ROWS
		var h := _round(cos(phi), 0.52)
		var w := pow(maxf(0.0, sin(phi)), 0.52)
		for j in range(SIDES + 1):
			var a := TAU * float(j) / SIDES
			var p := Vector3(0.077 * _round(cos(a), 0.53) * w, 0.036 * h, 0.054 * _round(sin(a), 0.53) * w)
			var n := Vector3(_round(p.x / 0.077, 2.8) / 0.077, _round(p.y / 0.036, 2.8) / 0.036, _round(p.z / 0.054, 2.8) / 0.054).normalized()
			surf.set_normal(n)
			surf.add_vertex(p)
		if i:
			for j in range(SIDES):
				var k := (i - 1) * (SIDES + 1) + j
				for ix: int in [k, k + 1, k + SIDES + 1, k + 1, k + SIDES + 2, k + SIDES + 1]:
					surf.add_index(ix)
	var mesh := MeshInstance3D.new()
	mesh.mesh = surf.commit()
	mesh.material_override = mat
	parent.add_child(mesh)

func _wrap(parent: Node3D, across_x: bool) -> void:
	# The silk lies just above the softly folded paper on both sides.
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 64
	for i in range(SIDES + 1):
		var a := TAU * float(i) / SIDES
		var c := _round(cos(a), 0.52)
		var s := _round(sin(a), 0.52)
		for edge: float in [-1.0, 1.0]:
			var p: Vector3
			var n: Vector3
			if across_x:
				p = Vector3(0.079 * c, 0.038 * s, edge * 0.0075)
				n = Vector3(c / 0.079, s / 0.038, 0.0).normalized()
			else:
				p = Vector3(edge * 0.0075, 0.039 * s, 0.056 * c)
				n = Vector3(0.0, s / 0.039, c / 0.056).normalized()
			surf.set_normal(n)
			surf.add_vertex(p)
		if i:
			var k := (i - 1) * 2
			for ix: int in [k, k + 1, k + 2, k + 1, k + 3, k + 2]:
				surf.add_index(ix)
	var node := MeshInstance3D.new()
	node.mesh = surf.commit()
	node.material_override = _ribbon
	parent.add_child(node)

func make_parcel(parent: Node3D) -> Node3D:
	var root := _f.pivot(parent, Vector3.ZERO)
	_paper(root)
	_wrap(root, true)
	_wrap(root, false)
	var gold := _f.material(Color("e1bb72"), 0.37)
	# Two flattened silk loops and short ends are tied beneath a seed clasp.
	for side: float in [-1.0, 1.0]:
		_f.tube(root, [Vector3(0.0, 0.041, 0.0), Vector3(side * 0.023, 0.053, -0.010), Vector3(side * 0.031, 0.047, 0.003), Vector3(side * 0.013, 0.041, 0.008), Vector3.ZERO + Vector3(0.0, 0.042, 0.0)], [0.003, 0.004, 0.0038, 0.003, 0.0025], _ribbon, 6, 3)
		_f.tube(root, [Vector3(side * 0.004, 0.042, 0.0), Vector3(side * 0.014, 0.041, 0.020), Vector3(side * 0.019, 0.036, 0.036)], [0.0035, 0.0035, 0.002], _ribbon, 6, 3)
	var clasp := _f.oval(root, Vector3(0.0, 0.048, 0.0), Vector3(0.011, 0.006, 0.008), gold)
	clasp.rotation.y = -0.42
	return root

func make_acorn(parent: Node3D) -> Node3D:
	var root := _f.pivot(parent, Vector3.ZERO)
	# Scale the art below the contact frame. The frame remains unscaled for
	# Hazel's two paw landmarks and for callers parking the acorn.
	var model := _f.pivot(root,Vector3.ZERO)
	model.scale=Vector3.ONE*1.35
	_nut(model)
	_cap(model)
	var cap := _f.material(Color("855332"),0.79)
	var scales := _f.material(Color("d3974a"),0.62)
	var rim: Array = []
	var widths: Array = []
	for i in range(17):
		var a := TAU * float(i) / 16.0
		rim.append(Vector3(0.025*cos(a),0.0065,0.025*sin(a)))
		widths.append(0.0023)
	_f.tube(model,rim,widths,scales,8,2)
	_f.tube(model,[Vector3(0.0,0.034,0.0),Vector3(0.003,0.041,-0.002),
		Vector3(0.010,0.047,-0.004)],[0.0045,0.0038,0.0022],cap,8,4)
	return root

func _painted(roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color=Color.WHITE
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.roughness=roughness
	return mat

func _nut_radius(t: float) -> float:
	return 0.023*pow(maxf(0.00001,sin(PI*pow(t,0.72)*0.84)),0.76)

func _nut(parent: Node3D) -> void:
	# A tapered, polished point grows into the rounded nut below the cup.
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROWS := 28
	const SIDES := 36
	for i in range(ROWS+1):
		var t := float(i)/ROWS
		var radius := _nut_radius(t)
		var lo := maxf(0.0,t-0.0005)
		var hi := minf(1.0,t+0.0005)
		var slope := (_nut_radius(hi)-_nut_radius(lo))/(0.073*(hi-lo))
		for j in range(SIDES+1):
			var a := TAU*float(j)/SIDES
			var n := Vector3(cos(a),-slope,sin(a)).normalized()
			var r := radius*(1.0+0.011*sin(9.0*a+1.6*t)*sin(PI*t))
			var tint := Color("aa5023").lerp(Color("e39745"),
				clampf(0.52+0.14*cos(a-0.65)+0.06*sin(9.0*a+1.6*t),0.0,1.0))
			tint=tint.lerp(Color("f0b468"),0.52*(1.0-smoothstep(0.0,0.24,t)))
			surf.set_normal(n)
			surf.set_color(tint)
			surf.add_vertex(Vector3(r*cos(a),-0.047+0.073*t,r*sin(a)))
		if i:
			for j in range(SIDES):
				var k := (i-1)*(SIDES+1)+j
				for ix: int in [k,k+1,k+SIDES+1,k+1,k+SIDES+2,k+SIDES+1]:
					surf.add_index(ix)
	var node := MeshInstance3D.new()
	node.mesh=surf.commit()
	node.material_override=_painted(0.30)
	parent.add_child(node)

func _cap_point(t: float, a: float) -> Vector3:
	var ridge := (0.5+0.5*cos(10.0*a+5.0*PI*t))*(0.5+0.5*cos(10.0*a-5.0*PI*t))
	var r := 0.026*sin(PI*0.5*t)+0.0010*ridge*sin(PI*t)
	return Vector3(r*cos(a),0.006+0.029*cos(PI*0.5*t)+0.0006*ridge*sin(PI*t),r*sin(a))

func _cap(parent: Node3D) -> void:
	# The staggered scales are embossed into one continuous cap surface.
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROWS := 22
	const SIDES := 60
	for i in range(ROWS+1):
		var t := float(i)/ROWS
		for j in range(SIDES+1):
			var a := TAU*float(j)/SIDES
			var da := _cap_point(t,a+0.001)-_cap_point(t,a-0.001)
			var dt := _cap_point(minf(1.0,t+0.001),a)-_cap_point(maxf(0.0,t-0.001),a)
			var n := da.cross(dt).normalized() if i>0 else Vector3.UP
			var ridge := (0.5+0.5*cos(10.0*a+5.0*PI*t))*(0.5+0.5*cos(10.0*a-5.0*PI*t))
			surf.set_normal(n)
			surf.set_color(Color("735033").lerp(Color("c4914c"),0.20+0.58*ridge+0.12*(1.0-t)))
			surf.add_vertex(_cap_point(t,a))
		if i:
			for j in range(SIDES):
				var k := (i-1)*(SIDES+1)+j
				for ix: int in [k,k+SIDES+1,k+1,k+1,k+SIDES+1,k+SIDES+2]:
					surf.add_index(ix)
	var node := MeshInstance3D.new()
	node.mesh=surf.commit()
	node.material_override=_painted(0.76)
	parent.add_child(node)

func make_cache(parent: Node3D) -> Dictionary:
	var root := _f.pivot(parent, Vector3.ZERO)
	_soil(root)
	var vein := _f.material(Color("b4a553"),0.73)
	var fine := _f.material(Color("a3a052"),0.79)
	var flap := _f.pivot(root,Vector3(0.0,0.006,-0.100))
	_leaf_cover(flap,_painted(0.76))
	# The petiole and the raised midrib bend together with the leaf.
	_f.tube(flap,[Vector3(-0.006,0.001,-0.026),_leaf_point(0.0,0.0),
		_leaf_point(0.32,0.0)+Vector3.UP*0.0014,_leaf_point(0.68,0.0)+Vector3.UP*0.0014,
		_leaf_point(1.0,0.0)],[0.0030,0.0028,0.0021,0.0016,0.0005],vein,7,5)
	for side: float in [-1.0,1.0]:
		for j in range(5):
			var t := 0.12+float(j)*0.145
			var bend := 0.025 if side<0.0 else 0.012
			_f.tube(flap,[_leaf_point(t,0.0)+Vector3.UP*0.0012,
				_leaf_point(t+0.055,side*0.44)+Vector3.UP*0.0011,
				_leaf_point(t+0.115+bend,side*0.86)+Vector3.UP*0.0007],
				[0.00135,0.00095,0.00038],fine,6,3)
	return {"root": root, "flap": flap}

func _soil_point(r: float, a: float) -> Vector3:
	var edge := 1.0+0.095*sin(3.0*a+0.5)+0.065*sin(5.0*a+1.4)+0.040*sin(9.0*a)
	var x := 0.123*r*edge*cos(a)
	var z := 0.129*r*edge*sin(a)
	var grain := 0.0022*sin(56.0*x+2.0)*cos(63.0*z+1.0)+0.0015*sin(91.0*x-39.0*z)
	var y := lerpf(0.008+grain,-0.018,smoothstep(0.52,1.0,r))
	return Vector3(x,y,z)

func _soil(parent: Node3D) -> void:
	# Sink the irregular perimeter into the ground instead of sitting a disc
	# on top of it. Small colour and height changes describe loose earth.
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	const RINGS := 9
	const SIDES := 48
	surf.set_normal(Vector3.UP)
	surf.set_color(Color("89613f"))
	surf.add_vertex(_soil_point(0.0,0.0))
	for i in range(1,RINGS+1):
		var r := float(i)/RINGS
		var start := 1+(i-1)*SIDES
		for j in range(SIDES):
			var a := TAU*float(j)/SIDES
			var da := _soil_point(r,a+0.001)-_soil_point(r,a-0.001)
			var dr := _soil_point(minf(1.0,r+0.001),a)-_soil_point(maxf(0.0,r-0.001),a)
			var p := _soil_point(r,a)
			var m := clampf(0.48+0.19*sin(59.0*p.x+21.0*p.z)+0.13*cos(83.0*p.z-37.0*p.x),0.0,1.0)
			surf.set_normal(da.cross(dr).normalized())
			surf.set_color(Color("705035").lerp(Color("a1774e"),m*(1.0-0.22*r)))
			surf.add_vertex(p)
		for j in range(SIDES):
			var next := (j+1)%SIDES
			if i==1:
				for ix: int in [0,start+j,start+next]:
					surf.add_index(ix)
			else:
				var prev := start-SIDES
				for ix: int in [prev+j,start+j,start+next,prev+j,start+next,prev+next]:
					surf.add_index(ix)
	var node := MeshInstance3D.new()
	node.mesh=surf.commit()
	node.material_override=_painted(0.97)
	parent.add_child(node)

func _leaf_point(t: float, u: float) -> Vector3:
	var fullness := pow(maxf(0.0,sin(PI*t)),0.67)
	var lobes := 0.90+0.080*sin(TAU*(3.05*t-0.18))+0.025*sin(TAU*(6.2*t+0.12))
	var mid := 0.008*sin(PI*t)*sin(2.4*t+0.5)
	var x := mid+u*0.091*fullness*lobes*(1.05-0.13*t)*(1.0+0.07*u*sin(PI*t))
	var y := 0.002+0.078*fullness*(1.0-0.95*pow(absf(u),1.55))
	y+=0.005*u*fullness*sin(5.0*t)
	return Vector3(x,y,0.200*t)

func _leaf_cover(parent: Node3D, mat: Material) -> void:
	# A cupped, uneven lamina with a thin underside and a warm, light-catching hem.
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROWS := 32
	const COLS := 20
	const STRIDE := COLS+1
	const LAYER := (ROWS+1)*STRIDE
	for layer in range(2):
		for i in range(ROWS+1):
			var t := float(i)/ROWS
			for j in range(COLS+1):
				var u := 2.0*float(j)/COLS-1.0
				var along := _leaf_point(minf(1.0,t+0.001),u)-_leaf_point(maxf(0.0,t-0.001),u)
				var across := _leaf_point(t,minf(1.0,u+0.001))-_leaf_point(t,maxf(-1.0,u-0.001))
				var n := along.cross(across).normalized()
				if n.length_squared()<0.1:
					n=Vector3.UP
				var p := _leaf_point(t,u)
				var wash := clampf(0.46+0.16*sin(11.0*t+4.0*u)+0.10*cos(17.0*t-8.0*u),0.0,1.0)
				var col := Color("57723c").lerp(Color("93a44e"),wash)
				col=col.lerp(Color("c6a653"),0.48*smoothstep(0.76,1.0,absf(u))+0.13*smoothstep(0.76,1.0,t))
				if layer==1:
					p.y-=0.0014
					n=-n
					col=col.lerp(Color("82904b"),0.40)
				surf.set_normal(n)
				surf.set_color(col)
				surf.add_vertex(p)
			if i:
				for j in range(COLS):
					var k := layer*LAYER+(i-1)*STRIDE+j
					var face := [k,k+1,k+STRIDE,k+1,k+STRIDE+1,k+STRIDE]
					if layer==1:
						face.reverse()
					for ix: int in face:
						surf.add_index(ix)
	for side in [0,COLS]:
		for i in range(ROWS):
			var k: int = i*STRIDE+side
			var face := [k,k+STRIDE,k+LAYER,k+STRIDE,k+STRIDE+LAYER,k+LAYER]
			if side==0:
				face.reverse()
			for ix: int in face:
				surf.add_index(ix)
	var node := MeshInstance3D.new()
	node.mesh=surf.commit()
	node.material_override=mat
	parent.add_child(node)
