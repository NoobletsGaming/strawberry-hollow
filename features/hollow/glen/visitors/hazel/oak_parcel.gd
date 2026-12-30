extends Node3D
## Hazel's parcel, in metres. The origin is the centre of the closed parcel.
## All public landmarks are in this node's local coordinates.

const HALF_X := 0.077
const HALF_Z := 0.054
const FLOOR := -0.036
const HEIGHT := 0.070
const ROLL_R := 0.023
const TAIL_LENGTH := 0.084

const FIBRE_SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec4 dye : source_color;
uniform vec4 light_dye : source_color;
uniform float cloth = 0.0;
uniform float band_width = 0.0;
uniform float is_floor = 0.0;
uniform vec3 roll_contact = vec3(0.5, 0.5, 1.0);
uniform float tail_contact = 0.0;
uniform vec4 ribbon_dye : source_color = vec4(0.737, 0.400, 0.482, 1.0);
uniform vec4 ribbon_light : source_color = vec4(0.89, 0.71, 0.44, 1.0);
float grain(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	vec4 h=fract(sin(vec4(dot(i,vec2(43.3,157.7)),
		dot(i+vec2(1,0),vec2(43.3,157.7)),
		dot(i+vec2(0,1),vec2(43.3,157.7)),
		dot(i+vec2(1,1),vec2(43.3,157.7))))*4137.45);
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
void fragment() {
	if (!FRONT_FACING) { NORMAL=-NORMAL; }
	vec2 q=UV;
	float broad=grain(q*7.0);
	vec2 fine=q*vec2(185.0,112.0);
	float aa=1.0-smoothstep(0.6,2.0,length(fwidth(fine)));
	float fleck=(grain(fine)-0.5)*0.13*aa;
	vec3 base=mix(dye.rgb,light_dye.rgb,0.18+0.19*broad);
	if (cloth>0.5) {
		vec2 weave=q*vec2(84.0,60.0);
		float wa=1.0-smoothstep(0.6,2.2,length(fwidth(weave)));
		base*=0.96+0.08*sin(weave.x*6.283)*sin(weave.y*6.283)*wa;
		float selvage=min(q.x,1.0-q.x);
		base*=0.82+0.18*smoothstep(0.0,0.09,selvage);
		// A fine rolled selvedge and short, alternating edge stitches.
		float edge=min(q.x,1.0-q.x);
		float welt=1.0-smoothstep(0.018,0.052,abs(edge-0.085));
		float stitch=1.0-smoothstep(0.015,0.045,abs(edge-0.15));
		float dash=1.0-smoothstep(0.18,0.32,abs(fract(q.y*38.0+edge*2.0)-0.5));
		float stitch_aa=1.0-smoothstep(0.02,0.08,fwidth(q.y));
		base=mix(base,light_dye.rgb,clamp(0.34*welt+0.58*stitch*dash*stitch_aa,0.0,0.8));
	} else {
		float side_edge=min(q.x,1.0-q.x);
		float lip=1.0-smoothstep(0.0,0.045,side_edge);
		float fold=1.0-smoothstep(0.0,0.026,q.y);
		// A shallow fold and a soft highlight make the paper turn in the light.
		float crease=1.0-smoothstep(0.0,0.11,q.y);
		float ridge=1.0-smoothstep(0.0,0.040,abs(q.y-0.075));
		float laid=grain(vec2(q.x*23.0,q.y*4.5));
		base*=1.0-0.11*fold-0.075*crease+0.035*ridge+0.045*(laid-0.5);
		base+=vec3(0.036,0.020,0.007)*lip;
		base+=vec3(0.020,0.012,0.004)*(1.0-smoothstep(0.0,0.035,1.0-q.y));
		if (band_width>0.0) {
			// Dye belongs to the same surface as the paper, so it cannot float
			// above a crease or flicker against the folded panel.
			float d=abs(2.0*q.x-1.0)-band_width;
			float aa_band=max(0.001,fwidth(d));
			float band=1.0-smoothstep(-aa_band,aa_band,d);
			float touch=(1.0-smoothstep(0.0,0.040+aa_band,d))*(1.0-band);
			base*=1.0-0.24*touch;
			float rim=1.0-smoothstep(0.0,0.20,abs(d)/band_width);
			float thread=0.96+0.04*sin(q.y*330.0)*sin(q.x*410.0)*aa;
			vec3 ribbon=mix(ribbon_dye.rgb,ribbon_light.rgb,0.13+0.28*rim)*thread;
			base=mix(base,ribbon,band);
		}
		if (is_floor>0.5) {
			// The roll and its loose end shade the floor in their live positions.
			vec2 p=(q-roll_contact.xy)*vec2(0.154,0.108);
			float d=length(vec2(max(abs(p.x)-0.038,0.0),p.y));
			float shade=(1.0-smoothstep(0.004,0.027,d))*roll_contact.z;
			float end_z=clamp(-p.y,0.0,0.084*tail_contact);
			float td=length(vec2(max(abs(p.x)-0.039,0.0),p.y+end_z));
			float tshade=(1.0-smoothstep(0.001,0.009,td))*tail_contact;
			base*=1.0-max(0.34*shade,0.18*tshade);
		}
	}
	ALBEDO=base*(0.96+0.06*broad+fleck);
	ROUGHNESS=cloth>0.5 ? 0.88 : 0.78;
	SPECULAR=0.20;
	RIM=0.10;
}
"""

var _built := false
var _progress := -1.0
var _last_loose := 0.0
var _primary_color := Color("bc667b")
var _secondary_color := Color("e4b46c")
var _paper: ShaderMaterial
var _paper_long: ShaderMaterial
var _paper_short: ShaderMaterial
var _wool: ShaderMaterial
var _stitch: ShaderMaterial
var _ink: ShaderMaterial
var _ink_thread: ShaderMaterial
var _primary: StandardMaterial3D
var _secondary: StandardMaterial3D
var _gold: StandardMaterial3D
var _nut: StandardMaterial3D
var _cap: StandardMaterial3D
var _sphere := SphereMesh.new()
var _sides: Array[Node3D] = []
var _flaps: Array[Node3D] = []
var _bow: Node3D
var _bow_strips: Array[MeshInstance3D] = []
var _roll: Node3D
var _tail: Node3D
var _marks: Node3D

func setup() -> void:
	if _built:
		return
	_built=true
	_sphere.radius=1.0
	_sphere.height=2.0
	_sphere.radial_segments=16
	_sphere.rings=9
	var shader := Shader.new()
	shader.code=FIBRE_SHADER
	_paper=_fibre(shader,Color("b9874f"),Color("e3b97c"),0.0)
	_paper.set_shader_parameter("is_floor",1.0)
	_paper_long=_fibre(shader,Color("b9874f"),Color("e3b97c"),0.0)
	_paper_short=_fibre(shader,Color("b9874f"),Color("e3b97c"),0.0)
	_paper_long.set_shader_parameter("band_width",0.0075/HALF_X)
	_paper_short.set_shader_parameter("band_width",0.0075/HALF_Z)
	_update_paper_ribbon()
	_wool=_fibre(shader,Color("bf976c"),Color("e3c798"),1.0)
	_stitch=_fibre(shader,_primary_color,_primary_color.lerp(_secondary_color,0.22),1.0)
	_ink=_fibre(shader,_primary_color.darkened(0.42),_primary_color.lerp(_secondary_color,0.08),1.0)
	_ink_thread=_fibre(shader,_primary_color.lerp(_secondary_color,0.54),_secondary_color,1.0)
	_primary=_solid(_primary_color,0.49)
	_secondary=_solid(_secondary_color,0.59)
	_gold=_solid(Color("d4aa66"),0.39,0.46)
	_nut=_solid(Color("9d592d"),0.47,0.12)
	_cap=_solid(Color("765032"),0.81)
	_make_paper()
	_make_roll()
	_make_bow()
	_apply(maxf(_progress,0.0))

func _solid(tint: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color=tint
	mat.roughness=rough
	mat.metallic=metal
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	return mat

func _fibre(shader: Shader, tint: Color, light: Color, is_cloth: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader=shader
	mat.set_shader_parameter("dye",tint)
	mat.set_shader_parameter("light_dye",light)
	mat.set_shader_parameter("cloth",is_cloth)
	return mat

func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	parent.add_child(node)
	node.position=at
	return node

func _oval(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh=_sphere
	node.material_override=mat
	parent.add_child(node)
	node.position=at
	node.scale=size
	return node

func _patch_mesh(point: Callable, rows: int, cols: int, thickness := 0.0) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stride := cols+1
	var layer := (rows+1)*stride
	var faces := 2 if thickness>0.0 else 1
	for face in range(faces):
		var sign_value := 1.0 if face==0 else -1.0
		for i in range(rows+1):
			var t := float(i)/rows
			for j in range(cols+1):
				var u := 2.0*float(j)/cols-1.0
				var du: Vector3 = point.call(minf(1.0,u+0.001),t)-point.call(maxf(-1.0,u-0.001),t)
				var dt: Vector3 = point.call(u,minf(1.0,t+0.001))-point.call(u,maxf(0.0,t-0.001))
				var normal := du.cross(dt).normalized()
				if normal.length_squared()<0.1:
					normal=Vector3.UP
				s.set_normal(normal*sign_value)
				s.set_uv(Vector2(float(j)/cols,t))
				var p: Vector3 = point.call(u,t)
				s.add_vertex(p+normal*thickness*sign_value)
			if i:
				for j in range(cols):
					var k := face*layer+(i-1)*stride+j
					# Godot uses clockwise front faces.
					var indices: Array = [k,k+stride,k+1,k+1,k+stride,k+stride+1] if face==0 else \
						[k,k+1,k+stride,k+1,k+stride+1,k+stride]
					for index: int in indices:
						s.add_index(index)
	if faces==2:
		# Give the cut edge its own rounded normals. Sharing the two face
		# normals here makes the thin edge turn black at grazing angles.
		var offset := layer*2
		for edge in range(4):
			offset=_patch_edge(s,point,rows,cols,thickness,edge,offset)
	return s.commit()

func _patch_edge(s: SurfaceTool, point: Callable, rows: int, cols: int,
		thickness: float, edge: int, offset: int) -> int:
	var steps := rows if edge<2 else cols
	const ARC := 4
	for i in range(steps+1):
		var f := float(i)/steps
		var u := -1.0 if edge==0 else (1.0 if edge==1 else 2.0*f-1.0)
		var t := f if edge<2 else (0.0 if edge==2 else 1.0)
		var du: Vector3 = point.call(minf(1.0,u+0.001),t)-point.call(maxf(-1.0,u-0.001),t)
		var dt: Vector3 = point.call(u,minf(1.0,t+0.001))-point.call(u,maxf(0.0,t-0.001))
		var n := du.cross(dt).normalized()
		if n.length_squared()<0.1:
			n=Vector3.UP
		var out := Vector3.ZERO
		match edge:
			0: out=n.cross(dt).normalized()
			1: out=dt.cross(n).normalized()
			2: out=du.cross(n).normalized()
			3: out=n.cross(du).normalized()
		var p: Vector3 = point.call(u,t)
		for j in range(ARC+1):
			var angle := PI*float(j)/ARC
			var normal := n*cos(angle)+out*sin(angle)
			s.set_normal(normal.normalized())
			s.set_uv(Vector2((u+1.0)*0.5,t))
			s.add_vertex(p+n*thickness*cos(angle)+out*thickness*0.55*sin(angle))
		if i:
			for j in range(ARC):
				var a := offset+(i-1)*(ARC+1)+j
				var b := a+ARC+1
				var c := a+1
				var d := b+1
				var indices: Array = [a,b,c,c,b,d] if edge==1 or edge==2 else [a,c,b,c,d,b]
				for index: int in indices:
					s.add_index(index)
	return offset+(steps+1)*(ARC+1)

func _patch(parent: Node3D, point: Callable, rows: int, cols: int, mat: Material, thickness := 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh=_patch_mesh(point,rows,cols,thickness)
	node.material_override=mat
	parent.add_child(node)
	return node

## Both adjacent panels meet at the same diagonal of each rounded corner.
func _outline(u: float, half: float) -> Vector2:
	var x := u*half
	var corner := 0.012
	var beyond := maxf(0.0,absf(x)-(half-corner))
	var a := beyond/corner*PI*0.25
	if beyond>0.0:
		x=signf(x)*(half-corner+corner*sin(a))
	var curve := -corner*(1.0-cos(a))
	return Vector2(x,curve)

func _side_point(u: float, t: float, half: float) -> Vector3:
	var edge := _outline(u,half)
	return Vector3(edge.x,HEIGHT*t,edge.y+0.0018*sin(PI*t)*(1.0-u*u))

func _flap_point(u: float, t: float, half: float, length: float, tuck: bool) -> Vector3:
	var edge := _outline(u,half)
	var blend := smoothstep(0.0,0.30,t)
	var half_at_t := half*(1.0-0.055*t)
	var x := lerpf(edge.x,u*half_at_t,blend)
	var along := length*t
	# Round the cut corners in the plane of the sheet. Leave the root
	# unchanged so that the flap still meets its side at every pose.
	var radius := 0.0065
	var qx := maxf(0.0,absf(x)-(half_at_t-radius))
	var qz := maxf(0.0,along-(length-radius))
	if qx>0.0 and qz>0.0:
		var ratio := radius/sqrt(qx*qx+qz*qz)
		x=signf(x)*(half_at_t-radius+qx*ratio)
		along=length-radius+qz*ratio
	var z := lerpf(edge.y,0.0,blend)-along
	var y := 0.0014*sin(PI*t)*(1.0-0.35*u*u)
	if tuck:
		y-=0.0015*smoothstep(0.0,0.22,t)
	return Vector3(x,y,z)

func _floor_point(u: float, t: float) -> Vector3:
	var corner := 0.012
	var z := lerpf(HALF_Z,-HALF_Z,t)
	var d := maxf(0.0,absf(z)-(HALF_Z-corner))
	var half := HALF_X-corner+sqrt(maxf(0.0,corner*corner-d*d))
	return Vector3(u*half,FLOOR,z)

func _make_paper() -> void:
	_patch(self,Callable(self,"_floor_point"),12,12,_paper,0.0005)
	for i in range(4):
		var yaw := float(i)*PI*0.5
		var half := HALF_X if i%2==0 else HALF_Z
		var depth := HALF_Z if i%2==0 else HALF_X
		var length := HALF_Z if i%2==0 else HALF_X*0.47
		var frame := _pivot(self,Vector3.UP*FLOOR)
		frame.rotation.y=yaw
		var side := _pivot(frame,Vector3(0,0,depth))
		_sides.append(side)
		var paper := _paper_long if i%2==0 else _paper_short
		_patch(side,Callable(self,"_side_point").bind(half),12,24,paper,0.0005)
		# The narrow side flaps tuck under the two broad flaps.
		var flap := _pivot(side,Vector3(0,HEIGHT,0))
		_flaps.append(flap)
		_patch(flap,Callable(self,"_flap_point").bind(half,length,i%2!=0),20,40,paper,0.0005)

func _roll_point(u: float, t: float) -> Vector3:
	var theta := -PI*0.5-TAU*4.2*(1.0-t)
	var r := lerpf(0.003,ROLL_R,t)
	return Vector3(u*0.045,r*sin(theta),r*cos(theta))

func _tail_point(u: float, t: float) -> Vector3:
	var width := 0.045*(1.0-0.035*smoothstep(0.88,1.0,t))
	return Vector3(u*width,0.0014*sin(PI*t)*(1.0-u*u),TAIL_LENGTH*t)

func _make_roll() -> void:
	_roll=_pivot(self,Vector3.ZERO)
	# The spiral has a real open end and a continuous outer yarn surface.
	_patch(_roll,Callable(self,"_roll_point"),192,8,_wool)
	for side: float in [-1.0,1.0]:
		var edge: Array[Vector3] = []
		for i in range(193):
			edge.append(_roll_point(side,float(i)/192.0))
		_tube(_roll,edge,0.00075,_secondary,5)
	_tail=_pivot(_roll,Vector3(0,-ROLL_R+0.0006,0))
	_patch(_tail,Callable(self,"_tail_point"),20,12,_wool,0.0004)
	for side: float in [-1.0,1.0]:
		var selvedge: Array[Vector3] = []
		for i in range(25):
			selvedge.append(_tail_point(side,float(i)/24.0)+Vector3.UP*0.0004)
		_tube(_tail,selvedge,0.00055,_secondary,5)
	_marks=_pivot(_tail,Vector3.ZERO)
	for side: float in [-1.0,1.0]:
		var paw_mark := _pivot(_marks,Vector3(side*0.019,0.0018,0.042+side*0.015))
		paw_mark.rotation.y=side*0.22
		# A broad inked pad and four toes remain readable at the small scale.
		_oval(paw_mark,Vector3.ZERO,Vector3(0.0085,0.0010,0.0072),_ink)
		for j in range(4):
			var x := (float(j)-1.5)*0.0052
			_oval(paw_mark,Vector3(x,0.0002,0.0100-absf(x)*0.18),
				Vector3(0.0028,0.0009,0.0036),_ink)
		# Fine lighter stitches sit on the inked pile, following its surface.
		var stitches := SurfaceTool.new()
		stitches.begin(Mesh.PRIMITIVE_TRIANGLES)
		var offset := 0
		for j in range(7):
			var x := (float(j)-3.0)*0.0022
			var reach := 0.0060*sqrt(maxf(0.0,1.0-pow(x/0.0085,2.0)))
			var line: Array[Vector3] = [Vector3(x-0.0006,0.00075,-reach),
				Vector3(x,0.0011,0),Vector3(x+0.0006,0.00075,reach)]
			offset=_append_tube(stitches,line,0.00040,5,offset)
		for j in range(4):
			var x := (float(j)-1.5)*0.0052
			var z := 0.0100-absf(x)*0.18
			var line: Array[Vector3] = [Vector3(x-0.0015,0.0008,z-0.0013),
				Vector3(x,0.0011,z),Vector3(x+0.0015,0.0008,z+0.0013)]
			offset=_append_tube(stitches,line,0.00035,5,offset)
		var thread := MeshInstance3D.new()
		thread.mesh=stitches.commit()
		thread.material_override=_ink_thread
		paw_mark.add_child(thread)
	# A little acorn clasp secures the edge of the woven roll.
	var clasp := _pivot(_roll,Vector3(0.047,0.003,0.0))
	clasp.rotation.z=-0.20
	_oval(clasp,Vector3(0,-0.006,0),Vector3(0.0075,0.010,0.0075),_nut)
	_oval(clasp,Vector3(0,0.002,0),Vector3(0.0085,0.0055,0.0085),_cap)
	_oval(clasp,Vector3(0,0.008,0),Vector3(0.0027,0.004,0.0027),_gold)
	for i in range(8):
		var a := TAU*float(i)/8.0
		_oval(clasp,Vector3(0.0072*cos(a),0.002,0.0072*sin(a)),
			Vector3(0.0020,0.0024,0.0020),_gold)

func _append_tube(s: SurfaceTool, points: Array[Vector3], radius: float, sides: int, offset := 0) -> int:
	var last := Vector3.RIGHT
	for i in range(points.size()):
		var dir := (points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		var x := last.slide(dir).normalized()
		if x.length_squared()<0.1:
			x=Vector3.UP.slide(dir).normalized()
		var y := dir.cross(x).normalized()
		last=x
		for j in range(sides):
			var a := TAU*float(j)/sides
			var n := x*cos(a)+y*sin(a)
			s.set_normal(n)
			s.add_vertex(points[i]+n*radius)
		if i:
			for j in range(sides):
				var a := offset+(i-1)*sides+j
				var b := offset+(i-1)*sides+(j+1)%sides
				for index: int in [a,a+sides,b,b,a+sides,b+sides]:
					s.add_index(index)
	return offset+points.size()*sides

func _tube(parent: Node3D, points: Array[Vector3], radius: float, mat: Material, sides: int) -> void:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_tube(s,points,radius,sides)
	var node := MeshInstance3D.new()
	node.mesh=s.commit()
	node.material_override=mat
	parent.add_child(node)

func _curve(points: Array[Vector3], t: float) -> Vector3:
	var q := clampf(t,0.0,1.0)*float(points.size()-1)
	var i := mini(int(q),points.size()-2)
	return points[i].cubic_interpolate(points[i+1],points[maxi(0,i-1)],
		points[mini(i+2,points.size()-1)],q-float(i))

func _ribbon_point(u: float, t: float, points: Array[Vector3], reference: Vector3) -> Vector3:
	var at := _curve(points,t)
	var dir := (_curve(points,minf(1.0,t+0.001))-_curve(points,maxf(0.0,t-0.001))).normalized()
	var across := reference.slide(dir).normalized()
	if across.length_squared()<0.1:
		across=Vector3.RIGHT.slide(dir).normalized()
	var face := dir.cross(across).normalized()
	if face.dot(Vector3.UP)<0.0:
		face=-face
	return at+across*u*0.0038*(1.0-0.22*smoothstep(0.85,1.0,t)) + face*0.0008*(1.0-u*u)

func _ribbon_ref(which: int) -> Vector3:
	if which>=2:
		return Vector3.LEFT
	return Vector3(0,0.25,-1.0 if which==0 else 1.0)

func _bow_points(which: int, loose: float) -> Array[Vector3]:
	var side := -1.0 if which%2==0 else 1.0
	var closed: Array[Vector3] = []
	var opened: Array[Vector3] = []
	if which<2:
		closed.assign([Vector3.ZERO,Vector3(side*0.022,0.012,-0.010),
			Vector3(side*0.031,0.006,0.003),Vector3(side*0.013,0.001,0.008),Vector3(0,0.001,0)])
		# As the knot loosens the loops flatten, but their ends still return
		# under the knot. They do not turn into disconnected strips.
		opened.assign([Vector3.ZERO,Vector3(side*0.018,0.001,-0.008),
			Vector3(side*0.047,-0.001,-0.015),Vector3(side*0.049,-0.002,0.005),
			Vector3(side*0.0015,0.0012,0.0017)])
	else:
		closed.assign([Vector3(side*0.002,0,0),Vector3(side*0.010,0,0.010),
			Vector3(side*0.015,-0.002,0.020),Vector3(side*0.019,-0.004,0.036)])
		opened.assign([Vector3(side*0.002,0,0),Vector3(side*0.009,-0.001,0.013),
			Vector3(side*0.020,-0.002,0.026),Vector3(side*0.031,-0.003,0.040)])
	var result: Array[Vector3] = []
	for i in range(closed.size()):
		result.append(closed[i].lerp(opened[i],loose))
	return result

func _make_bow() -> void:
	_bow=_pivot(self,Vector3.ZERO)
	for i in range(4):
		var strip := MeshInstance3D.new()
		strip.mesh=_bow_morph(i)
		strip.material_override=_stitch
		_bow.add_child(strip)
		_bow_strips.append(strip)
	# The cloth wrap covers the knot; its crossing threads follow the dome.
	_oval(_bow,Vector3(0,0.005,0),Vector3(0.010,0.005,0.008),_stitch)
	for strand: float in [-1.0,1.0]:
		var wrap: Array[Vector3] = []
		for i in range(11):
			var t := float(i)/10.0
			var x := lerpf(-0.0072,0.0072,t)
			var z := strand*lerpf(-0.0025,0.0025,t)+strand*0.0013
			var h := sqrt(maxf(0.0,1.0-pow(x/0.010,2.0)-pow(z/0.008,2.0)))
			wrap.append(Vector3(x,0.005+0.005*h+0.00015,z))
		_tube(_bow,wrap,0.00042,_secondary,5)
	_oval(_bow,Vector3(0,0.009,0),Vector3(0.0027,0.0018,0.0027),_gold)

## The two authored ribbon poses share topology. Morphing the strip keeps the
## folds smooth without rebuilding its thick surface during the reveal.
func _bow_morph(which: int) -> ArrayMesh:
	var closed := _patch_mesh(Callable(self,"_ribbon_point").bind(_bow_points(which,0.0),_ribbon_ref(which)),24,4,0.0005)
	var opened := _patch_mesh(Callable(self,"_ribbon_point").bind(_bow_points(which,1.0),_ribbon_ref(which)),24,4,0.0005)
	var base := closed.surface_get_arrays(0)
	var target := opened.surface_get_arrays(0)
	var morph: Array = []
	morph.resize(Mesh.ARRAY_MAX)
	morph[Mesh.ARRAY_VERTEX]=target[Mesh.ARRAY_VERTEX]
	morph[Mesh.ARRAY_NORMAL]=target[Mesh.ARRAY_NORMAL]
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
	mesh.add_blend_shape("Loosen")
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,base,[morph])
	return mesh

func _update_paper_ribbon() -> void:
	for mat: ShaderMaterial in [_paper_long,_paper_short]:
		if mat!=null:
			mat.set_shader_parameter("ribbon_dye",_primary_color)
			mat.set_shader_parameter("ribbon_light",_secondary_color)

func ribbon(primary: Color, secondary: Color) -> void:
	_primary_color=primary
	_secondary_color=secondary
	if _primary!=null:
		_primary.albedo_color=primary
		_secondary.albedo_color=secondary
		_stitch.set_shader_parameter("dye",primary)
		_stitch.set_shader_parameter("light_dye",primary.lerp(secondary,0.35))
		_ink.set_shader_parameter("dye",primary.darkened(0.42))
		_ink.set_shader_parameter("light_dye",primary.lerp(secondary,0.08))
		_ink_thread.set_shader_parameter("dye",primary.lerp(secondary,0.54))
		_ink_thread.set_shader_parameter("light_dye",secondary)
		_update_paper_ribbon()

func reveal(progress: float) -> void:
	var p := clampf(progress,0.0,1.0)
	if not _built:
		_progress=p
		return
	if absf(p-_progress)>0.00001:
		_apply(p)

func _apply(p: float) -> void:
	_progress=p
	var side_open := smoothstep(0.40,0.75,p)
	var flap_open := smoothstep(0.47,0.84,p)
	for i in range(4):
		_sides[i].rotation.x=PI*0.5*side_open
		_sides[i].position.y=0.0
		_flaps[i].rotation.x=PI*0.5*flap_open
	var loose := smoothstep(0.065,0.365,p)
	var travel := smoothstep(0.28,0.74,p)
	_bow.position=Vector3(-0.120*travel,lerpf(0.041,-0.031,travel)+0.025*sin(PI*travel),-0.018*travel)
	_bow.rotation.y=-0.22*travel
	if absf(loose-_last_loose)>0.00001:
		for i in range(4):
			_bow_strips[i].set_blend_shape_value(0,loose)
		_last_loose=loose
	var release := smoothstep(0.44,0.89,p)
	_roll.position=Vector3(0,FLOOR+ROLL_R+0.001+0.026*sin(PI*release),-0.027*release)
	_roll.rotation.y=-0.10*release
	var unroll := smoothstep(0.48,0.94,p)
	# Floor UVs run from +Z to -Z. Let contact soften as the roll lifts.
	var roll_uv := Vector2(0.5,0.5-_roll.position.z/(2.0*HALF_Z))
	_paper.set_shader_parameter("roll_contact",Vector3(roll_uv.x,roll_uv.y,1.0-0.65*sin(PI*release)))
	_paper.set_shader_parameter("tail_contact",unroll)
	_tail.scale=Vector3(1.0,1.0,maxf(unroll,0.001))
	_tail.visible=unroll>0.005
	_marks.visible=unroll>0.10

func knot() -> Vector3:
	return _bow.transform*Vector3(0,0.005,0) if _built else Vector3(0,0.046,0)

func gift_tip() -> Vector3:
	if not _built:
		return Vector3(0,FLOOR+ROLL_R+0.001,0)
	return _roll.transform*(_tail.transform*Vector3(0,0,TAIL_LENGTH))
