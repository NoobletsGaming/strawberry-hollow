extends RefCounted
# A strawberry crown at the turning of the path. +Z points down the bank,
# so the hanging fruit clears the leaves when seen from the saddle.
const UP = Vector3.UP
const ROOT = Vector3(.086, -.078, -.257)
var stem = Color("#77902c")

func build(host):
	var anchor = host.grove_pt(1.18, 3.25)
	anchor.y = host.soil_y(anchor)
	open_pocket(host, anchor)
	var harvest = host.scene.get_node_or_null("StrawberryBank")
	if harvest == null:
		return
	var gen = load(host.dir+"strawberries/fruit6.gd").new()
	for item in [
		[0, Vector3(-.135,.566,.118), .31, 1.96],
		[1, Vector3(.158,.484,.033), -.42, 1.31],
		[2, Vector3(.255,.574,-.236), .15, 1.07]]:
		var centre = item[1]
		var tilt = Basis(Vector3.RIGHT,[.29,.13,-.11][item[0]])
		gen.berry(item[0],centre,tilt*Basis(Vector3.FORWARD,item[2]),item[3])
		# fruit6 ends the truss here. Continue its cane down into the crown.
		var socket = centre + Vector3(.025,-.166,-.23)
		cane(gen, ROOT, socket, .009)
	# Each petiole branches into three fluted leaflets. Keep an open
	# window behind the fruit so it reads against the shaded old leaves.
	for i in 11:
		var yaw = 2.40*i
		var lateral = Vector3(cos(yaw),0,sin(yaw))
		var spread = .22+.14*cos(1.36*i)
		var high = .45+.22*maxf(0.,-sin(yaw))+.078*cos(i*1.91)
		if lateral.z>.18:
			high = .146+.055*cos(2.3*i)
		var joint = ROOT + UP*high + lateral*spread
		cane(gen,ROOT,joint,.007)
		for k in [-1,0,1]:
			var axis = lateral.rotated(UP,k*1.21)
			var size = (.191+.031*cos(3.21*i+k))*(1. if k==0 else .81)
			var tone = Color("#1c573b").lerp(Color("#93b53d"),.39+.28*sin(i*2.+k)+.23*high)
			blade(gen, joint, (axis+UP*(.17+.29*sin(i+k*1.74))).normalized(), size, tone, yaw+k)
	# A shaded fan behind the pendant truss separates it from the stone
	# when the player sees the berries from the other side of the trail.
	var fan=Vector3(-.253,.389,-.111)
	cane(gen,ROOT,fan,.0065)
	for i in 3:
		var direction=Vector3.LEFT.rotated(UP,(i-1)*1.06)
		var arm=(direction+UP*(.12+.21*i)).normalized()
		blade(gen,fan,arm,[.127,.167,.141][i],Color("#477d2d"),i*1.9)
	for spec in [[Vector3(.025,.692,-.191),1.], [Vector3(.125,.734,-.212),.39], [Vector3(-.251,.227,-.006),.69]]:
		cane(gen,ROOT,spec[0],.005)
		flower(gen,spec[0],spec[1])
	harvest.mesh = gen.finish()
	harvest.transform = Transform3D(Basis(UP,-.97),anchor)
	# Share the woodland's gust and hand/foot displacement rather than
	# fluttering fruit, stems and flowers independently.
	var skin = host.fruit_mat.shader.code
	var material = ShaderMaterial.new()
	material.shader = Shader.new()
	var wind = host.LEAF_WIND
	material.shader.code = wind + """
varying vec3 pos;
void vertex(){
 pos=VERTEX;
 vec3 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 float k=smoothstep(.015,.40,pos.y);
 vec3 gust=vec3(.032,-.003,.015)*breeze(wp,phase-.28);
 VERTEX+=inverse(mat3(MODEL_MATRIX))*(gust*k+parting(wp,k*.47));
}
""" + skin.substr(skin.find("float hash3"))
	host.winds.append(material)
	harvest.material_override = material
	hero_clover(host)
	bells(host,wind)

func open_pocket(host, anchor):
	# Retain the woodland's lower foliage beneath this cluster.
	for batch in host.foliage.batches:
		if batch[5] not in [1,2]:
			continue
		var box = batch[0][0].mesh.get_aabb()
		for i in batch[2].size():
			var pose = batch[2][i]
			var delta = pose.origin-anchor
			delta.y=0.
			var distance = delta.length()
			if distance>.93:
				continue
			var minimum = .38 if batch[5]==2 else .61
			var factor = lerpf(minimum,1.,smoothstep(.38,.93,distance))
			pose.basis=pose.basis.scaled(Vector3.ONE*factor)
			batch[2][i]=pose
			batch[3][i]=[pose*box.get_center(),batch[3][i][1]*factor]
			batch[4][i]=-1

func cane(gen,a,b,r):
	var side = Vector3.RIGHT
	var bend = Vector3(.037,.045,-.057)
	var start = gen.count
	for j in 15:
		var u = j/14.
		var c = a.lerp(b,u)+bend*sin(PI*u)
		var n = (b-a+bend*PI*cos(PI*u)).normalized()
		side = side.slide(n).normalized()
		for m in 8:
			gen.vertex(c+side.rotated(n,TAU*m/8.)*r*(1.-.34*u),stem.darkened(.41*(1.-u)),2.,u)
		if j:
			gen.stitch(start+(j-1)*8,8)

func blade(gen,p,d,size,c,angle):
	var w=UP.cross(d).normalized()
	var normal=d.cross(w)
	var start=gen.count
	for i in 41:
		var t=.0001+.9998*i/40.
		var scallop=1.-.069*pow(.5+.5*cos(20.*PI*t),3.)
		var broad=pow(sin(t*PI),.63)*(.64+.84*t)*scallop
		for j in 16:
			var x=broad*cos(TAU*j/16.)
			var y=broad*sin(TAU*j/16.)
			var h=.13*absf(x)+.028*y+.16*sin(PI*t)-.13*t*t+.044*x*sin(t*5.+angle)
			gen.vertex(p+size*(d*t+w*.421*x+normal*h),c.darkened(.25*(1.-t)+.14*maxf(0.,-y)),x,t)
		if i:
			gen.stitch(start+(i-1)*16,16)

func flower(gen,p,size):
	var n=Vector3(-.27,.79,.52).normalized()
	var axis=n.cross(Vector3.RIGHT).normalized()
	for i in 5:
		var d=axis.rotated(n,TAU*i/5.)
		var w=d.cross(n)
		var start=gen.count
		for j in 13:
			var t=.0001+.9998*j/12.
			var span=pow(sin(PI*t),.51)*(.65+.77*t)
			for k in 12:
				var x=span*cos(TAU*k/12.)
				var y=span*sin(TAU*k/12.)
				var height=.009*t+.006*x*x+.003*y+.043*(1.-size)*t+.0024*t*t*sin(x*6.+i)
				var q=p+size*(d*.051*t+w*.024*x+n*height)
				var petal=Color("#df8f43").lerp(Color("#fff3dc"),smoothstep(.0,.68,t))
				gen.vertex(q,petal.darkened(.059*absf(x)+.033*cos(14.*x+i)),2.,t)
			if j:
				gen.stitch(start+(j-1)*12,12)
	gen.ball(p+n*.006*size,Vector3.ONE*.010*size,Color("#ce6e0d"))
	for i in 18:
		var d=axis.rotated(n,i*2.399)
		var r=.013*sqrt(i/18.)
		var point=p+size*(d*r+n*(.017-.007*i/18.))
		gen.ball(point,Vector3.ONE*.0034*size,Color("#f29515").lerp(Color("#ffde42"),.47+.41*sin(3.7*i)),7)


func hero_clover(host):
	# Low groups at the leading edge, with one large, readable trifoliate
	# leaf lifted above each. Each bead shares its host's root and sway.
	var clover = load(host.dir+"art_direction/Botany/Clover.gd")
	var leaves = clover.new()
	var glass = clover.new()
	for bed in [[-4.87,-.93,.44],[-4.21,1.11,.36],[-3.29,-1.06,.36],[-2.51,-1.24,.24],[-1.81,1.12,.27],[2.87,1.18,.28]]:
		var s = bed[0]
		var anchor = host.grove_pt(0.,0.)+host.forward*s+host.across*(bed[1]+host.trail_bend(s))
		for i in 6:
			var yaw = 2.4*i+s
			var push = host.forward*cos(yaw)+host.across*sin(yaw)
			var base = anchor+push*sqrt(i)*.105
			base.y = host.soil_y(base)-.021
			var tall = bed[2]*(1. if i==0 else .62+.19*sin(i*3.57+s))
			var tip = base+UP*tall+push*tall*.23
			leaves.stalk(base,tip,.0054,yaw)
			glass.st.set_uv2(Vector2(base.y,tip.y))
			for j in 3:
				var out = push.rotated(UP,j*TAU/3.)
				var reach = tall*(.59+.047*sin(j+yaw))
				var d = (out+UP*(.24+.15*sin(yaw+j)+.18*host.forward.dot(out)))*reach
				var col = Color("#3c7725").lerp(Color("#a8bd33"),.38+.25*cos(1.6*i+s+j))
				var curl = .29+.35*cos(i*2.1+s+j)
				var point = leaves.heart(tip,d,col,curl)
				if (i==0 and j==1) or (i==3 and j==2):
					var normal=d.cross(UP.cross(d)).normalized()
					var radius=reach*.098
					dewdrop(glass,point,normal,radius)
					if i==0:
						var w=UP.cross(d).normalized()*d.length()*.698
						var other=leaves.clover_pt(tip,d,w,.61,.43,.965,curl)
						dewdrop(glass,other,normal,radius*.49)
	host.install(leaves.finish(),host.clover_mat).name="ThresholdClover"
	var lens=ShaderMaterial.new()
	lens.shader=Shader.new()
	lens.shader.code=host.clover_mat.shader.code.split("void fragment")[0]+"""
void fragment(){
 float edge=1.-clamp(dot(NORMAL,VIEW),0.,1.);
 vec3 reflected=(INV_VIEW_MATRIX*vec4(reflect(-VIEW,NORMAL),0.)).xyz;
 float glint=smoothstep(.93,.994,dot(reflected,normalize(vec3(-.32,.86,-.44))));
 float sky=smoothstep(.26,.81,reflected.y);
 float foot=smoothstep(.57,.9,-reflected.y);
 ALBEDO=vec3(.135,.275,.066);
 ALPHA=clamp(.3+.56*edge+.61*glint+.28*foot,.22,1.);
 SPECULAR=.72;
 ROUGHNESS=.11;
 EMISSION=vec3(.86,.93,1.)*(glint*1.45+.38*sky+.57*pow(edge,3.))+vec3(.41,.57,.08)*foot;
}
"""
	host.winds.append(lens)
	var drops=host.install(glass.finish(),lens)
	drops.name="FirstDew"
	drops.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func dewdrop(glass,p,n,r):
	var axis=n.cross(Vector3.RIGHT).normalized()
	var start=glass.count
	for i in 13:
		var a=.002+(PI-.004)*i/12.
		for j in 18:
			var pos=p+r*(axis.rotated(n,j*TAU/18.)*sin(a)+n*(.44-.71*cos(a)))
			glass.vertex(pos,Color.WHITE,0.,0.)
		if i:
			glass.stitch(start+(i-1)*18,18)



func bells(host,wind):
	# The mature flowers share one stalk rhythm with these younger ones.
	# Keep the original bell folds and adopt the same world-space breeze
	# used by the fern and grass on either side of them.
	var mat=host.petal_material
	var original=mat.shader.code
	mat.shader.code=wind+"""
uniform float clock;
varying vec3 pos;
void vertex(){
 pos=VERTEX;
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 float h=smoothstep(.045,.69,p.y);
 float bend=breeze(p,phase-.24-.17*h);
 vec3 offset=vec3(.049,-.009,.023)*bend*h;
 offset+=vec3(.007,.002,.004)*h*h*sin(phase*3.7-p.x-.63*p.z);
 VERTEX+=inverse(mat3(MODEL_MATRIX))*(offset+parting(p,.53*h));
}
""" + original.substr(original.find("void fragment"))
	host.winds.append(mat)
	var gen=host.botanical.new()
	for spec in [[-3.65,1.23,.78,1.17],[-3.81,1.34,.59,.76],[-2.57,-1.32,.62,.92],[-2.42,-1.46,.51,.63],[-2.64,-1.5,.71,.41]]:
		var s=spec[0]
		var p=host.grove_pt(0.,0.)+host.forward*s+host.across*(host.trail_bend(s)+spec[1])
		p.y=host.soil_y(p)-.021
		var tip=p+UP*spec[2]+host.across*.124
		gen.arch(p,tip,-host.across,host.forward,spec[2]*17.)
		if spec[3]>.9:
			gen.blossom(tip,spec[3],s*2.)
		else:
			bud(gen,tip,spec[3])
	host.install(gen.finish(),mat).name="WoodlandBuds"

func bud(gen,tip,size):
	var start=gen.count
	for k in 18:
		var t=.0001+.9998*k/17.
		for j in 28:
			var a=TAU*j/28.
			var fold=.5+.5*cos(a*5.+t*.84)
			var radius=(.033+.007*fold)*pow(sin(PI*t),.63)
			var p=tip+size*(Vector3(cos(a),0,sin(a))*radius-UP*.122*t)
			var c=Color("#6c8f28").lerp(Color("#bd86e7"),smoothstep(.11,.39,t))
			c=c.lerp(Color("#ffdbf1"),.34*t+.18*fold)
			gen.vertex(p,c,3.+fold*.70,t)
		if k:
			gen.stitch(start+(k-1)*28,28)
