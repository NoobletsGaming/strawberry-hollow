extends RefCounted
## Survey-aligned pitch, timber rail, goals and the loose ball.

var ball: Node3D
var root: Node3D
var wood: ShaderMaterial

func material(code: String) -> ShaderMaterial:
	var m = ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	return m

func solid(c: Color, rough: float) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func mesh_at(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var n = MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	parent.add_child(n)
	n.position = pos
	return n

func build(park) -> void:
	root = Node3D.new()
	root.name = "Pitch"
	park.add_child(root)
	wood = material("""
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
	vec2 i=floor(p), f=fract(p); f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
		mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
varying vec3 point;
void vertex(){point=VERTEX;}
void fragment() {
	float seed=COLOR.r*27.;
	vec2 p=UV+vec2(seed,seed*.73);
	float cloud=noise(p*vec2(1.7,18.));
	float warp=3.4*noise(p*vec2(2.1,8.5))+1.3*noise(p*vec2(4.,19.));
	float ring=.5+.5*sin(p.y*255.+warp*2.);
	float fibre=noise(p*vec2(9.,160.));
	float fade=1.-smoothstep(.012,.045,fwidth(UV.y));
	float grain=mix(.5,ring,fade*.58)+.16*(fibre-.5);
	if (UV2.x>.5) {
		float r=length(UV+vec2(.029,.053)+vec2(.005*noise(UV*35.)));
		grain=.5+.32*sin(r*340.)*(1.-smoothstep(.007,.026,fwidth(r)));
		cloud=noise(UV*30.+seed);
	}
	float streak=smoothstep(.69,.91,noise(p*vec2(2.5,83.)));
	vec3 amber=mix(vec3(.19,.071,.022),vec3(.47,.22,.065),
		clamp(.34+cloud*.40+grain*.27-streak*.32,0.,1.));
	// Fibres sweep around irregular eyes in the timber. Darken the
	// wet post feet and soften the pores into the grain at a distance.
	vec2 cell=vec2(p.x*.66,p.y*4.8);
	vec2 eye=fract(cell)-.28-.43*vec2(hash(floor(cell)),hash(floor(cell)+7.));
	float d=length(eye*vec2(3.1,1.));
	float knot=(1.-smoothstep(.033,.142,d))*(1.-smoothstep(.01,.092,fwidth(d)));
	float bands=.5+.5*sin(d*190.+warp);
	amber*=mix(.78,1.07,COLOR.g)*(1.-knot*(.31+.32*bands));
	float stain=1.-smoothstep(.022,.188,point.y+.083*(cloud-.5));
	amber=mix(amber,amber*vec3(.36,.49,.28),stain);
	amber*=.83+.25*cloud+.11*fibre;
	ALBEDO=amber;
	ROUGHNESS=.76+.16*grain;
}
""")
	var turf = material("""
shader_type spatial;
render_mode diffuse_burley;
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
	vec2 i=floor(p), f=fract(p); f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
		mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
float line(vec2 p,vec2 a,vec2 b) {
	vec2 d=b-a;
	return length(p-a-clamp(dot(p-a,d)/dot(d,d),0.,1.)*d);
}
void vertex() { wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment() {
	vec2 p=vec2(wp.x,-wp.z);
	float low=noise(p*.58)*.53+noise(p*2.4)*.30+noise(p*7.7)*.17;
	float micro=mix(.5,noise(p*vec2(35.,53.)),
		1.-smoothstep(.015,.06,max(fwidth(p.x),fwidth(p.y))));
	float stripe=cos((p.x-16.)*3.14159265/6.5);
	vec3 grass=mix(vec3(.055,.16,.019),vec3(.17,.31,.042),
		clamp(low*.78+micro*.24,0.,1.));
	grass*=.96+.065*stripe;
	float d=min(min(line(p,vec2(16,2),vec2(68,2)),line(p,vec2(16,32),vec2(68,32))),
		min(line(p,vec2(16,2),vec2(16,32)),line(p,vec2(68,2),vec2(68,32))));
	d=min(d,line(p,vec2(42,2),vec2(42,32)));
	d=min(d,abs(length(p-vec2(42,17))-4.));
	for(int i=0;i<2;i++) {
		float x=i==0?16.:68.;
		float s=i==0?1.:-1.;
		d=min(d,line(p,vec2(x,10),vec2(x+s*5.,10)));
		d=min(d,line(p,vec2(x+s*5.,10),vec2(x+s*5.,24)));
		d=min(d,line(p,vec2(x+s*5.,24),vec2(x,24)));
		d=min(d,line(p,vec2(x,13),vec2(x+s*2.,13)));
		d=min(d,line(p,vec2(x+s*2.,13),vec2(x+s*2.,21)));
		d=min(d,line(p,vec2(x+s*2.,21),vec2(x,21)));
		if((p.x-x)*s>5.) d=min(d,abs(length(p-vec2(x+s*3.5,17))-3.));
		d=min(d,length(p-vec2(x+s*3.5,17))-.09);
	}
	d=min(d,length(p-vec2(42,17))-.14);
	for(int i=0;i<4;i++) {
		vec2 c=vec2(i<2?16.:68.,mod(float(i),2.)<.5?2.:32.);
		d=min(d,abs(length(p-c)-1.));
	}
	float aa=max(.003,min(.10,fwidth(d)*.65));
	float paint=1.-smoothstep(.062-aa,.062+aa,d);
	paint*=.88+.12*micro;
	ALBEDO=mix(grass,vec3(.78,.78,.58)*(.86+.14*low),paint);
	ROUGHNESS=.94;
}
""")
	var field = PlaneMesh.new()
	field.size = Vector2(52,30)
	mesh_at(root, field, turf, Vector3(42,.024,-17)).name = "Mown turf and paint"
	build_rail()
	build_goals()
	build_ball(park)

func vertex(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2, uv2: Vector2, c: Color) -> void:
	st.set_normal(n)
	st.set_uv(uv)
	st.set_uv2(uv2)
	st.set_color(c)
	st.add_vertex(p)

func face(st: SurfaceTool, pts: Array, uv: Array, uv2: Vector2, c: Color, n: Vector3) -> void:
	var order = [0,1,2] if (pts[1]-pts[0]).cross(pts[2]-pts[0]).dot(n)<0. else [0,2,1]
	for i in order: vertex(st,pts[i],n,uv[i],uv2,c)
	if pts.size()==4:
		order = [0,2,3] if (pts[1]-pts[0]).cross(pts[2]-pts[0]).dot(n)<0. else [0,3,2]
		for i in order: vertex(st,pts[i],n,uv[i],uv2,c)

func timber(st: SurfaceTool, a: Vector3, b: Vector3, h: float, w: float, c: Color) -> void:
	var axis=(b-a).normalized()
	var side=axis.cross(Vector3.UP).normalized()
	if side.length_squared()<.1: side=Vector3.BACK
	var up=side.cross(axis).normalized()
	var length=a.distance_to(b)
	var bevel=minf(.024,minf(h,w)*.20)
	var rings=[]
	var distances=[0.,bevel,length-bevel,length]
	var perimeter=[]
	for j in 4:
		var inset=bevel*.72 if j==0 or j==3 else 0.
		var hy=h*.5-inset
		var hz=w*.5-inset
		var r=bevel*.65
		var yz=[Vector2(-hy+r,-hz),Vector2(hy-r,-hz),Vector2(hy,-hz+r),
			Vector2(hy,hz-r),Vector2(hy-r,hz),Vector2(-hy+r,hz),
			Vector2(-hy,hz-r),Vector2(-hy,-hz+r)]
		var row=[]
		for q in yz: row.append(a+axis*distances[j]+up*q.x+side*q.y)
		rings.append(row)
		if j==1:
			var v=0.
			for k in 8:
				perimeter.append(v)
				v+=yz[k].distance_to(yz[(k+1)%8])
			perimeter.append(v)
	for j in 3:
		for k in 8:
			var l=(k+1)%8
			var p0=rings[j][k]; var p1=rings[j+1][k]
			var p2=rings[j+1][l]; var p3=rings[j][l]
			var n=(p1-p0).cross(p3-p0).normalized()
			var radial=(p0+p3)*.5-(a+axis*distances[j])
			if n.dot(radial)<0.: n=-n
			face(st,[p0,p1,p2,p3],[Vector2(distances[j],perimeter[k]),
				Vector2(distances[j+1],perimeter[k]),Vector2(distances[j+1],perimeter[k+1]),
				Vector2(distances[j],perimeter[k+1])],Vector2.ZERO,c,n)
	for j in [0,3]:
		var center=a if j==0 else b
		var n=-axis if j==0 else axis
		for k in 8:
			var p0=rings[j][k]; var p1=rings[j][(k+1)%8]
			var t0=p0-center; var t1=p1-center
			face(st,[center,p0,p1],[Vector2.ZERO,Vector2(t0.dot(up),t0.dot(side)),
				Vector2(t1.dot(up),t1.dot(side))],Vector2(1,0),c,n)

func rod(rows: Array, a: Vector3, b: Vector3, r: float) -> void:
	var d=b-a
	if d.length()<.0001: return
	var basis=Basis(Quaternion(Vector3.UP,d.normalized())).scaled_local(Vector3(2*r,d.length(),2*r))
	rows.append(Transform3D(basis,(a+b)*.5))

func rods(parent: Node3D, rows: Array, mat: Material, sides: int, label: String) -> void:
	var cyl=CylinderMesh.new()
	cyl.top_radius=.5
	cyl.bottom_radius=.5
	cyl.height=1.
	cyl.radial_segments=sides
	cyl.rings=1
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=cyl
	mm.instance_count=rows.size()
	for i in rows.size(): mm.set_instance_transform(i,rows[i])
	var node=MultiMeshInstance3D.new()
	node.name=label
	node.multimesh=mm
	node.material_override=mat
	parent.add_child(node)

func build_rail() -> void:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var washers=[]; var heads=[]
	var rng=RandomNumberGenerator.new()
	rng.seed=4351
	var corners=[Vector3(11,0,3),Vector3(73,0,3),Vector3(73,0,-34),Vector3(11,0,-34),Vector3(11,0,3)]
	for e in 4:
		var a=corners[e]; var b=corners[e+1]
		var count=ceili(a.distance_to(b)/3.)
		var side=(b-a).normalized().cross(Vector3.UP)
		for i in count:
			var p=a.lerp(b,float(i)/count)
			var q=a.lerp(b,float(i+1)/count)
			var c=Color(rng.randf(),rng.randf(),0)
			timber(st,p+Vector3.DOWN*.10,p+Vector3.UP*.89,.20,.20,c)
			for h in [.29,.78]:
				timber(st,p+Vector3.UP*h,q+Vector3.UP*h,.15,.12,
					Color(rng.randf(),rng.randf(),0))
				for s in [-1.,1.]:
					var base=p+Vector3.UP*h+side*s*.102
					rod(washers,base,base+side*s*.012,.039)
					rod(heads,base+side*s*.011,base+side*s*.031,.025)
	mesh_at(root,st.commit(),wood,Vector3.ZERO).name="Chamfered timber"
	rods(root,washers,solid(Color("#665039"),.70),12,"Rail washers")
	rods(root,heads,solid(Color("#bd9c69"),.48),6,"Rail bolts")

func build_goals() -> void:
	var frames=[]; var braces=[]; var net=[]; var clips=[]
	for end in [0,1]:
		var x=16. if end==0 else 68.
		var s=1. if end==0 else -1.
		var back=x-s*1.65
		var front_top=2.28
		for z in [-14.,-20.]:
			rod(frames,Vector3(x,.02,z),Vector3(x,front_top,z),.077)
			rod(braces,Vector3(x,front_top,z),Vector3(back,1.93,z),.031)
			rod(braces,Vector3(back,1.93,z),Vector3(back,.045,z),.031)
			rod(braces,Vector3(x,.045,z),Vector3(back,.045,z),.033)
			for h in [.16,2.16]:
				rod(clips,Vector3(x,h-.025,z),Vector3(x,h+.025,z),.082)
		rod(frames,Vector3(x,front_top,-14),Vector3(x,front_top,-20),.077)
		rod(braces,Vector3(back,1.93,-14),Vector3(back,1.93,-20),.028)
		rod(braces,Vector3(back,.045,-14),Vector3(back,.045,-20),.028)
		# The mesh hangs a little away from the frame under its own weight.
		var rear = func(u: float,v: float) -> Vector3:
			return Vector3(back-s*.15*sin(PI*u)*sin(PI*v),.05+v*1.88,-14.-6.*u)
		var roof = func(u: float,v: float) -> Vector3:
			return Vector3(lerpf(x,back,v),lerpf(front_top,1.93,v)-.08*sin(PI*u)*sin(PI*v),-14.-6.*u)
		for i in 25:
			var u=float(i)/24.
			for j in 4:
				rod(net,rear.call(u,float(j)/4.),rear.call(u,float(j+1)/4.),.009)
				rod(net,roof.call(u,float(j)/4.),roof.call(u,float(j+1)/4.),.009)
		for j in 9:
			var v=float(j)/8.
			for i in 6:
				rod(net,rear.call(float(i)/6.,v),rear.call(float(i+1)/6.,v),.009)
		for j in range(1,4):
			var v=float(j)/4.
			for i in 6:
				rod(net,roof.call(float(i)/6.,v),roof.call(float(i+1)/6.,v),.009)
		for z in [-14.,-20.]:
			for i in range(1,7):
				var u=float(i)/7.
				var xx=lerpf(x,back,u)
				var top=lerpf(front_top,1.93,u)
				rod(net,Vector3(xx,.05,z),Vector3(xx,top,z),.009)
			for j in range(1,9):
				var v=float(j)/9.
				rod(net,Vector3(x,lerpf(.05,front_top,v),z),
					Vector3(back,lerpf(.05,1.93,v),z),.009)
	rods(root,frames,solid(Color("#eee2bd"),.57),16,"Painted goal frames")
	rods(root,braces,solid(Color("#c7bd9b"),.71),10,"Goal supports")
	rods(root,net,solid(Color("#ab936c"),.86),6,"Knotted goal net")
	rods(root,clips,solid(Color("#978969"),.62),12,"Goal fittings")

func sorted_ring(points: Array, normal: Vector3) -> Array:
	var u=normal.cross(Vector3.UP).normalized()
	if u.length_squared()<.1: u=normal.cross(Vector3.RIGHT).normalized()
	var v=normal.cross(u).normalized()
	points.sort_custom(func(a,b): return atan2(a.dot(v),a.dot(u))<atan2(b.dot(v),b.dot(u)))
	return points

func panel_tri(st: SurfaceTool, a: Vector3,b: Vector3,c: Vector3, u: Vector2,v: Vector2,w: Vector2, col: Color) -> void:
	var pts=[a,b,c]; var tex=[u,v,w]
	var order=[0,1,2] if (b-a).cross(c-a).dot(a+b+c)<0. else [0,2,1]
	for i in order: vertex(st,pts[i],pts[i].normalized(),tex[i],Vector2.ZERO,col)

func panel(st: SurfaceTool, pts: Array, col: Color) -> void:
	var center=Vector3.ZERO
	for p in pts: center+=p
	center=center.normalized()
	pts=sorted_ring(pts,center)
	var radii=[.50,.89,.965,.985]
	var heights=[.2105,.2103,.2095,.2058]
	for side in pts.size():
		var a=pts[side]; var b=pts[(side+1)%pts.size()]
		for k in 6:
			var t0=float(k)/6.; var t1=float(k+1)/6.
			var e0=a.lerp(b,t0).normalized(); var e1=a.lerp(b,t1).normalized()
			var u0=side+t0; var u1=side+t1
			var p0=center.lerp(e0,radii[0]).normalized()*heights[0]
			var p1=center.lerp(e1,radii[0]).normalized()*heights[0]
			panel_tri(st,center*.2105,p0,p1,Vector2((u0+u1)*.5,0),Vector2(u0,radii[0]),Vector2(u1,radii[0]),col)
			for j in range(1,4):
				var p2=center.lerp(e0,radii[j]).normalized()*heights[j]
				var p3=center.lerp(e1,radii[j]).normalized()*heights[j]
				panel_tri(st,p0,p2,p3,Vector2(u0,radii[j-1]),Vector2(u0,radii[j]),Vector2(u1,radii[j]),col)
				panel_tri(st,p0,p3,p1,Vector2(u0,radii[j-1]),Vector2(u1,radii[j]),Vector2(u1,radii[j-1]),col)
				p0=p2; p1=p3

func build_ball(park) -> void:
	var old=park.wood.opening.get_node("Survey/Ball")
	ball=Node3D.new()
	ball.name="Leather ball"
	old.add_child(ball)
	ball.position.y=park.height(42.,.5)+.211
	var core=SphereMesh.new()
	core.radius=.2057
	core.height=.4114
	core.radial_segments=48
	core.rings=24
	mesh_at(ball,core,solid(Color("#51422e"),.9),Vector3.ZERO)
	var phi=(1.+sqrt(5.))*.5
	var verts=[]
	for a in [-1.,1.]:
		for b in [-phi,phi]:
			verts.append(Vector3(0,a,b).normalized())
			verts.append(Vector3(a,b,0).normalized())
			verts.append(Vector3(b,0,a).normalized())
	var edge=verts[0].distance_to(verts[1])
	for a in verts:
		for b in verts:
			if a.distance_to(b)>.01: edge=minf(edge,a.distance_to(b))
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in verts.size():
		var pent=[]
		for j in verts.size():
			if absf(verts[i].distance_to(verts[j])-edge)<.01:
				pent.append((verts[i]*2.+verts[j]).normalized())
		panel(st,pent,Color("#302d28"))
	for i in verts.size():
		for j in range(i+1,verts.size()):
			if absf(verts[i].distance_to(verts[j])-edge)>.01: continue
			for k in range(j+1,verts.size()):
				if absf(verts[i].distance_to(verts[k])-edge)>.01 or absf(verts[j].distance_to(verts[k])-edge)>.01: continue
				var tri=[verts[i],verts[j],verts[k]]
				var hex=[]
				for n in 3:
					var a=tri[n]; var b=tri[(n+1)%3]
					hex.append((a*2.+b).normalized())
					hex.append((b*2.+a).normalized())
				panel(st,hex,Color("#dfcaa0"))
	var leather=material("""
shader_type spatial;
render_mode diffuse_burley;
varying vec3 local_pos;
void vertex() { local_pos=VERTEX; }
float hash(vec3 p) { return fract(sin(dot(p,vec3(17.1,61.7,124.3)))*43758.5453); }
void fragment() {
	float pore=hash(floor(local_pos*950.));
	float wear=.5+.5*sin(local_pos.x*75.+sin(local_pos.z*56.)*3.)*sin(local_pos.y*68.+local_pos.z*28.);
	float dirt=(1.-smoothstep(-.19,.005,local_pos.y))*(.18+.28*wear);
	vec3 c=pow(COLOR.rgb,vec3(2.2))*(.94+.075*pore+.06*wear);
	c=mix(c,vec3(.23,.13,.055),dirt);
	float edge=smoothstep(.94,.985,UV.y);
	c*=1.-edge*.24;
	float stitch=(1.-smoothstep(.010,.025,abs(UV.y-.895)))*
		(1.-smoothstep(.29,.38,abs(fract(UV.x*5.)-.5)));
	ALBEDO=mix(c,c*1.22+vec3(.055,.036,.016),stitch*.48);
	ROUGHNESS=.67+.17*pore;
}
""")
	mesh_at(ball,st.commit(),leather,Vector3.ZERO).name="Stitched panels"
