extends RefCounted
## Cress's original costume and sculpt, fitted in Grove rest coordinates.
## The native bones remain the only animation rig.

const FORMS = preload("res://features/hollow/glen/visitors/shapes.gd")
const SURFACE = preload("res://features/hollow/glen/visitors/cress/surface.gdshader")
const FACE = preload("res://features/hollow/glen/visitors/cress/face.gdshader")
var _f := FORMS.new()
var _mats: Dictionary = {}
var _face_mat: ShaderMaterial
var _brows: Array[Node3D] = []
var _lips: Array[Node3D] = []

func _mat(base: String, light: String, kind: float) -> ShaderMaterial:
	var key := base + light + str(kind)
	if not _mats.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = SURFACE
		mat.set_shader_parameter("tint", Color(base))
		mat.set_shader_parameter("light_tint", Color(light))
		mat.set_shader_parameter("kind", kind)
		_mats[key] = mat
	return _mats[key]

func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	parent.add_child(node)
	node.position = at
	return node

func _blob(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var node := _f.oval(parent, at, size, Color.WHITE)
	node.material_override = mat
	return node

func _curve(points: Array, t: float) -> Vector3:
	var q := clampf(t,0.0,1.0) * float(points.size()-1)
	var i := mini(int(q),points.size()-2)
	var a: Vector3 = points[i]
	return a.cubic_interpolate(points[i+1],points[maxi(0,i-1)],points[mini(i+2,points.size()-1)],q-float(i))

func _sweep(parent: Node3D, points: Array, widths: Array, depths: Array, mat: Material) -> void:
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	surf.set_material(mat)
	const ROWS := 32
	const SIDES := 14
	var last := Vector3.RIGHT
	for i in range(ROWS+1):
		var t := float(i)/ROWS
		var p := _curve(points,t)
		var dir := (_curve(points,minf(1.0,t+0.001))-_curve(points,maxf(0.0,t-0.001))).normalized()
		var x := last.slide(dir).normalized()
		if x.length_squared()<0.1:
			x=Vector3.UP.slide(dir).normalized()
		var y := dir.cross(x).normalized()
		last=x
		var u := t*float(widths.size()-1)
		var k := mini(int(u),widths.size()-2)
		var f := smoothstep(0.0,1.0,u-float(k))
		var rx := lerpf(float(widths[k]),float(widths[k+1]),f)
		var ry := lerpf(float(depths[k]),float(depths[k+1]),f)
		for j in range(SIDES+1):
			var a := TAU*float(j)/SIDES
			var n := (x*cos(a)/maxf(rx,0.0001)+y*sin(a)/maxf(ry,0.0001)).normalized()
			surf.set_normal(n)
			surf.set_uv(Vector2(float(j)/SIDES,t))
			surf.add_vertex(p+x*rx*cos(a)+y*ry*sin(a))
		if i:
			for j in range(SIDES):
				var k_index := (i-1)*(SIDES+1)+j
				for n: int in [k_index,k_index+SIDES+1,k_index+1,k_index+1,k_index+SIDES+1,k_index+SIDES+2]:
					surf.add_index(n)
	var node := MeshInstance3D.new()
	node.mesh=surf.commit()
	parent.add_child(node)

func build(anchors: Dictionary) -> Dictionary:
	_brows.clear()
	_lips.clear()
	_head(anchors.head)
	_body(anchors.spine,anchors.pelvis)
	for side: String in ["l","r"]:
		var sign_side := -1.0 if side == "l" else 1.0
		_arm(anchors["arm_"+side],sign_side)
		_leg(anchors["leg_"+side],sign_side)
		_wings(anchors["wing_"+side],sign_side)
	return {"brows":_brows,"lips":_lips}

func face_pose(openness: float, look: Vector2, smile := 0.0) -> void:
	if _face_mat != null:
		_face_mat.set_shader_parameter("eye_open",clampf(openness,0.045,1.0))
		_face_mat.set_shader_parameter("eye_look",look)
		_face_mat.set_shader_parameter("smile",clampf(smile,0.0,1.0))

func _face_point(phi: float, a: float) -> Vector3:
	var y := cos(phi)
	var taper := 0.84+0.16*smoothstep(-0.92,-0.10,y)
	var p := Vector3(sin(phi)*cos(a)*taper,y,sin(phi)*sin(a))
	var bridge := exp(-pow(p.x/0.115,2.0)-pow((p.y+0.025)/0.27,2.0))
	var tip := exp(-pow(p.x/0.16,2.0)-pow((p.y+0.16)/0.12,2.0))
	var lips := exp(-pow(p.x/0.30,2.0)-pow((p.y+0.46)/0.17,2.0))
	p.z += (0.095*bridge+0.13*tip+0.018*lips)*smoothstep(0.45,0.85,p.z)
	return p

func _head(head: Node3D) -> void:
	var skin := _mat("b67650","e1a27a",0.0)
	var blush := _mat("b36e51","d78d70",0.0)
	var hair := _mat("60341f","9d6039",2.0)
	var hair_lit := _mat("70412b","a96b40",2.0)
	var hair_dark := _mat("512c1e","87482b",2.0)
	var line := _f.material(Color("78432c"),0.70)
	_face_mat = ShaderMaterial.new()
	_face_mat.shader=FACE
	_face_mat.set_shader_parameter("skin",Color("b67650"))
	_face_mat.set_shader_parameter("light_skin",Color("e1a27a"))
	_face_mat.set_shader_parameter("cheek",Color("c87b60"))
	_face_mat.set_shader_parameter("lid",Color("684332"))
	_face_mat.set_shader_parameter("sclera",Color("d7c4a6"))
	_face_mat.set_shader_parameter("iris_dark",Color("344a39"))
	_face_mat.set_shader_parameter("iris_light",Color("78804d"))
	_face_mat.set_shader_parameter("pupil",Color("24291e"))
	_face_mat.set_shader_parameter("brow_tint",Color("69402b"))
	_blob(head,Vector3(0,0.675,-0.045),Vector3(0.125,0.126,0.079),hair_dark)
	_blob(head,Vector3(0,0.554,0.0),Vector3(0.040,0.046,0.039),skin)
	# A tapered jaw and full cheeks, with a smooth continuous forehead.
	var face := SurfaceTool.new()
	face.begin(Mesh.PRIMITIVE_TRIANGLES)
	face.set_material(_face_mat)
	const ROWS := 48
	const SIDES := 72
	for i in range(ROWS+1):
		var phi := PI*float(i)/ROWS
		for j in range(SIDES+1):
			var a := -PI*0.5+TAU*float(j)/SIDES
			var da := _face_point(phi,a+0.001)-_face_point(phi,a-0.001)
			var dp := _face_point(minf(PI,phi+0.001),a)-_face_point(maxf(0.0,phi-0.001),a)
			var normal := da.cross(dp).normalized()
			if i == 0:
				normal=Vector3.UP
			elif i == ROWS:
				normal=Vector3.DOWN
			face.set_normal(normal)
			face.add_vertex(_face_point(phi,a))
		if i:
			for j in range(SIDES):
				var k := (i-1)*(SIDES+1)+j
				# Godot's front faces use clockwise winding.
				for n: int in [k,k+SIDES+1,k+1,k+1,k+SIDES+1,k+SIDES+2]:
					face.add_index(n)
	var face_mesh := MeshInstance3D.new()
	face_mesh.mesh=face.commit()
	head.add_child(face_mesh)
	face_mesh.position=Vector3(0,0.666,0.005)
	face_mesh.scale=Vector3(0.112,0.110,0.095)
	for side: float in [-1.0,1.0]:
		var ear := _pivot(head,Vector3(side*0.104,0.650,0.005))
		ear.rotation.z=-side*0.32
		_blob(ear,Vector3(side*0.009,0,0),Vector3(0.024,0.038,0.020),skin)
		_blob(ear,Vector3(side*0.012,0,0.013),Vector3(0.014,0.024,0.007),blush)
		var brow := _pivot(head,Vector3(side*0.041,0.700,0.087))
		_brows.append(brow)
		var lip := _pivot(head,Vector3(0,0.614,0.094))
		_lips.append(lip)
		_sweep(lip,[Vector3.ZERO,Vector3(side*0.010,-0.001,-0.0035),Vector3(side*0.019,0.001,-0.0055)],[0.0022,0.0017,0.0005],[0.0022,0.0017,0.0005],line)
	# Broad, staggered locks sweep over the crown and down the back.
	for i in range(7):
		var x := (float(i)-3.0)*0.031
		var bend := 0.012*sin(float(i)*1.7)
		_sweep(head,[Vector3(x*0.43,0.786,-0.003),Vector3(x,0.749,-0.080),Vector3(x+bend,0.667,-0.115),Vector3(x*0.91,0.590,-0.101),Vector3(x*0.82+bend,0.548-0.012*cos(float(i)), -0.070)],
			[0.009,0.027,0.030,0.024,0.001],[0.007,0.019,0.022,0.017,0.001],hair_lit if i%3==0 else hair)
	for side: float in [-1.0,1.0]:
		for j in range(3):
			var shift := float(j)*0.012
			_sweep(head,[Vector3(side*(0.015+shift),0.784,0.023-shift),Vector3(side*(0.068+shift),0.757,0.052-shift),Vector3(side*(0.107+shift*0.4),0.697,0.046-shift),Vector3(side*(0.111-shift*0.5),0.633,0.028-shift),Vector3(side*(0.092-shift*0.5),0.589,0.007-shift)],
				[0.006,0.020,0.021,0.019,0.001],[0.005,0.015,0.017,0.013,0.001],hair_lit if j==1 else hair)
	for i in range(5):
		var x := (float(i)-2.0)*0.027
		var curl := 0.017+0.006*sin(float(i)*1.8)
		var end_y := 0.713+0.005*float(i)+0.003*sin(float(i)*2.1)
		var layer := 0.0012*float(i)
		_sweep(head,[Vector3(x*0.50-0.022,0.785,0.016),
			Vector3(x-0.020,0.765,0.063+layer),
			Vector3(x+0.004,0.739+0.002*float(i),0.079+layer),
			Vector3(x+curl,end_y,0.068+layer)],
			[0.005,0.022,0.022,0.0007],[0.003,0.008,0.009,0.0007],hair_lit if i%3==1 else hair)
	_hat(head)

func _hat_point(r: float, a: float, underside := false) -> Vector3:
	var x := 0.169*r*cos(a)*(1.0-0.16*sin(a)) + 0.007*r*r*sin(a)
	var z := -0.016 + 0.151*r*sin(a) + 0.012*r*pow(maxf(0.0,sin(a)),8.0)
	# The front lifts clear of the eyes; the rear follows the hair.
	var y := 0.786 + 0.013*(1.0-r*r) + r*r*(-0.018+0.024*sin(a))
	y += 0.006*pow(r,4.0)*sin(3.0*a+0.6)
	return Vector3(x,y-(0.004 if underside else 0.0),z)

func _hat(head: Node3D) -> void:
	var leaf := _mat("536d3e","9ca55e",1.0)
	var underside_mat := _mat("415b34","788749",1.0)
	for underside: bool in [false,true]:
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		s.set_material(underside_mat if underside else leaf)
		const RINGS := 8
		const SIDES := 36
		for i in range(RINGS+1):
			var r := float(i)/RINGS
			for j in range(SIDES+1):
				var a := TAU*float(j)/SIDES
				var da := _hat_point(r,a+0.001)-_hat_point(r,a-0.001)
				var dr := _hat_point(minf(1.0,r+0.001),a)-_hat_point(maxf(0.0,r-0.001),a)
				var n := da.cross(dr).normalized() if i else Vector3.UP
				s.set_normal(-n if underside else n)
				s.set_uv(Vector2(float(j)/SIDES,r))
				s.add_vertex(_hat_point(r,a,underside))
			if i:
				for j in range(SIDES):
					var k := (i-1)*(SIDES+1)+j
					var order: Array = [k,k+SIDES+1,k+1,k+1,k+SIDES+1,k+SIDES+2]
					if underside:
						order.reverse()
					for index: int in order:
						s.add_index(index)
		var brim := MeshInstance3D.new()
		brim.mesh=s.commit()
		head.add_child(brim)
	var rim: Array[Vector3] = []
	for j in range(49):
		rim.append(_hat_point(1.0,TAU*float(j)/48.0)-Vector3.UP*0.002)
	_f.tube(head,rim,0.0034,Color("999951"),7)
	_blob(head,Vector3(0,0.803,-0.021),Vector3(0.102,0.048,0.097),leaf)
	var veins: Array = []
	for a: float in [PI*0.5,PI*1.5]:
		var rib: Array[Vector3] = []
		for j in range(10):
			rib.append(_hat_point(float(j)/9.0,a)+Vector3.UP*0.002)
		veins.append(rib)
		for r: float in [0.43,0.63,0.79]:
			for side: float in [-1.0,1.0]:
				var fork: Array[Vector3] = []
				for j in range(5):
					var t := float(j)/4.0
					fork.append(_hat_point(minf(0.99,r+t*0.17),a+side*t*0.58)+Vector3.UP*0.002)
				veins.append(fork)
	# Even, short stitches follow the edge instead of floating in front of it.
	for j in range(42):
		var a := TAU*float(j)/42.0
		veins.append([_hat_point(0.948,a)+Vector3.UP*0.0015,
			_hat_point(0.948,a+0.040)+Vector3.UP*0.0015])
	_f.threads(head,veins,0.0013,Color("b1ad68"))
	for side: float in [-1.0,1.0]:
		_sweep(head,[Vector3(side*0.075,0.803,0.053),Vector3(side*0.045,0.845,0.003),
			Vector3(side*0.014,0.841,-0.052),Vector3(-side*0.012,0.820,-0.104)],
			[0.003,0.028,0.027,0.001],[0.002,0.011,0.010,0.001],leaf)
	_f.tube(head,[Vector3(0,0.834,-0.062),Vector3(0.009,0.851,-0.079),
		Vector3(0.029,0.855,-0.088),Vector3(0.035,0.844,-0.092)],0.0035,Color("8b773f"),7)

func _petal_point(a: float, t: float, u: float) -> Vector3:
	var width := 0.47*pow(maxf(0.001,sin(PI*(0.08+0.90*t))),0.42)
	var theta := a+u*width
	var radius := 0.074+0.054*t+0.009*sin(PI*t)*(1.0-u*u)
	return Vector3(radius*sin(theta),0.355-0.148*t+0.024*u*u*t,
		radius*0.79*cos(theta))

func _body(chest: Node3D, hip: Node3D) -> void:
	var cloth := _mat("365e56","74988a",1.0)
	var petal := _mat("497567","89a48a",3.0)
	var petal_light := _mat("557f6d","94a98c",3.0)
	var silk := _mat("a38a5f","d0b77c",1.0)
	var leather := _mat("65442e","a77949",1.0)
	_blob(chest,Vector3(0,0.422,0),Vector3(0.085,0.125,0.064),cloth)
	_blob(chest,Vector3(0,0.523,0.002),Vector3(0.052,0.025,0.047),silk)
	# Short overlapping collar petals soften the neckline.
	for side: float in [-1.0,1.0]:
		_sweep(chest,[Vector3(side*0.008,0.535,0.032),Vector3(side*0.033,0.522,0.051),
			Vector3(side*0.047,0.499,0.052),Vector3(side*0.049,0.485,0.045)],
			[0.003,0.015,0.014,0.001],[0.002,0.005,0.005,0.001],silk)
	for i in range(8):
		var a := TAU*float(i)/8.0
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		s.set_smooth_group(0)
		s.set_material(petal if i%2 else petal_light)
		const ROWS := 16
		const COLS := 12
		for row in range(ROWS+1):
			var t := float(row)/ROWS
			for col in range(COLS+1):
				var u := 2.0*float(col)/COLS-1.0
				s.set_uv(Vector2(float(col)/COLS,t))
				s.add_vertex(_petal_point(a,t,u))
			if row:
				for col in range(COLS):
					var k := (row-1)*(COLS+1)+col
					for index: int in [k,k+1,k+COLS+1,k+1,k+COLS+2,k+COLS+1]:
						s.add_index(index)
		s.generate_normals()
		var panel := MeshInstance3D.new()
		panel.mesh=s.commit()
		hip.add_child(panel)
	# Cross-body leather strap has width and rolled edges.
	var strap_points := [Vector3(-0.077,0.516,0.040),Vector3(-0.043,0.467,0.061),
		Vector3(0.001,0.412,0.068),Vector3(0.058,0.355,0.049),Vector3(0.104,0.321,0.026)]
	_sweep(chest,strap_points,[0.009,0.009,0.009,0.009,0.008],
		[0.003,0.003,0.003,0.003,0.003],leather)
	_blob(chest,Vector3(0,0.521,0.048),Vector3(0.014,0.012,0.007),silk)
	_blob(hip,Vector3(0.102,0.314,0.022),Vector3(0.047,0.055,0.032),leather)
	_blob(hip,Vector3(0.104,0.339,0.044),Vector3(0.043,0.027,0.015),_mat("795038","a67a4a",1.0))
	_blob(hip,Vector3(0.105,0.325,0.056),Vector3(0.007,0.009,0.004),silk)
	var stitches: Array = []
	for side: float in [-1.0,1.0]:
		for j in range(5):
			var y := 0.303+float(j)*0.008
			stitches.append([Vector3(0.103+side*0.033,y,0.043),
				Vector3(0.103+side*0.033,y+0.0035,0.043)])
	_f.threads(hip,stitches,0.0012,Color("c0a273"))

func _arm(anchor: Node3D, side: float) -> void:
	var cloth := _mat("497567","89a48a",1.0)
	var cuff := _mat("a38a5f","d0b77c",1.0)
	var skin := _mat("b67650","e1a27a",0.0)
	var shoulder := Vector3(side*0.098,0.503,0)
	var elbow := Vector3(side*0.133,0.418,-0.006)
	var wrist := Vector3(side*0.149,0.352,0.017)
	var palm := Vector3(-0.155 if side<0.0 else 0.149,0.323,0.023)
	_sweep(anchor,[shoulder,shoulder.lerp(elbow,0.33),shoulder.lerp(elbow,0.72),elbow],
		[0.025,0.040,0.037,0.026],[0.025,0.037,0.034,0.025],cloth)
	_sweep(anchor,[elbow,elbow.lerp(wrist,0.48),wrist],
		[0.025,0.024,0.017],[0.024,0.022,0.017],skin)
	_blob(anchor,elbow,Vector3(0.028,0.021,0.028),cuff)
	_blob(anchor,palm,Vector3(0.024,0.031,0.020),skin)
	_blob(anchor,palm+Vector3(-side*0.016,0.004,0.010),Vector3(0.010,0.019,0.011),skin)
	# The cuff's narrow piping remains attached to the same moving arm.
	var path: Array[Vector3] = []
	for j in range(17):
		var a := TAU*float(j)/16.0
		path.append(elbow+Vector3(0.027*cos(a),-0.010,0.027*sin(a)))
	_f.tube(anchor,path,0.0022,Color("c8b77f"),6)

func _leg(anchor: Node3D, side: float) -> void:
	var tights := _mat("4b504e","78776a",1.0)
	var boot := _mat("65432e","a17445",1.0)
	var sole := _mat("513929","795037",1.0)
	var trim := _mat("998154","c6ab70",1.0)
	var hip := Vector3(side*0.054,0.305,0)
	var knee := Vector3(side*0.057,0.171,0.005)
	var ankle := Vector3(side*0.057,0.079,0.008)
	_sweep(anchor,[hip,hip.lerp(knee,0.40),knee,knee.lerp(ankle,0.46),ankle],
		[0.035,0.036,0.028,0.027,0.023],[0.034,0.035,0.029,0.026,0.022],tights)
	_blob(anchor,Vector3(side*0.057,0.087,0.010),Vector3(0.033,0.046,0.037),boot)
	_blob(anchor,Vector3(side*0.057,0.111,0.009),Vector3(0.036,0.015,0.039),trim)
	_blob(anchor,Vector3(side*0.057,0.040,0.036),Vector3(0.041,0.032,0.065),boot)
	_blob(anchor,Vector3(side*0.057,0.014,0.036),Vector3(0.043,0.012,0.068),sole)
	_blob(anchor,Vector3(side*0.057,0.067,0.061),Vector3(0.012,0.005,0.013),trim)
	var laces: Array = []
	for i in range(3):
		var z := 0.024+float(i)*0.012
		laces.append([Vector3(side*0.057-0.014,0.067,z),
			Vector3(side*0.057,0.071,z+0.002),Vector3(side*0.057+0.014,0.067,z)])
	_f.threads(anchor,laces,0.0018,Color("bf9c68"))

func _wing_point(side: float, lower: bool, t: float, u: float) -> Vector3:
	var root := Vector3(side*0.034,0.475,-0.049)
	var tip := Vector3(side*(0.255 if lower else 0.335),0.374 if lower else 0.642,-0.177 if lower else -0.198)
	var mid := root.lerp(tip,t)
	var fullness := pow(maxf(0.0,sin(PI*t)),0.52)
	mid.y += (0.008 if lower else 0.022)*sin(PI*t)
	mid.z -= 0.017*sin(PI*t)
	mid.y += u*(0.044 if lower else 0.064)*fullness
	mid.z += 0.010*(1.0-u*u)*fullness
	return mid

func _wings(anchor: Node3D, side: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	mat.roughness=0.40
	mat.emission_enabled=true
	mat.emission=Color("9bbdaa")
	mat.emission_energy_multiplier=0.28
	for lower: bool in [true,false]:
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		s.set_smooth_group(0)
		s.set_material(mat)
		const ROWS := 16
		const COLS := 8
		for i in range(ROWS+1):
			var t := float(i)/ROWS
			for j in range(COLS+1):
				var u := 2.0*float(j)/COLS-1.0
				var col := Color("8cb9b0").lerp(Color("c7c09a"),0.30*t+0.28*absf(u))
				col.a=0.64+0.12*absf(u)
				s.set_color(col)
				s.add_vertex(_wing_point(side,lower,t,u))
			if i:
				for j in range(COLS):
					var k := (i-1)*(COLS+1)+j
					for index: int in [k,k+1,k+COLS+1,k+1,k+COLS+2,k+COLS+1]:
						s.add_index(index)
		s.generate_normals()
		var membrane := MeshInstance3D.new()
		membrane.mesh=s.commit()
		membrane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		anchor.add_child(membrane)
		var veins: Array = []
		for u: float in [-0.96,0.0,0.96]:
			var path: Array[Vector3] = []
			for j in range(17):
				path.append(_wing_point(side,lower,float(j)/16.0,u))
			veins.append(path)
		for t: float in [0.29,0.48,0.66]:
			for u: float in [-1.0,1.0]:
				var branch: Array[Vector3] = []
				for j in range(6):
					var f := float(j)/5.0
					branch.append(_wing_point(side,lower,t+0.17*f,u*f*0.93))
				veins.append(branch)
		_f.threads(anchor,veins,0.0016,Color("a9c5ab"))
