extends Node3D
## Cosmetic layer in survey metres. Shared by the arrival and the playable garden.
const DIR = "res://levels/act_i/sunlit_hollow/"
const UP = Vector3.UP
var rng = RandomNumberGenerator.new()
var winds = []
var wood = {}
var phase = 0.
var petals = SurfaceTool.new()
var leaves = SurfaceTool.new()
var mulch = SurfaceTool.new()

func height(_x,_z):
	return 0.

func _process(delta):
	phase += delta
	for m in winds:
		m.set_shader_parameter("phase",phase)

func material(code):
	var m = ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	return m

const GRAIN = """
varying vec3 w;
void vertex(){ w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
float hash(vec2 p){vec3 a=fract(p.xyx*.1031);a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);}
float noise2(vec2 p){
 vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
"""
func paint(house):
	var shader = Shader.new()
	shader.code = "shader_type spatial;"+GRAIN+"""
uniform vec3 tint:source_color;
uniform float deck;
uniform float boards;
void fragment(){
 vec2 uv=vec2(w.x+w.z,w.y+w.z*.13);
 if(deck>.5) uv=vec2(w.z,w.x+w.y);
 float n=noise2(uv*vec2(2.,19.));
 float grain=noise2(uv*vec2(5.,114.)+n*1.8);
 float strip=fract((w.y+.003)*6.25);
 float seam=mix(1.,.77+.23*smoothstep(0.,.055+fwidth(strip),strip),boards);
 float shelter=1.-.19*smoothstep(2.08,2.8,w.y)*(1.-smoothstep(2.8,3.25,w.y));
 float corner=mix(1.,.66+.34*smoothstep(.06,.58,w.z),deck*step(-.01,w.z));
 float shade=.72+.28*smoothstep(-.45,.35,w.y);
 float fade=1.-smoothstep(.005,.035,length(fwidth(uv)));
 float ao=1.;
 if(w.z>-.04 && w.y<2.94 && w.z<2.69){
  ao*=.61+.39*smoothstep(.01,1.3,w.z);
  if(w.y<.1){
   float delta=min(length(w.xz-vec2(.78,.8)),length(w.xz-vec2(1.95,1.35))*2.);
   ao*=.42+.58*smoothstep(.05,.63,delta);
   ao*=.59+.41*smoothstep(.12,.81,length((w.xz-vec2(-2.43,1.))*vec2(.46,1.)));
   ao*=.49+.51*smoothstep(.04,.418,length(vec2(min(abs(abs(w.x)-1.6),abs(abs(w.x)-4.75)),w.z-1.88)));
  }else{
   ao*=.65+.35*smoothstep(0.,.35,w.y);
   ao*=.76+.24*smoothstep(.0,.3,abs(abs(w.x-3.)-.698));
  }
 }
 if(w.z>0. && w.z<.24 && w.y<2.61){
  ao*=.63+.37*smoothstep(.039,.39,length(w.xy-vec2(2.05,1.65)));
  ao*=.64+.36*smoothstep(.098,.39,length(w.xy-vec2(4.17,1.32)));
 }
 float wear=.86+.2*n+.14*fade*(grain-.5);
 ALBEDO=tint*wear*seam*shelter*shade*corner*ao;
 ROUGHNESS=.77;
}
"""
	for node in house.get_node("Exterior").find_children("*","MeshInstance3D",true,false):
		var key = String(node.name)
		if key in ["Glass","Metal","MetalEdge","Dark"]:continue
		var src=node.get_active_material(0)
		if not src is StandardMaterial3D:continue
		var m=ShaderMaterial.new()
		m.shader=shader
		var col=src.albedo_color
		if key.begins_with("Butter"):col=Color("f1cf99") if key=="Butter" else Color("ffe5b9")
		if key.begins_with("Shingle"):col=Color("465378") if key=="Shingle" else Color("536491")
		if key.begins_with("Sage"):col=Color("63856a") if key=="Sage" else Color("42675a")
		m.set_shader_parameter("tint",col)
		m.set_shader_parameter("deck",1. if key.begins_with("Timber") else 0.)
		m.set_shader_parameter("boards",1. if key.begins_with("Butter") else 0.)
		node.material_override=m

func blade(s,a,b,width,c,normal=UP):
	var d=b-a
	var side=d.cross(normal).normalized()*width
	var mid=a+d*.52+normal*width*.44
	var l=a+d*.43-side
	var r=a+d*.43+side
	for v in [a,l,mid,l,b,mid,b,r,mid,r,a,mid]:
		s.set_color(c*(.66 if v==a else (1.14 if v==b else .94)))
		s.set_normal((normal+(v-mid).normalized()*.42).normalized())
		s.add_vertex(v)

func radial(a):
	return Vector3(cos(a),0,sin(a))

func pick(list):
	return Color(list[rng.randi_range(0,list.size()-1)])

func floret(p,r,c):
	for j in 5:
		var d=radial(j*TAU/5.+p.x)
		blade(petals,p,p+(d+UP*.26)*r,r*.48,c,(UP+d*.45).normalized())
	blade(petals,p+UP*.008,p+UP*.008+Vector3.RIGHT*r*.4,.012,Color("ffc74d"))

func bush(p,r,flowers):
	prop(self,p+UP*r*.24,Vector3(r*1.65,r*1.05,r*1.59),"395329",true)
	var greens=["345a39","537b36","769c43","98b848","49743a","7a9836"]
	for i in 245:
		var d=radial(i*2.4)
		var h=rng.randf_range(.04,1.)
		var v=(d*sqrt(1.-h*h)+UP*h)*r*rng.randf_range(.57,1.08)
		var a=p+v*.77
		blade(leaves,a,p+v+d*.072,.032+r*.043,pick(greens)*(.54+h*.59),(UP+d*.65).normalized())
	for i in flowers:
		var d=radial(i*2.4)
		var q=p+(UP*rng.randf_range(.73,1.02)+d*rng.randf_range(.25,.76))*r
		var col=pick(["e9698a","ffb4be","fff1da","d64670"])
		for j in 13:
			var u=j/13.
			floret(q+radial(j*2.4)*sqrt(u)*.108+UP*(.09-u*.09),.048,col)


func finish(s,label,wind):
	var mi=MeshInstance3D.new()
	mi.name=label
	mi.mesh=s.commit()
	var mat=material("""shader_type spatial;
render_mode cull_disabled;
uniform float phase;
uniform float sway;
void vertex(){
 vec3 p=VERTEX;
 float f=sin(phase*1.48+p.z*2.+p.x*1.7)+.2*sin(phase*3.7+p.y*5.);
 VERTEX.x+=sway*f*smoothstep(-.43,.24,p.y);
}
void fragment(){
 ALBEDO=pow(COLOR.rgb,vec3(1.86));
 ROUGHNESS=.81;
 BACKLIGHT=COLOR.rgb*.105;
}
""")
	mat.set_shader_parameter("sway",wind)
	winds.append(mat)
	mi.material_override=mat
	add_child(mi)

func earth(p,r):
	for j in 20:
		for v in [p,p+radial(j*TAU/20.)*r,p+radial((j+1)*TAU/20.)*r]:
			mulch.set_normal(UP)
			mulch.set_color(Color("3d3023") if v==p else Color("806038"))
			mulch.add_vertex(v+UP*(.022 if v==p else -.028))

func roses():
	for s in [petals,leaves,mulch]:
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for bed in [[-3.23,1.55,2.46,2.46],[4.25,5.15,2.49,2.49],[5.43,5.43,-7.95,.55],[-5.45,-5.45,-7.9,.45],[-4.8,4.8,-8.5,-8.5],[-14.6,-14.6,-1.,8.],[-1.24,1.13,5.81,6.08],[-2.03,-1.85,3.23,5.49],[4.48,5.34,3.06,3.2],[-28.,-22.,10.7,10.7],[-15.,-13.75,8.8,10.6]]:
		var a=Vector3(bed[0],-.45,bed[2])
		var b=Vector3(bed[1],-.45,bed[3])
		var n=ceili(a.distance_to(b)/.39)
		for i in n+1:
			var q=a.lerp(b,float(i)/n)+radial(i*2.4)*.097
			if q.x < -10.:q.y=0.
			if q.x > -5. and q.x < -2. and Vector2((q.x+8.)/6.,(q.z-6.)/5.5).length()<1.07:continue
			var r=rng.randf_range(.41,.65)
			if q.z>2. and q.x>0.:r*=.85
			earth(q,r*1.22)
			bush(q,r,7 if i%5 in [0,1,2] else 0)
			for j in 7:
				var pt=q+radial(j*2.4)*r*1.15
				for k in 7:
					blade(leaves,pt,pt+radial(k)*.094+UP*rng.randf_range(.06,.22),.021,pick(["9baa38","49713b","78a345"]))
				if j%3==0:floret(pt+UP*.15,.036,Color("fff0ad"))
	# Climbers keep clear of the shutter openings and the door.
	for x in [-4.71,-1.61,4.76]:
		for j in 73:
			var h=j*.035
			var q=Vector3(x+.092*sin(h*4.),h,1.974+.027*cos(h*5.))
			blade(leaves,q,q+Vector3(.15*cos(j*2.4),.095,.08*sin(j*2.4)),.053,pick(["396334","628236","91ad4f"]),Vector3.BACK)
			if j%12==3:
				for k in 5:floret(q+radial(k)*.064+Vector3.BACK*.07,.055,Color("ffac9e"))
	finish(leaves,"RoseLeaves",.017)
	finish(petals,"Petals",.019)
	finish(mulch,"LeafMould",0.)


# The imported ceramic cap and the soil were both at 340 mm. Remove only
# the flat lid on this instance. The original rolled rim wraps around the soil.
func open_hydrangea_pot(pot: Node3D) -> void:
	var ceramic: MeshInstance3D
	var soil: MeshInstance3D
	for part in pot.find_children("*", "MeshInstance3D", true, false):
		if "Glazed stoneware" in String(part.name):
			ceramic = part
		elif "Woven basket" in String(part.name):
			soil = part
	if not ceramic or not soil:
		return
	var source := ceramic.mesh
	var surfaces := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = surfaces[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = surfaces[Mesh.ARRAY_INDEX]
	var keep := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		if absf(vertices[a].y - 0.34) < 0.0001 and absf(vertices[b].y - 0.34) < 0.0001 and absf(vertices[c].y - 0.34) < 0.0001:
			continue
		keep.append(a)
		keep.append(b)
		keep.append(c)
	if keep.size() == indices.size():
		return
	surfaces[Mesh.ARRAY_INDEX] = keep
	var vessel := ArrayMesh.new()
	vessel.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surfaces)
	vessel.surface_set_material(0, source.surface_get_material(0))
	ceramic.mesh = vessel
	# Sink the disk inside the rolled rim, widening it to tuck under the inner lip.
	soil.position.y -= 0.016
	soil.scale = Vector3(1.06, 1.0, 1.06)



func build(opening):
	rng.seed=71352
	var survey=opening.get_node("Survey")
	var house=survey.get_node("House")
	paint(house)
	open_hydrangea_pot(house.get_node("Pot"))
	# Keep the original glazed pot and replace the ball-shaped flower heads.
	for part in house.get_node("Pot").find_children("*","MeshInstance3D",true,false):
		if "Hydrangea " in String(part.name):
			part.hide()
	roses()
	finishes(opening,survey)
	var bark=material("shader_type spatial;"+GRAIN+"""
void fragment(){
 float n=noise2(UV*vec2(12.,2.5)+noise2(UV*4.)*.9)*.68+noise2(UV*vec2(42.,6.))*.32;
 ALBEDO=mix(vec3(.076,.027,.019),vec3(.31,.133,.059),n);
 ROUGHNESS=.87;
}
""")
	wood.back_bark=bark
	load(DIR+"blossom.gd").new().build(self)
	var cherry=get_node("FloweringTree")
	cherry.position=Vector3(-5.07,.183,3.25)
	cherry.scale=Vector3(.66,1.05,.71)
	house.get_node("GardenBoughs").hide()
	for pt in [Vector3(-14.7,-.04,3),Vector3(-23,-.04,9.05),Vector3(-30,-.04,9.6),Vector3(6.9,-.34,-9.5)]:
		var tree=cherry.duplicate()
		add_child(tree)
		tree.position=pt
		tree.rotation.y=pt.x
		tree.scale=Vector3.ONE*rng.randf_range(.81,1.14)
	load(DIR+"paving.gd").new().build(opening)
	garden_gate(opening)
	fit_joinery()



func prop(host,p,size,c,round_shape=false):
	var obj=MeshInstance3D.new()
	var m=StandardMaterial3D.new()
	m.albedo_color=Color(c)
	m.roughness=.74
	if round_shape:
		obj.mesh=SphereMesh.new()
	else:
		obj.mesh=BoxMesh.new()
	obj.material_override=m
	obj.position=p
	obj.scale=size
	host.add_child(obj)
	return obj

func finishes(opening,survey):
	var grit=material("shader_type spatial;"+GRAIN+"""
void fragment(){
 float n=noise2(w.xz*3.)*.45+noise2(w.xz*14.)*.3+noise2(w.xz*68.)*.25;
 ALBEDO=mix(vec3(.215,.094,.048),vec3(.68,.39,.165),n);
 ROUGHNESS=.96;
}
""")
	for group in ["GardenSpur","Walk"]:
		for part in survey.get_node(group).get_children():
			if part is MeshInstance3D and part.position.y<.2:
				part.material_override=grit
	# Circular soil pocket with a low soldier course around the flowering cherry.
	prop(self,Vector3(-5.07,.169,3.25),Vector3(2.18,.074,2.18),"54311f",true)
	for i in 26:
		var a=i*TAU/26.
		var stone=prop(self,Vector3(-5.07,.19,3.25)+radial(a)*1.07,Vector3(.14,.105,.248),"b69476" if i%3 else "a67f62")
		stone.rotation.y=-a
	# Coir mat and double woven border stay below the moving door.
	prop(self,Vector3(3,.016,.59),Vector3(1.34,.022,.7),"825131")
	prop(self,Vector3(3,.029,.59),Vector3(1.25,.006,.61),"bb884b")
	for j in 22:
		prop(self,Vector3(2.43+j*.054,.033,.59),Vector3(.011,.004,.51),"9a6b39")
	# Trim follows the original animated vehicle pivots.
	load(DIR+"motorcar.gd").new().build(opening.stage.car)
	dress_truck(opening.stage.truck)
	var contact=MeshInstance3D.new()
	contact.name="UnderbodyShade"
	var plane=PlaneMesh.new()
	plane.size=Vector2(2.73,4.95)
	contact.mesh=plane
	contact.position.y=.021
	contact.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact.material_override=material("""shader_type spatial;
render_mode unshaded,depth_draw_never;
void fragment(){
 vec2 p=abs(UV-.5);
 ALBEDO=vec3(.028,.016,.012);
 float floor_shadow=1.-smoothstep(.245,.5,max(p.x,p.y));
 float wheel_shadow=1.-smoothstep(.018,.137,length((p-vec2(.31,.25))*vec2(1.,1.65)));
 ALPHA=min(.77,.54*floor_shadow+.41*wheel_shadow);
}
""")
	opening.stage.car.add_child(contact)

func dress_truck(host):
	coach(host)
	for side in [-1.,1.]:
		for end in [-1.,1.]:
			prop(host,Vector3(side*1.152,.35,end*1.76),Vector3(.08,.405,.405),"ad9f86",true)
			prop(host,Vector3(side*1.186,.35,end*1.76),Vector3(.041,.24,.24),"ded0aa",true)
			prop(host,Vector3(side*.777,.76,end*2.785),Vector3(.24,.24,.12),"bd492c" if end>0 else "fff2b8",true)
		prop(host,Vector3(side*1.055,1.415,-2.),Vector3(.025,.397,.78),"47636a")
		prop(host,Vector3(side*1.05,1.28,-2.44),Vector3(.29,.15,.19),"394b4c",true)
		prop(host,Vector3(0,.47,side*2.78),Vector3(1.9425,.14,.12),"8b8880")
	for j in 4:
		prop(host,Vector3(0,.61+.076*j,-2.781),Vector3(.83,.04,.056),"383f40")

func garden_gate(opening):
	var gate=opening.get_node("NaturalBoundaries/GardenEdge")
	var oak=material("shader_type spatial;"+GRAIN+"""
void fragment(){
 vec2 p=vec2(w.x+w.z,w.y);
 float f=noise2(p*vec2(12.,2.));
 float n=noise2(p*vec2(50.,4.)+f*1.6);
 ALBEDO=mix(vec3(.18,.066,.022),vec3(.58,.284,.081),.48*f+.52*n)*(.62+.38*smoothstep(-.3,.53,w.y));
 ROUGHNESS=.78;
}
""")
	for item in gate.get_children():
		if item is MeshInstance3D:item.material_override=oak
	# The survey rail and latch line are fixed. Boards overlap the lower crosspiece.
	for x in [5.4,7.8]:
		prop(self,Vector3(x,-.22,-6.),Vector3(.205,.49,.205),"684226")
		prop(self,Vector3(x,1.321,-6.),Vector3(.263,.071,.263),"aa6531")
		prop(self,Vector3(x,1.39,-6.),Vector3(.19,.153,.19),"ba7837",true)
	for i in 13:
		var x=5.59+i*.168
		var h=1.045+.21*sin(PI*i/12.)
		prop(self,Vector3(x,(h+.108)/2.,-6.),Vector3(.156,h-.108,.11),"a96c3c").material_override=oak
	for side in [-1.,1.]:
		var z=-6.+side*.094
		for y in [.38,.83]:
			prop(self,Vector3(5.72,y,z),Vector3(.54,.075,.036),"43362c")
			for x in [5.56,5.85]:
				prop(self,Vector3(x,y,z+side*.021),Vector3(.04,.04,.034),"b59656",true)
		prop(self,Vector3(7.49,.83,z),Vector3(.18,.19,.049),"513924")
		prop(self,Vector3(7.49,.83,z+side*.062),Vector3(.093,.093,.105),"bc9650",true)
	# Earth below the private path meets the cut beside the foundation.
	prop(self,Vector3(6.6,-.206,-5.),Vector3(1.19,.548,12.),"765033")
	prop(self,Vector3(5.88,-.206,1.),Vector3(1.49,.548,1.19),"765033")


	# The second survey sapling belongs beside the path, below the bedroom sightline.
	var plum=get_node("FloweringTree").duplicate()
	add_child(plum)
	plum.position=Vector3(7.56,-.08,-4.65)
	plum.scale=Vector3(.307,.68,.315)
	var street=opening.get_node("Survey/ResidentialGate")
	for rail in street.get_children():
		if rail is MeshInstance3D:rail.material_override=oak
	for x in [-63.,-57.]:
		prop(self,Vector3(x,1.83,0),Vector3(.54,.11,.54),"c9ab7c")
		prop(self,Vector3(x,2.,0),Vector3(.28,.28,.28),"91602e",true)
		for j in 7:
			prop(self,Vector3(x,1.15,-.38-j*.425),Vector3(.062,.88,.062),"604027")
	# Break the bare end walls of the survey cottages along the street.
	for site in [Vector2(-39,7),Vector2(-29,7),Vector2(-19,7),Vector2(-45,-1),Vector2(-32,-4),Vector2(-20,-6)]:
		var p=Vector3(site.x+3.018,1.72,site.y)
		for sign_ in [-1.,1.]:
			var q=p+Vector3.BACK*sign_*1.28
			prop(self,q,Vector3(.088,1.48,1.31),"ffe1b5")
			prop(self,q+Vector3.RIGHT*.061,Vector3(.047,1.27,1.09),"516568")
			prop(self,q+Vector3.RIGHT*.095,Vector3(.04,1.27,.063),"edcc98")
			prop(self,q+Vector3.RIGHT*.094,Vector3(.035,.066,1.14),"edcc98")
			prop(self,q+Vector3(.081,-.745,0),Vector3(.27,.12,1.55),"9d623e")
			for k in [-1.,1.]:
				prop(self,q+Vector3(.052,0,k*.83),Vector3(.079,1.44,.315),"657457")
		prop(self,p+Vector3(.016,-1.54,0),Vector3(.15,.38,6.05),"906149")
		prop(self,p+Vector3(-3.99,2.642,-1.32),Vector3(.58,1.87,.68),"975b42")
		prop(self,p+Vector3(-3.99,3.57,-1.32),Vector3(.72,.18,.8),"75432e")



# Sample a rounded cuboid by projecting each face's border onto a fillet.
# The extents and parents remain those of the staged vehicle.
func coachwork(size:Vector3,r:float):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner=size*.5-Vector3.ONE*r
	for axis in 3:
		var u=(axis+1)%3
		var v=(axis+2)%3
		for side in [-1.,1.]:
			var grid=[]
			for k in [u,v]:
				var t=[]
				for j in 5:t.append(-size[k]*.5+r*j*.25)
				for j in 5:t.append(inner[k]+r*j*.25)
				grid.append(t)
			for i in 9:
				for j in 9:
					for idx in ([0,2,1,1,2,3] if side>0 else [0,1,2,1,3,2]):
						var p=Vector3.ZERO
						p[axis]=side*size[axis]*.5
						p[u]=grid[0][i+(idx%2)]
						p[v]=grid[1][j+(idx>>1)]
						var centre=p.clamp(-inner,inner)
						var normal=(p-centre).normalized()
						st.set_normal(normal)
						st.add_vertex(centre+normal*r)
	return st.commit()

func coach(host):
	var paint=StandardMaterial3D.new()
	paint.albedo_color=Color("dfb675")
	paint.roughness=.38
	for part in host.get_children():
		if not part is MeshInstance3D or not part.mesh is BoxMesh:continue
		var size=part.mesh.size
		if size.z<.1:continue
		part.mesh=coachwork(size,.086)
		if size.y<1.9:part.material_override=paint
	for side in [-1.,1.]:
		for i in 5:
			prop(host,Vector3(side*1.053,1.06+i*.354,.6),Vector3(.028,.039,3.58),"bb9c70")

# Geometry is baked in metres against the unmodified survey. The five streams
# carry painted wood, metalwork, masonry, leaves and glass, in that order.
func fit_joinery():
	var f=FileAccess.open(DIR+"hillside.bin",FileAccess.READ)
	if not f:
		push_error("Missing house joinery at "+DIR+"hillside.bin")
		return
	var finish=Shader.new()
	finish.code="""shader_type spatial;
render_mode cull_disabled;
uniform int kind;
uniform float phase;
varying vec3 at;
float hash21(vec2 p){
 vec3 a=fract(p.xyx*.1031); a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);
}
float grain(vec2 p){
 vec2 i=floor(p), t=fract(p); t=t*t*(3.-2.*t);
 return mix(mix(hash21(i),hash21(i+vec2(1,0)),t.x),mix(hash21(i+vec2(0,1)),hash21(i+1.),t.x),t.y);
}
void vertex(){
 at=VERTEX;
 if(kind==3){
  float flex=sin(phase*1.95+VERTEX.z*2.1+VERTEX.x*1.76)*.007;
  VERTEX.xz+=vec2(flex,flex*.52);
 }
}
void fragment(){
 vec2 uv=UV;
 vec2 p=at.xy+at.z*vec2(.638,.401);
 float broad=grain(p*3.35);
 float n=grain(uv*vec2(4.,24.));
 float fine=grain(uv*vec2(11.,146.)+n*2.55);
 float fade=1.-smoothstep(.002,.021,length(fwidth(uv)));
 float occlusion=.77+.23*smoothstep(-.39,.41,at.y);
 if(at.z>0. && at.z<2.4 && at.y<2.73 && abs(at.x)<5.2){
  occlusion*=.63+.37*smoothstep(0.,.65,at.z);
  occlusion*=1.-.22*smoothstep(2.2,2.73,at.y);
 }
 float tint=.82+.17*broad+.15*n+fade*.22*(fine-.5);
 if(kind==2)tint=.72+.28*broad+.33*grain(p*36.);
 if(kind==3){tint=.86+.28*broad;BACKLIGHT=COLOR.rgb*.22;}
 ALBEDO=COLOR.rgb*tint*occlusion;
 ROUGHNESS=kind==1?.46:.79;
 METALLIC=kind==1?.29:0.;
 if(kind==4){EMISSION=COLOR.rgb*.54;ROUGHNESS=.24;}
}
"""
	for kind in 5:
		var arrays=[]
		arrays.resize(Mesh.ARRAY_MAX)
		for entry in [[Mesh.ARRAY_VERTEX,3],[Mesh.ARRAY_NORMAL,3],[Mesh.ARRAY_COLOR,4],[Mesh.ARRAY_TEX_UV,2],[Mesh.ARRAY_INDEX,1]]:
			var length=f.get_32()
			if not length:continue
			var data=f.get_buffer(length)
			if entry[1]==1:arrays[entry[0]]=data.to_int32_array()
			elif entry[1]==3:arrays[entry[0]]=data.to_vector3_array()
			else:
				var floats=data.to_float32_array()
				if entry[1]==4:
					var colors=PackedColorArray()
					colors.resize(floats.size()/4)
					for i in colors.size():colors[i]=Color(floats[i*4],floats[i*4+1],floats[i*4+2])
					arrays[entry[0]]=colors
				else:
					var tex=PackedVector2Array()
					tex.resize(floats.size()/2)
					for i in tex.size():tex[i]=Vector2(floats[i*2],floats[i*2+1])
					arrays[entry[0]]=tex
		if arrays[Mesh.ARRAY_VERTEX]==null:continue
		var obj=MeshInstance3D.new()
		obj.mesh=ArrayMesh.new()
		obj.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var mat=ShaderMaterial.new()
		mat.shader=finish
		mat.set_shader_parameter("kind",kind)
		if kind==3:winds.append(mat)
		obj.material_override=mat
		obj.name=["Joinery","Tin","Firebrick","Geraniums","Lights"][kind]
		add_child(obj)
