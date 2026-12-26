extends RefCounted
## A windfall at the left lip of the strawberry clearing. Local X runs
## along the growth axis, Y up, Z towards the trail.
var mesh := SurfaceTool.new()
var rng := RandomNumberGenerator.new()
var index := 0
const UP = Vector3.UP
const AXIS = Vector3.RIGHT
const FRONT = Vector3.BACK
const LENGTH = .613

func build(host):
	rng.seed = 9172
	var start = host.grove_pt(.37,2.48)
	var end = host.grove_pt(.77,2.94)
	start.y = host.soil_y(start)
	end.y = host.soil_y(end)
	var x = (end-start).normalized()
	var normal = x.cross(UP).normalized()
	var twig = MeshInstance3D.new()
	twig.name = "FloweringWindfall"
	host.add_child(twig)
	twig.global_transform = Transform3D(Basis(x,normal.cross(x),normal),start)
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Eleven tapered ridges follow the bends. Inner wood is continuous
	# under the chipped shoulders and broken core.
	for i in 121:
		var t=i/120.
		var p=axis(t)
		host.ground_shade(twig.to_global(p),radius(t)*2.4,.77-.31*smoothstep(.02,.045,p.y))
		for j in 89:
			var a=TAU*j/88.
			var scar=sin(7.*a-22.*t)+.52*cos(3.*a+51.*t)
			var u=a*8.+1.17*sin(13.*t+3.*a)+.71*sin(33.*t-a)+.43*scar+.23*cos(12.*a+t*114.)
			var ridge=pow(.5+.5*cos(u),.58)
			var wide=.0023*sin(a*3.+6.*t)+.00073*cos(5.*a-16.*t)
			var out=UP*cos(a)+FRONT*sin(a)
			var tangent=FRONT*cos(a)-UP*sin(a)
			var normal_dir=(out+tangent*.21*sin(u)).normalized()
			var point=p+out*(radius(t)+wide+ridge*.00165+.00056*scar)
			var shoulder=pow(absf(2.*t-1.),18.)
			point.x+=shoulder*(.005*cos(9.*a)+.0058*sin(13.*a))
			var dye=Color(.084,.025,.009).lerp(Color(.357,.145,.045),ridge*.42+.31+.13*scar)
			var stain=smoothstep(.43,.83,.51*cos(22.*t+2.*a)+.49*sin(13.*a+4.*t))
			dye=dye.lerp(Color(.12,.123,.013),stain*.66)
			dye*=.62+.38*smoothstep(-.84,.28,out.y)
			vertex(point,normal_dir,dye,Vector2(t,a/TAU),i,j,89)
	for sign_ in [-1.,1.]:
		var anchor=axis(0. if sign_<0. else 1.)
		var diameter=radius(0. if sign_<0. else 1.)
		for j in 12:
			var a=TAU*j/11.
			var radial=(UP*cos(a)+FRONT*sin(a)) if j<11 else Vector3.ZERO
			var foot=anchor+radial*diameter*.61
			var tip=foot+AXIS*sign_*rng.randf_range(.013,.042)+radial*.003
			var bark=Color(.68,.343,.097)*rng.randf_range(.71,1.)
			segment(foot-AXIS*.023*sign_,tip,diameter*(.31 if j<11 else .69),.0028 if j<11 else .009,bark)
	for k in 174:
		var t=rng.randf_range(.013,.218)
		var angle=rng.randf_range(-.94,1.85)
		var n=UP*cos(angle)+FRONT*sin(angle)
		var p=axis(t)+n*(radius(t)-.003)
		var length_=rng.randf_range(.012,.031)*(1.-.45*smoothstep(.107,.218,t))
		var tint=Color(.044,.075,.008).lerp(Color(.18,.194,.021),rng.randf())
		for j in 7:
			var d=AXIS.rotated(n,j*2.39+k)
			var tip=p+(n*(.99-j*.086)+d*.67)*length_
			petal(p,tip,n,d,.0029,tint*.29,tint)
		if k%8==0:
			var end_=p+n*.028+AXIS*.018
			segment(p,end_,.0011,.0005,tint)
			for j in 6:
				for s in [-1.,1.]:
					var foot=p.lerp(end_,.24+.119*j)
					var d=(AXIS*s+n*.48).normalized()
					petal(foot,foot+d*(.013-.0012*j),n,d,.0022,tint*.62,tint)
	flower(.072,.043,.011,.016)
	flower(.118,.058,-.008,.014)
	var center=axis(.15)+UP*.092
	segment(axis(.15),center,.0015,.00079,Color(.157,.21,.018))
	for j in 3:
		var n=(UP+.53*FRONT).normalized()
		var d=AXIS.rotated(n,TAU*j/3.+.52)
		petal(center,center+d*.022,n,d,.010,Color(.104,.144,.009),Color(.295,.373,.032))
	twig.mesh=mesh.commit()
	var material=ShaderMaterial.new()
	material.shader=Shader.new()
	material.shader.code="""shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
float pulse(vec2 p){
 vec3 q=fract(p.xyx*vec3(.1063,.1031,.1099));
 q+=dot(q,q.yzx+31.45);
 return fract((q.x+q.y)*q.z);
}
float grainfield(vec2 p){
 vec2 id=floor(p),d=fract(p);d=d*d*(3.-2.*d);
 return mix(mix(pulse(id),pulse(id+vec2(1,0)),d.x),mix(pulse(id+vec2(0,1)),pulse(id+1.),d.x),d.y);
}
void fragment(){
 if(dot(VIEW,NORMAL)<0.) NORMAL=-NORMAL;
 vec3 c=COLOR.rgb;
 if(UV.x>=0.){
   vec2 p=vec2(UV.y+.019*sin(13.*UV.x+UV.y*TAU*3.),UV.x*.53);
   float flake=smoothstep(.013,.33,texture(grain,p*2.53).r);
   float chip=smoothstep(.054,.39,texture(grain,p.yx*vec2(5.1,3.7)).r);
   float pore=grainfield(p*vec2(70.,132.));
   float rough=grainfield(p*vec2(31.,39.));
   vec2 seam=p*vec2(20.,14.)+vec2(.48*rough+.26*pore,.27*rough);
   float crack=abs(fract(seam.x)-.5);
   float cut=(1.-smoothstep(.035,.117,crack))*smoothstep(.29,.67,grainfield(seam));
   float lip=exp(-abs(crack-.14)*24.);
   c*=.25+.21*flake+.19*chip+.76*pore+.26*rough+.22*lip-.65*cut;
   c=mix(c,vec3(.46,.318,.15),smoothstep(.68,.88,rough*.54+pore*.46)*.83);
   c+=vec3(.066,.029,.013)*chip*flake;
 }
 ALBEDO=c;
 EMISSION=c*.052;
 ROUGHNESS=.78;
 SPECULAR=.22;
}"""
	material.set_shader_parameter("grain",host.tex("bark","B"))
	twig.material_override=material

func axis(t):
	return Vector3(t*LENGTH,.025-.004*cos(t*TAU*1.8)+.005*sin(t*9.),.018*sin(t*10.3)-.006*sin(t*21.))

func radius(t):
	return .014+.009*pow(2.*t-1.,2.)+.0015*sin(t*17.)

func vertex(pos,n,c,uv,i,j,width):
	mesh.set_uv(uv)
	mesh.set_color(c)
	mesh.set_normal(n)
	mesh.add_vertex(pos)
	if i and j:
		for k in [-width-1,-width,0,-width-1,0,-1]:mesh.add_index(index+k)
	index+=1

func segment(a,b,r0,r1,c):
	var d=(b-a).normalized()
	var ref=FRONT.cross(d).normalized()
	for i in 4:
		for j in 9:
			var normal=ref.rotated(d,TAU*j/8.)
			var r=[r0,r1,r1*.82,0.][i]
			var center=[a,a.lerp(b,.81),b,b][i]
			vertex(center+normal*r,d if i>=2 else normal,c*(.56+.12*i),Vector2.LEFT,i,j,9)

func petal(a,b,n,d,w,lo,hi):
	var side=n.cross(d).normalized()
	for i in 6:
		var u=i/5.
		var width=w*pow(maxf(.003,sin(PI*u*.98)),.57)
		for j in 5:
			var v=(j-2)*.5
			var pos=a.lerp(b,u)+side*v*width+n*w*(u*u*.36+v*v*.19)
			vertex(pos,(n-side*v*.39).normalized(),lo.lerp(hi,smoothstep(.01,.73,u)),Vector2.LEFT,i,j,5)

func flower(t,h,offset,w):
	var p=axis(t)
	var center=p+UP*(h+.022)+FRONT*offset
	var normal=(UP*.66+FRONT).normalized()
	segment(p,center,.0013,.00081,Color(.139,.18,.008))
	for j in 5:
		var d=AXIS.rotated(normal,j*TAU/5.+t*40.)
		petal(center,center+d*w,normal,d,w*.43,Color(.66,.306,.051),Color(.98,.869,.653))
	segment(center,center+normal*.004,.004,.0033,Color(.92,.39,.011))
