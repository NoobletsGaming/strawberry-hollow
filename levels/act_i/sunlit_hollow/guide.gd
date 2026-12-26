extends RefCounted
## Keep the invitation's surveyed position, glint and story visibility.
## Hinge the four wings about the thorax, with a softer hindwing stroke.
var body := Node3D.new()
var wings := []
var previous := {}
var last := Vector3.ZERO
var elapsed := 0.
var heading := -PI*.5

func setup(actor):
	for part in actor.get_children():
		if str(part.name).begins_with("Part"):previous[part]=part.visible
	body.name="OrchardGuide"
	actor.add_child(body)
	last=actor.global_position
	oval(Vector3.ZERO,Vector3(.037,.042,.187),Color("#592318"))
	oval(Vector3(0.,.008,-.075),Vector3(.049,.051,.062),Color("#47201a"))
	for side in [-1.,1.]:
		var p=Vector3(.012*side,.016,-.082)
		for j in 7:
			var t=(j+1)/7.
			var tip=Vector3(side*(.013+.054*t),.016+.058*t*t,-.081-.057*t)
			var m=oval((tip+p)*.5,Vector3(.0035,.0035,tip.distance_to(p)*1.31),Color("#391c1a"))
			m.basis=Basis.looking_at(tip-p)*Basis.from_scale(m.scale)
			p=tip
		oval(p,Vector3.ONE*.01,Color("#ffb23c"))
		for back in [true,false]:
			var wing=MeshInstance3D.new()
			wing.mesh=panel(side,back)
			wing.position=Vector3(side*.009,0.,.024 if back else -.022)
			body.add_child(wing)
			wings.append([wing,side,back])

func oval(p,size,tint):
	var shape=SphereMesh.new()
	shape.radial_segments=16
	shape.rings=9
	shape.radius=.5
	shape.height=1.
	var node=MeshInstance3D.new()
	node.mesh=shape
	node.position=p
	node.scale=size
	node.material_override=StandardMaterial3D.new()
	node.material_override.albedo_color=tint
	body.add_child(node)
	return node

func panel(side,back):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 17:
		var r=i/16.
		for j in 49:
			var t=j/48.
			var sweep=sin(PI*t)
			var width=pow(maxf(.001,sweep),.73)
			var lobe=1.+.021*cos(t*10.*PI)
			var x=(.12-.12*cos(TAU*t)) if back else (.15-.15*cos(TAU*t))
			var z=(.076+.108*sin(TAU*t-.74)) if back else (-.068+.132*sin(TAU*t+.54))
			if back:x*=.92
			var pos=Vector3(x*side,.028*width+.014*sin(TAU*t)+(.0 if back else .009),z)*r*lobe
			st.set_normal(Vector3(-side*.35*r,1.,.24*sin(TAU*t)).normalized())
			st.set_uv(Vector2(t,r))
			st.add_vertex(pos)
			if i and j:
				for k in [-50,-49,0,-50,0,-1]:st.add_index(i*49+j+k)
	var mat=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.shader.code="""shader_type spatial;
render_mode cull_disabled;
void fragment(){
 float r=UV.y;
 float v=UV.x*11.+.19*sin(r*3.8+UV.x*8.);
 float vein=1.-smoothstep(.007,.057,abs(fract(v)-.5));
 float rim=smoothstep(.75,.88,r+.03*sin(TAU*v));
 vec3 gold=mix(vec3(.83,.122,.012),vec3(1.,.59,.053),smoothstep(.16,.81,r));
 vec3 pigment=mix(gold,vec3(.131,.032,.023),max(rim,.51*vein));
 float spots=length(vec2(fract(v)-.04,(r-.858)*4.8));
 pigment=mix(pigment,vec3(1.,.89,.52),1.-smoothstep(.085,.19,spots));
 if(!FRONT_FACING) NORMAL=-NORMAL;
 ALBEDO=pigment;
 BACKLIGHT=pigment*.54;
 EMISSION=pigment*.36;
 ROUGHNESS=.68;
}"""
	st.set_material(mat)
	return st.commit()

func show_guide(enabled):
	body.visible=enabled
	for part in previous:part.visible=false if enabled else previous[part]

func update(trail,delta):
	var pos=trail.butterfly.global_position
	var dir=pos-last
	last=pos
	dir.y=0.
	if dir.length_squared()>.000018:
		heading=lerp_angle(heading,atan2(-dir.x,-dir.z),1.-exp(-delta*4.8))
	elapsed+=delta
	var beat=elapsed*16.+.39*sin(elapsed*4.5)
	body.rotation=Vector3(.85+.094*sin(beat),heading,.14*sin(beat*.42))
	for w in wings:
		w[0].rotation.z=w[1]*(.49+.53*sin(beat-(.31 if w[2] else 0.)))
