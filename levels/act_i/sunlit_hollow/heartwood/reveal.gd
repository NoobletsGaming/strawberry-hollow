extends RefCounted
## Local relief for the two framing oaks and the fallen tree. Use each parent
## mesh's space, so that the relief moves with the art when the path changes.
var wood: ShaderMaterial
var growth: SurfaceTool
var blade: SurfaceTool
var count := 0
var leaf_count := 0
var rng := RandomNumberGenerator.new()

func build(host):
	rng.seed = 24095
	wood = ShaderMaterial.new()
	wood.shader = Shader.new()
	wood.shader.code = """shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
varying vec3 p;
void vertex(){p=VERTEX;}
void fragment(){
 vec2 uv = UV;
 float h = texture(grain,vec2(uv.y*.68,uv.x*.23)).r;
 float g = smoothstep(.006,.24,h);
 float v = uv.y+.026*sin(uv.x*13.+uv.y*8.)+.027*g;
 float streak = texture(grain,vec2(v*1.24,uv.x*.26)).g;
 float fine = texture(grain,vec2(v*2.88,uv.x*.77)).r;
 float strand = v*6.+.28*sin(uv.x*9.+uv.y*8.)+.17*g;
 float inner = abs(fract(strand)-.5);
 float cut = (1.-smoothstep(.012,.078,inner))*smoothstep(.22,.73,g);
 float slope = smoothstep(.03,.88,COLOR.g);
 float fissure = abs(fract(1.94*v+.074*sin(uv.x*7.)+.07*g)-.5);
 float edge = exp(-abs(fissure-.087)*34.);
 float channel = (1.-smoothstep(.018,.071,fissure))*(.21+.58*g);
 float fleck=texture(grain,vec2(v*1.44,uv.x*.94)).r;
 float kink=smoothstep(.18,.48,fleck)*smoothstep(.19,.47,streak);
 vec3 base = mix(vec3(.113,.038,.016),vec3(.445,.205,.078),clamp(.28*g+.44*streak+.48*fine+.28*COLOR.r,0.,1.));
 base *= mix(.51,1.14,slope)*(.84+.21*g+.18*COLOR.r-.23*cut-.68*channel+.128*edge-.19*kink+.11*fleck);
 // Dry, overlapping chips vary in length and collect towards exposed ridges.
 vec2 chip_uv = vec2(uv.x*8.6,v*19.)+vec2(.16*sin(v*72.),.27*sin(uv.x*11.));
 chip_uv.x+=floor(chip_uv.y)*.37;
 vec2 cell = fract(chip_uv);
 float key=fract(52.982*fract(dot(floor(chip_uv),vec2(.06711,.00584))));
 float feather=.23*g+.17*fleck-.10;
 float distance_to_lip=abs(cell.y-.5)-(.14+.22*key+feather)*sin(PI*cell.x);
 float flake=(1.-smoothstep(-.018,.045,distance_to_lip))*smoothstep(.27,.78,key)*slope;
 float shadow=exp(-abs(distance_to_lip-.025)*29.)*smoothstep(.27,.78,key)*slope;
 base*=1.-.30*shadow-.18*cut;
 base=mix(base,vec3(.54,.254,.097)*(.69+.42*fine),flake*(.26+.39*cell.x));
 base = mix(base,vec3(.48,.229,.087)*(.79+.33*g),COLOR.b*.8);
 base *= .48+.52*smoothstep(.005,.22,p.y);
 float lip=abs(fract(uv.y*38.+.34*sin(13.*uv.x+uv.y*5.)+.35*g)-.5);
 float furrow=1.-smoothstep(.012,.116,lip);
 base*=.84+.26*g-.33*furrow*smoothstep(.06,.19,fine);
 if(COLOR.a<.5){
   float split=texture(grain,vec2(v*2.65+.09*g,uv.x*.83)).r;
   float grain_light=texture(grain,vec2(v*4.04+.053*sin(uv.x*13.),uv.x*1.13)).g;
   float crust=smoothstep(.04,.28,split*.79+grain_light*.41);
   float polish=smoothstep(.42,.84,crust)*slope;
   float inclusion=smoothstep(.04,.44,fleck);
   base*=.77+.36*crust+.18*inclusion;
   base+=vec3(.097,.054,.021)*polish*(.37+grain_light);
   base*=.59+.48*smoothstep(.11,.94,COLOR.g);
   // Scalloped lips on the bark plates. Use metre-scaled coordinates
   // shared across adjacent strips to avoid a repeating woodgrain ribbon.
   vec2 cellpos=vec2(p.z*6.1,p.y*23.+p.x*5.3);
   cellpos.y+=.56*sin(5.1*p.z+2.3*p.y)+.16*sin(14.7*p.z+3.7*p.x)+.25*g;
   cellpos.x+=.63*floor(cellpos.y)+.16*sin(p.y*7.)+.18*split;
   vec2 index=floor(cellpos);
   float seed=fract(52.982*fract(dot(index,vec2(.06711,.00584))));
   vec2 delta=fract(cellpos)-vec2(.5,.46);
   float profile=length(delta*vec2(2.02,3.7+seed*2.8));
   float peel=smoothstep(.19,.72,seed)*slope;
   float nick=(1.-smoothstep(.74,1.08,profile))*peel;
   float lip_light=(1.-smoothstep(.06,.32,abs(profile-.8)))*peel;
   base*=1.-.37*lip_light+.15*nick;
   if(COLOR.a<.2)base*=vec3(1.24,1.19,1.11)*(.74+.41*slope);
   base+=vec3(.088,.042,.021)*nick*(1.3+delta.y);
   float relief=.003*split+.002*grain_light-.002*channel+.005*nick-.002*lip_light;
   vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
   vec3 ax=cross(dy,NORMAL),ay=cross(NORMAL,dx);
   float area=dot(dx,ax);
   vec3 grad=sign(area)*(dFdx(relief)*ax+dFdy(relief)*ay)/max(abs(area),1e-9);
   NORMAL=normalize(NORMAL-.87*grad/(1.+length(grad)));
 }
 ALBEDO=base;
 EMISSION=base*vec3(.057,.042,.029);
 ROUGHNESS=.91-.05*g;
 SPECULAR=.16;
}"""
	wood.set_shader_parameter("grain",host.tex("bark","B"))
	var trunk = host.find_child("HeartwoodSaddle",true,false)
	if trunk:
		plates(host,trunk)
	for id in 2:
		var oak = host.find_child("Timber"+str(id),true,false)
		if oak:
			buttresses(oak,id)

func start():
	growth=SurfaceTool.new()
	growth.begin(Mesh.PRIMITIVE_TRIANGLES)
	count=0

func finish(parent,label):
	var relief=MeshInstance3D.new()
	relief.name=label
	relief.mesh=growth.commit()
	relief.material_override=wood
	parent.add_child(relief)

func point(p,n,uv,c,row,column,pitch):
	growth.set_uv(uv)
	growth.set_color(c)
	growth.set_normal(n)
	growth.add_vertex(p)
	if row and column:
		for k in [count-pitch-1,count-pitch,count,count-pitch-1,count,count-1]:
			growth.add_index(k)
	count+=1

# Build each lip in the surface coordinates of its supporting plate.
# Its hem tucks under that plate, including where the plate turns.
func flakes(shell:Array, phase:float, hue:float, seed_id:int):
	var chips := RandomNumberGenerator.new()
	chips.seed=seed_id+391
	for lane in 3:
		var first:=chips.randi_range(2,8)
		while first<51:
			var run=mini(58-first,chips.randi_range(6,16))
			var centre=3.+lane*3.+chips.randf_range(-.83,.83)
			var width=chips.randf_range(1.36,2.45)
			var rise=chips.randf_range(.006,.015)
			var tint=clampf(hue*.52+chips.randf_range(.13,.54),.13,.95)
			for row in run+1:
				var t=row/float(run)
				var span=pow(maxf(0.,sin(PI*t)),.52)
				for col in 7:
					var x=col/3.-1.
					var u=clampf(centre+width*x*span+.6*sin(5.*t+phase),.01,11.99)
					var k=(first+row)*13+int(u)
					var p:Vector3=shell[k][0].lerp(shell[k+1][0],u-floorf(u))
					var n:Vector3=shell[k][1].lerp(shell[k+1][1],u-floorf(u)).normalized()
					var side=Vector3(n.y,-n.x,0.)
					var edge=pow(maxf(0.,1.-x*x),.61)*span
					var amount=rise*edge*(.87+.27*t)-.003
					var normal=(n+side*x*.63+Vector3.BACK*(t-.51)*.56).normalized()
					point(p+n*amount,normal,Vector2(p.z+.18*phase,.039*x+tint),Color(tint,edge,.15,.1),row,col,7)
			first+=run+chips.randi_range(-2,3)

func plates(host,trunk):
	start()
	# Peel narrow barks apart towards the ends. Inside the hand/foot
	# envelope, the original compressed grip must remain undisturbed.
	for flank in [-1.,1.]:
		for band in 6:
			var phase = 1.57*band+flank
			var width = [.38,.47,.39,.53,.36,.31][band]
			var angle = [.41,.81,1.22,1.64,2.08,2.4][band]
			var splits = [[-2.13,-1.29],[-1.45,-.51],[-.67,.36],[.21,1.27],[1.09,2.32]]
			if band%2: splits=[[-2.14,-.98],[-1.14,-.21],[-.37,.92],[.76,1.67],[1.49,2.33]]
			for pair in splits:
				var begin = pair[0]+rng.randf_range(-.06,.07)
				var end = pair[1]+rng.randf_range(-.05,.07)
				var hue=rng.randf_range(.17,.92)
				var offset=(hue-.5)*.13
				var shell=[]
				for row in 61:
					var t=row/60.
					var z=lerpf(begin,end,t)
					var taper=pow(maxf(0.,sin(t*PI)),.36)
					var spiral=.104*sin(3.35*z+flank)+.078*sin(2.2*z+phase)+.025*cos(8.*z+phase)
					var a=(angle+offset+spiral+.034*cos(z*12.+phase)-.31*smoothstep(.35,1.54,absf(z)))*flank
					var rad=width*taper*(.54+.12*sin(6.*z+phase)+.054*cos(13.*z))
					for col in 13:
						var x=col/6.-1.
						var ang=a+rad*x
						var pos=host.log_profile(z,ang)[0]
						var n=Vector3(sin(ang),cos(ang),0.)
						var side=Vector3(n.y,-n.x,0.)
						var edge=pow(maxf(0.,1.-x*x),.64)
						var grip=smoothstep(.47,.84,absf(z))+smoothstep(.80,1.31,absf(ang))
						var depth=(.053+.014*sin(phase+z*5.)+.006*sin(x*11.+phase+z*4.))*edge*taper-.012
						depth-=.016*pow(absf(x),5.)
						depth=lerpf(-.019,depth,minf(1.,grip))
						# The tiny landing on the broken shoulder needs clear air on
						# both sides, including the angle seen from the field.
						var landing := Vector3(-.054,.77,1.10)
						var radius: float = landing.distance_to(pos)
						depth=lerpf(-.021,depth,smoothstep(.166,.329,radius))
						# Preserve the overlapping edges while flattening relief
						# where the left toe sweeps up the field-facing side.
						depth*=1.-.58*smoothstep(.15,.27,-pos.x)*(1.-smoothstep(.28,.57,absf(z)))
						var norm=(n+side*(x*1.21+.12*cos(x*11.+phase+z*4.))).normalized()
						point(pos+n*depth,norm,Vector2(z+.37*phase,.24*x+hue),Color(hue,edge,0.,.3),row,col,13)
						shell.append([pos+n*depth,norm])
				if band>=3 or begin>.47 or end<-.47:
					flakes(shell,phase,hue,count)
	finish(trunk,"Layered bark")
	# Aged woody callus at the broken shoulder, outside the worn crest.
	for side in [-1.,1.]:
		var z=side*(1.19 if side<0. else 1.60)
		var pos=host.log_profile(z,-.99)[0]
		var dir=Vector3(-.42,.61,side*.64).normalized()
		start()
		for row in 16:
			var t=row/15.
			for col in 25:
				var angle=TAU*col/24.
				var n=Vector3.UP.cross(dir).normalized().rotated(dir,angle)
				var r=(.11-.076*t+.006*sin(7.*angle))*(1.-smoothstep(.83,1.,t))
				var reach=lerpf(-.073,.179,t)+(.016*sin(5.*angle)+.012*cos(7.*angle))*smoothstep(.62,.84,t)
				point(pos+dir*reach+n*r,n.lerp(dir,smoothstep(.74,.91,t)).normalized(),Vector2(t*.28,angle*.09),Color(.63,.82,smoothstep(.74,.86,t)),row,col,25)
		finish(trunk,"Split branch")
	flora(trunk)

func buttresses(oak,id):
	start()
	# Follow each bole's own lean, fan into the ground in asymmetric lobes.
	var large = id==0
	var size=1. if large else .69
	var center=Vector3(-.154,.0,-.024) if large else Vector3(.154,0,.004)
	for ray in 11:
		var a=TAU*ray/11.+.081*sin(ray*14.)
		var length_scale=rng.randf_range(.79,1.22)
		var span=rng.randf_range(.16,.30)*size
		var hue=rng.randf_range(.09,.59)
		var height=rng.randf_range(1.23,1.93)
		for row in 53:
			var t=row/52.
			var y=lerpf(height,-.15,t)
			var radius=size*(.52+.4*pow(t,3.)+.94*length_scale*pow(t,9.)) * lerpf(.48,1.,smoothstep(.0,.25,t))
			var dir=Vector3(cos(a),0,sin(a)).rotated(Vector3.UP,.13*sin(5.*t+a*2.)+.14*sin(a)*t)
			var tangent=Vector3.UP.cross(dir)
			var normal=dir.lerp(Vector3.UP,smoothstep(.34,.91,t)*.95).normalized()
			var core=center*smoothstep(.87,1.8,y)+dir*radius+Vector3.UP*y
			var w=span*pow(sin(PI*clampf(t,.001,.999)),.46)*(.94+.16*cos(t*8.+a))
			for col in 17:
				var x=col/8.-1.
				var blister=pow(maxf(0.,1.-x*x),.63)
				var depth=w*(blister*(.96+.081*sin(x*11.+3.*t+a))-.55)
				# Bury both sides and the ends well inside the supporting trunk.
				depth-=.42*pow(absf(x),5.)+.29*smoothstep(.89,1.,t)
				var norm=(normal+tangent*(1.28*x-.12*cos(x*11.+3.*t+a))).normalized()
				point(core+tangent*x*w+normal*depth,norm,Vector2(y-.71*radius,.39*x+a),Color(hue,blister,0.),row,col,17)
	finish(oak,"Fluted roots")
	finish_bark(oak)

func flora(trunk):
	var cushions=trunk.get_node("LogColonies")
	var arrays=cushions.mesh.surface_get_arrays(0)
	var verts=arrays[Mesh.ARRAY_VERTEX]
	blade=SurfaceTool.new()
	blade.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Each existing colony carries a domed cushion ring and its leaf tufts.
	# Anchor added growth to the rim of the existing relief rather than above it.
	var stride=7*15+11*4*4
	for index in range(0,verts.size()-stride+1,stride):

		for sector in 14:
			var k0=index+sector
			var spread=rng.randf_range(.91,1.08)
			var crown=verts[index]
			# Short velvet tips over the whole dome. The longer sprays
			# below are reserved for the overhanging edge.
			for ring in range(1,5):
				var spot:Vector3=verts[k0+ring*15]
				var next:Vector3=verts[k0+ring*15+1]
				var normal:Vector3=arrays[Mesh.ARRAY_NORMAL][k0+ring*15]
				var bend:Vector3=(next-spot).normalized()
				var high=.015+.006*sin(index*.35+sector*1.76+ring*.76)
				var tip_tint=Color(.175,.216,.014).lerp(Color(.354,.369,.028),.5+.46*cos(72.*spot.x+31.*spot.y+68.*spot.z))
				for j in 3:
					var axis=bend.rotated(normal,2.41*j+sector)
					var low=spot.lerp(next,.32*j)-normal*.004
					var tip=low+(normal+axis*.63)*high
					leaf(low,tip,normal,axis,.0025,tip_tint*.37,tip_tint)
			for ring in range(3,7):
				var slot=k0+ring*15
				var radial=verts[slot]-crown
				verts[slot]+=radial*(spread-1.)*smoothstep(2.,6.,ring)
				if sector==0:verts[slot+14]=verts[slot]
			# The irregular fleece is concentrated on exposed shoulders.
			var foot=verts[k0+60]
			var normal=(foot-Vector3(-.025,.29,foot.z)).normalized()
			if absf(normal.x)<.52 or absf(foot.z+.62)<.52:continue
			var root=foot-normal*.012
			if sector%2==1 and rng.randf()<.51:
				trailing_moss(root,normal)
			var hue=rng.randf_range(.15,.92)
			var bright=Color(.113,.156,.008).lerp(Color(.26,.28,.038),hue)
			var down=Vector3.DOWN.slide(normal).normalized()

			var height=rng.randf_range(.012,.036)
			for frond in 5:
				var run=down.rotated(normal,frond*1.60)
				var tip=root+height*(normal*.71+run*.78+down*.32)
				var mid=root.lerp(tip,.67)+normal*.010
				leaf(root,mid,normal,run,height*.087,Color(.064,.096,.006),bright*.78)
				leaf(root.lerp(mid,.52),tip,normal,run,height*.076,bright*.60,bright)
		for j in 16:
			var rim=verts[index+15*rng.randi_range(2,6)+rng.randi_range(0,13)]
			var along=rim.z+.62
			if absf(along)<.61 or along < -2.12 or along > 2.30: continue
			var up=(rim-Vector3(-.025,.29,rim.z)).normalized()
			var origin=rim-up*.013
			var axis=Vector3.BACK.rotated(up,rng.randf_range(0.,TAU))
			var h=rng.randf_range(.014,.035)
			var tint=rng.randf_range(.21,.93)
			var start_col=Color(.065,.101,.008)
			var end_col=Color(.132,.165,.009).lerp(Color(.385,.39,.032),tint)
			for k in 6:
				var d=axis.rotated(up,2.4*k)
				var tip=origin+(d*(1.-k*.129)+up*(.43+k*.116))*h
				leaf(origin,tip,up,d,h*.055,start_col,end_col)
			# Rare flower groups on the side resting furthest from the handhold.
			if j==0 and up.y>.51 and absf(along)>.87 and rng.randf()<.12:
				var stem=origin+Vector3.UP*.079+up*.049
				leaf(origin,stem,up,axis,.004,start_col,end_col)
				var face=(up+Vector3.UP*.44+Vector3.LEFT*.53).normalized()
				var blush=Color(1.,.91,.82).lerp(Color(1.,.24,.38),rng.randf())
				for k in 5:
					var d=face.cross(Vector3.BACK).normalized().rotated(face,TAU*k/5.)
					petal(stem,d,face,blush)
				anthers(stem,face)
	arrays[Mesh.ARRAY_VERTEX]=verts
	var patch=ArrayMesh.new()
	patch.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	cushions.mesh=patch
	var shoots=MeshInstance3D.new()
	shoots.name="Moss rosettes"
	shoots.mesh=blade.commit()
	var coat=ShaderMaterial.new()
	coat.shader=Shader.new()
	coat.shader.code="""shader_type spatial;
render_mode cull_disabled;
void fragment(){
 float leaf=step(COLOR.r,COLOR.g);
 ALBEDO=COLOR.rgb*mix(vec3(1.),vec3(.61,.68,.62),leaf);
 if(dot(NORMAL,VIEW)<0.) NORMAL=-NORMAL;
 BACKLIGHT=ALBEDO*mix(.51,.19,leaf);
 EMISSION=ALBEDO*vec3(.17,.154,.092)*mix(1.,.92,leaf);
 ROUGHNESS=.79;
 SPECULAR=.13;
}"""
	shoots.material_override=coat
	trunk.add_child(shoots)

# Pendant sprays drape over exposed pads. Pairs of small leaflets
# change their angle and colour as the strand bends away from the bark.
func trailing_moss(root: Vector3, n: Vector3):
	var axis=Vector3.DOWN.slide(n).normalized()
	var side=n.cross(axis)
	var length=rng.randf_range(.032,.111)
	var swing=rng.randf_range(-.039,.039)
	var shade=Color(.089,.103,.009)
	var sun=Color(.39,.404,.037).lerp(Color(.21,.28,.014),rng.randf())
	var p=root
	for i in range(1,9):
		var t=i/8.
		var q=root+length*(axis*t+n*(.31*sin(t*2.53)+.12*t)+Vector3.DOWN*t*t*.32)
		q+=side*(swing*t+.005*sin(t*7.))
		var tint=shade.lerp(sun,.32+.63*t)
		leaf(p,q,n,axis,.0028*(1.-.6*t),shade,tint)
		for sign_ in [-1.,1.]:
			var direction=side*sign_*rng.randf_range(.39,1.32)+axis*(.43+t*.67)
			var tip=q+(direction+n*rng.randf_range(.12,.89))*length*.18*(1.2-.55*t)
			leaf(p.lerp(q,.54),tip,n,direction.normalized(),.0048*(1.-.55*t),tint*.6,sun)
		p=q

func leaf(start,end,n,d,w,low,high):
	var side=n.cross(d).normalized()*w
	var mid=start.lerp(end,.62)+n*(w*.62)
	for pos in [start,mid-side,end,mid+side]:
		blade.set_color(low if pos==start else high)
		blade.set_normal((n+d*.27+(pos-mid)*(.47/w)).normalized())
		blade.add_vertex(pos)
	for i in [0,1,2,0,2,3]:
		blade.add_index(leaf_count+i)
	leaf_count+=4


func anthers(stem:Vector3,face:Vector3):
	var axis:=face.cross(Vector3.BACK).normalized()
	for k in 23:
		var along:=axis.rotated(face,float(k)*2.4)
		var disc:=sqrt(k/23.)
		var base:=stem+along*.012*disc+face*(.009-.005*disc)
		for ring in 4:
			var angle:=ring*PI/6.
			for j in 7:
				var lip:=along.rotated(face,j*TAU/6.)
				var normal:=lip*sin(angle)+face*cos(angle)
				blade.set_normal(normal)
				blade.set_color(Color(.415,.103,.002).lerp(Color(.89,.439,.017),cos(angle)))
				blade.add_vertex(base+normal*.0035-face*.005*sin(angle))
				if ring and j:
					for offset in [-8,-7,0,-8,0,-1]:blade.add_index(leaf_count+offset)
				leaf_count+=1

func petal(base,axis,face,tint):
	var side=axis.cross(face)
	for i in 6:
		var t=i/5.
		var rise=.009*t*t+.003*(1.-smoothstep(0.,.45,t))
		var hue=Color(.54,.19,.008).lerp(tint*(.59+.24*t),smoothstep(.07,.51,t))
		for j in 5:
			var x=(j-2)*.5
			var normal=(face-axis*(t-.43)*.66-side*x*.26).normalized()
			blade.set_normal(normal)
			blade.set_color(hue)
			var span=pow(maxf(.004,sin(pow(t,1.48)*PI)),.51)*.017
			blade.add_vertex(base+axis*.043*t+side*x*span+face*(rise+.002*x*x))
			if i and j:
				for k in [-6,-5,0,-6,0,-1]:
					blade.add_index(leaf_count+k)
			leaf_count+=1

## Small overlapping plates aligned with the developing flutes.
const PATTERN="""
 float theta=atan(woodpos.z,woodpos.x);
 float elevation=woodpos.y-.66*length(woodpos.xz);
 float swirl=sin(3.*theta+elevation*1.51)+.4*cos(8.*theta-elevation*2.31);
 vec2 grid=vec2(theta*15.2788745+.81*swirl+.16*sin(elevation*6.1+theta*13.),elevation*5.71);
 grid+=.094*vec2(sin(woodpos.x*35.+woodpos.y*15.),cos(theta*9.+elevation*18.));
 grid+=.043*vec2(cos(theta*36.+elevation*50.),sin(theta*64.+elevation*41.));
 float best=9.,nextbest=9.,shadechip=0.,risechip=0.;
 for(int row=-1;row<=1;row++){
  for(int c=-1;c<=1;c++){
   vec2 cell=floor(grid)+vec2(float(c),float(row));
   vec2 id=vec2(mod(cell.x,96.),cell.y);
   vec3 hash=fract(id.xyx*vec3(.1031,.11369,.13787));
   hash+=dot(hash,hash.yzx+19.19);
   vec3 r=fract((hash.xxy+hash.yxx)*hash.zyx);
   vec2 delta=grid-cell-vec2(.5)-.67*(r.xy-.5);
   delta.y+=.26*delta.x*delta.x;
   float score=dot(delta,delta);
   if(score<best){
    nextbest=best; best=score; shadechip=r.z; risechip=delta.y;
   }else nextbest=min(score,nextbest);
  }
 }
 float gap=sqrt(nextbest)-sqrt(best);
 float mask=(1.-smoothstep(1.5,2.6,woodpos.y))*smoothstep(.025,.21,woodpos.y);
 mask*=1.-smoothstep(.007,.022,length(dFdx(woodpos))+length(dFdy(woodpos)));
 float layer=.49+.31*sin(theta*23.+elevation*6.17)+.18*sin(theta*43.-elevation*11.);
 float trench=(1.-smoothstep(.005,.082,gap))*(.34+.64*smoothstep(.05,.8,layer));
 float ridgechip=smoothstep(.024,.168,gap)*(1.-smoothstep(.18,.29,gap));
 float reliefchip=(.0018*ridgechip-.004*trench+.003*risechip+.002*shadechip)*mask;
 vec3 cx=dFdx(VERTEX),cy=dFdy(VERTEX);
 vec3 ax=cross(cy,NORMAL),ay=cross(NORMAL,cx);
 float signedarea=dot(cx,ax);
 vec3 chipgrad=sign(signedarea)*(dFdx(reliefchip)*ax+dFdy(reliefchip)*ay)/max(abs(signedarea),1e-9);
 NORMAL=normalize(NORMAL-.68*chipgrad/(1.+length(chipgrad)));
 ALBEDO*=1.+mask*(.34*(shadechip-.47)-.38*trench+.094*ridgechip-.19*risechip);
 ALBEDO+=vec3(.029,.018,.003)*mask*(1.-trench);
"""
func finish_bark(oak):
	# Share the relief across the seam between the trunk and its roots,
	# without changing the bark on the fallen log or the more distant trees.
	for part in [oak,oak.get_node("Fluted roots")]:
		var mat=part.get_active_material(0).duplicate()
		var src=mat.shader.code
		var split=src.rfind("}")
		mat.shader=Shader.new()
		var pos="pos" if part==oak else "p"
		mat.shader.code=src.left(split)+PATTERN.replace("woodpos",pos)+"}"
		part.material_override=mat
