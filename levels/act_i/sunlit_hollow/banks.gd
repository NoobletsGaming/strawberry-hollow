extends RefCounted
## Heights in survey metres. The woodland's own floor grid carries this
## displacement, so hand-dressed banks meet the trail without a second skin.
var _wood
var _noise := FastNoiseLite.new()
var _random := RandomNumberGenerator.new()
var _origin: Vector3
var _direction: Vector3

func setup(host) -> void:
	_wood = host
	_origin = host.grove_pt(0., 0.)
	_direction = host.forward
	_noise.seed = 31021
	_noise.frequency = 1.0
	_noise.fractal_octaves = 3

func height(p: Vector3) -> float:
	var q := p - _origin
	q.y = 0.0
	if q.length_squared() >= 104.0:
		return 0.0
	var side: float = _wood.trail_clearance(p)
	var w := absf(side)
	if w <= .85 or w >= 4.75:
		return 0.0
	var s := q.dot(_direction)
	var broad := _noise.get_noise_2d(q.x*.83, q.z*.83)
	var groove := _noise.get_noise_2d(q.x*3.78, q.z*3.78)
	# Stagger the outer skirts so the lane alternates between open grassy
	# glades and a cut through the roots. Leave the contact corridor level.
	var lip := .96 + .10*sin(2.5*s+signf(side)) + .08*broad
	var shoulder := smoothstep(maxf(.85,lip-.09),lip+.88+.19*broad,w)
	var rise := .088
	if side > 0.:
		rise += .155*exp(-.57*pow(s+3.3,2.))
		rise += .24*exp(-.56*pow(s-1.18,2.))
		rise += .32*exp(-.48*pow(s-3.98,2.))
	else:
		rise += .23*exp(-.46*pow(s+.76,2.))
		rise += .12*exp(-.59*pow(s-2.6,2.))
		rise += .21*exp(-.44*pow(s-5.9,2.))
	var ridge := .047*exp(-pow((w-lip-.27-.12*broad)/.29,2.))
	rise = shoulder*(rise*(1.0+.49*smoothstep(1.09,2.0,w))+.096*broad+.031*groove)
	rise += ridge*smoothstep(.85,1.19,w)*(.83+groove*.55)
	return maxf(0.,rise)*(1.-smoothstep(2.2,4.75,w))*(1.-smoothstep(6.,10.1,q.length()))

func soil_code(source: String) -> String:
	# The original stamps, shoe shadows and textures remain on this material.
	# Show the cut soil only on raised, sloping parts of the lip.
	return source.replace("float duff=bank*(1.-velvet);", """
 float cut=smoothstep(.055,.18,UV2.y)*smoothstep(.024,.158,length(vec2(dFdx(UV2.y),dFdy(UV2.y)))/
     max(.00001,length(dFdx(p))+length(dFdy(p))));
 cut=mix(cut,smoothstep(.07,.22,UV2.y)*.72,smoothstep(16.,25.,p.x-p.y));
 cut*=smoothstep(.24,.79,patch*.38+clay*.37+fleck*.25);
 velvet*=1.-.89*cut;
 float duff=bank*(1.-velvet);
 """).replace("ALBEDO*=1.-.19*duff*(1.-patch);", """
 ALBEDO*=1.-.19*duff*(1.-patch);
 float stria=island(vec2(p.x+p.y+patch*.08,UV2.y*14.+clay*.69)*4.);
 vec3 exposed=mix(vec3(.112,.043,.024),vec3(.39,.178,.079),.21*stria+.27*specks+.52*patch);
 ALBEDO=mix(ALBEDO,exposed,cut*.82);
 ALBEDO*=mix(vec3(1.),vec3(1.143,1.127,1.018),wear);
 """)

const STONE_SHADER = """
shader_type spatial;
render_mode cull_disabled;
varying vec3 pos;
uniform sampler2D velvet_map:repeat_enable,filter_linear_mipmap;
varying vec3 n;
void vertex(){
 pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
float grain(vec2 uv){
 vec3 q=fract(uv.xyx*vec3(.1071,.1137,.0973));
 q+=dot(q,q.zyx+33.3);
 return fract((q.x+q.y)*q.z);
}
float field(vec2 uv){
 vec2 c=floor(uv), a=fract(uv);
 a=a*a*(3.-2.*a);
 return mix(mix(grain(c),grain(c+vec2(1,0)),a.x),mix(grain(c+vec2(0,1)),grain(c+1.),a.x),a.y);
}
void fragment(){
 vec2 st=pos.xz+vec2(.47,.74)*pos.y;
 float broad=field(st*7.5);
 float chips=field(st*39.6);
 float veins=field(vec2(pos.z+pos.x, pos.y-.22*pos.x+.1*pos.z+.022*chips)*vec2(6.,53.));
 float age=.43*broad+.32*chips+.25*veins;
 vec3 shale=mix(vec3(.088,.068,.073),vec3(.44,.349,.295),age);
 shale+=vec3(.07,.054,.035)*smoothstep(.68,.79,veins);
 shale*=mix(vec3(.76,.76,.92),vec3(1.18,1.05,.94),COLOR.r);
 vec4 nap=texture(velvet_map,st*2.85);
 float stain=smoothstep(.65,.79,.51*max(0.,n.y)+.42*broad+.17*chips+.18*nap.b);
 float green=max(COLOR.g,stain*COLOR.b);
 vec3 moss=mix(vec3(.042,.069,.009),vec3(.294,.352,.042),.50*nap.b+.28*chips+.22*broad);
 moss*=.75+.49*nap.a;
 ALBEDO=mix(shale,moss,green)*(.54+.58*COLOR.a);
 ROUGHNESS=.84+.12*green;
 SPECULAR=.18;
 BACKLIGHT=green*ALBEDO*.23;
}
"""

var _vertex_count := 0
var _mesh := SurfaceTool.new()
func _range(a: float,b: float) -> float:
	return _random.randf_range(a,b)

func _layer(base: Vector3, size: Vector3, yaw: float, tone: float, cushion: bool, sides: int) -> void:
	var row := _vertex_count
	var sx := _range(-.26,.21)
	var sz := _range(-.24,.15)
	var edges := PackedFloat32Array()
	var spin := _range(-.28,.28)
	for j in sides:
		edges.append(_range(.85,1.1))
	var rings := [Vector2(.67,-.92),Vector2(1.,-.05),Vector2(.92,.48),Vector2(.65,.82),Vector2(.2,.94),Vector2(.001,1.)]
	if cushion:
		rings=[Vector2(.7,-.74),Vector2(1.,.01),Vector2(.85,.55),Vector2(.47,.89),Vector2(.001,.99)]
	for i in rings.size():
		var section: Vector2=rings[i]
		for j in sides:
			var a := TAU*float(j)/float(sides)+spin*section.y
			var r := section.x*edges[j]*_range(.964,1.046)
			if i==rings.size()-1:
				r=0.
			var pt := Vector3(cos(a)*r,section.y,sin(a)*r)
			pt.y += sx*pt.x+sz*pt.z+r*_range(-.069,.069)
			_vertex_count+=1
			_mesh.set_color(Color(tone,1. if cushion else 0.,1.,smoothstep(-.47,.54,section.y)))
			_mesh.add_vertex(base+(pt*size).rotated(Vector3.UP,yaw))
			if i>0:
				var below := row+(i-1)*sides+j
				var following := row+(i-1)*sides+(j+1)%sides
				_mesh.add_index(below)
				_mesh.add_index(following)
				_mesh.add_index(below+sides)
				if i<rings.size()-1:
					_mesh.add_index(following)
					_mesh.add_index(following+sides)
					_mesh.add_index(below+sides)

func _ledge(pos: Vector3, width: float, yaw: float) -> void:
	pos.y=_wood.soil_y(pos)
	var up := Vector3.UP
	var edge := Vector3.RIGHT.rotated(up,yaw)
	var inward := Vector3.BACK.rotated(up,yaw)
	var extent := Vector3(width,.61*width,.76*width)
	_layer(pos,extent,yaw,.32,false,11)
	_wood.ground_shade(pos,width*1.62,.48)
	# A second offset slab gives the main fracture a real cast shadow.
	_layer(pos+edge*width*.69-inward*width*.25,extent*Vector3(.67,.59,.92),yaw+.17,.52,false,9)
	for j in 19:
		var t := j/18.
		var a := lerpf(-1.67,1.18,t)
		var r := .2+.45*t+.12*sin(9.*t)
		var tip := pos+(edge*cos(a)+inward*sin(a))*width*r
		tip.y += width*(.55-.23*r)
		var h := width*_range(.065,.22)
		_layer(tip,Vector3(h*1.3,h*.69,h),yaw-a,.5,true,8)
	for j in 13:
		var point := pos+width*(edge*_range(-1.3,1.2)+inward*_range(-1.07,.96))
		point.y=_wood.soil_y(point)
		var r := width*_range(.06,.29)
		_layer(point,Vector3(r,r*.62,r*.79),yaw+j,.4,j%4!=0,7)
		_wood.ground_shade(point,r*1.66,.42)

func build(host) -> void:
	if _wood==null:
		setup(host)
	_random.seed=5906
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for e in [[-1.32,.04,.39,.81],[1.64,-.41,.28,.19],[-1.35,2.89,.48,-.47],[1.47,3.62,.32,-1.02],[-1.64,5.65,.51,.23]]:
		var point: Vector3 = host.grove_pt(e[0],e[1])
		if absf(host.trail_clearance(point))>.85+e[2]*.8:
			_ledge(point,e[2],e[3])
	# Local clusters of eroded fines, rather than uniform scatter along a path.
	for k in 54:
		var distance := _range(-4.2,7.)
		var center := _origin+distance*_direction
		var target := _range(.34 if k%4<2 else .68, .68 if k%4<2 else 1.04)*(-1. if k%2==0 else 1.)
		for j in 3:
			center+=host.across*(target-host.trail_clearance(center))
		for j in _random.randi_range(6,15):
			var pt := center+Vector3(_range(-.096,.096),0.,_range(-.11,.11))
			pt.y=host.soil_y(pt)
			var r := .004+.023*pow(_random.randf(),2.)
			_layer(pt,Vector3(r,r*.53,r*.78),j*.62,_range(.14,.98),false,6)
			host.ground_shade(pt,2.*r,.38)
	_outer_grove()
	_grow_stone_moss()
	host.reach.stones(self)
	_mesh.generate_normals()
	var mat:=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.shader.code=STONE_SHADER
	mat.set_shader_parameter("velvet_map",host.nap_atlas())
	var outcrop=host.install(_mesh.commit(),mat)
	outcrop.name="WoodlandLedges"
	host.shadow_img.generate_mipmaps()
	host.soil.set_shader_parameter("contact_tex",ImageTexture.create_from_image(host.shadow_img))

# Broken skeins of low growth between the trunks. Their gaps keep a long
# diagonal view through the woods and leave the guide's survey line open.
func _outer_grove() -> void:
	var groups := [[],[],[],[],[],[],[]]
	var axis: Vector3 = _wood.across
	var terrain = _wood.opening.get_node("Terrain").data
	var spur := Vector2(7,-13)
	_random.seed = 415798
	for i in 200:
		# Offset each necklace, then break it into groups of unequal size.
		var a := i * 2.39996 + _range(-.08,.08)
		var span := _range(5.7,9.) if i<28 else (_range(9.,14.) if i<61 else _range(14.,21.))
		var center := _origin + (_direction*cos(a)+axis*sin(a))*span
		var line := axis.rotated(Vector3.UP,a+_range(-1.12,1.12))
		if i>=103:
			var sign_r := 1. if i%2==0 else -1.
			var s := _range(10.,30.)
			var bend := Vector3.ZERO
			if i%4<2:
				bend = Vector3(-s,0.,minf(7.,s*.5))
				line = Vector3.LEFT
			else:
				bend = Vector3(s,0.,-minf(20.,13.+.7*(s-7.)))
				line = Vector3(.82,0.,-.57)
			center=Vector3(115,0,-2)+bend+Vector3.BACK*sign_r*_range(1.58,3.03)
		var cross := line.cross(Vector3.UP)
		var extent := _range(.96,2.65)
		var fullness := _range(.73,1.5)
		var thicket := i%4!=1
		for k in _random.randi_range(12,23):
			var t := _range(-1.,1.)
			var h := 1.-.34*t*t
			var p := center+line*(t*extent)+cross*(_range(-.99,.99)*h+.36*sin(4.*t))
			var offset := p-Vector3(115,0,-2)
			var plan := Vector2(offset.x,offset.z)
			var toward := spur if plan.x>0. else Vector2(-14,7)
			var gap := plan.distance_to(Geometry2D.get_closest_point_to_segment(plan,Vector2.ZERO,toward))
			var edge := minf(gap,absf(_wood.trail_clearance(p))) if i<103 else 99.
			edge=minf(edge,_wood.margins.clearance(p))
			if edge<1.25 or plan.length()<4.9: continue
			var soil: float = terrain.get_height(p)
			if not is_finite(soil):continue
			p.y=_wood.soil_y(p)-.036
			var yaw:=_range(0.,TAU)
			var size:=fullness*h*_range(.71,1.31)
			var family := 6
			if k==0 and i%6==0 and edge>2.4:
				_ledge(p,_range(.38,.84),yaw)
			if k<4 and thicket and edge>1.92:
				family=(i+k/2)%3
				size*=.88
			elif k<7:
				family=3+(i+k)%3
				size*=1.08
			else:
				size*=1.27
			var scale_vector:=Vector3(_range(1.,1.27),_range(.75,1.12),_range(.88,1.21))*size
			if family<3:scale_vector.y*=_wood.margins.shrub_height(p)
			groups[family].append(Transform3D(Basis(Vector3.UP,yaw).scaled(scale_vector),p))
	_wood.reach.skirts(groups)
	for family in groups.size():
		var poses:Array=groups[family]
		if poses.is_empty():continue
		var instances:=MultiMesh.new()
		instances.transform_format=MultiMesh.TRANSFORM_3D
		var patch:=MultiMeshInstance3D.new()
		patch.name="OuterGlade%d"%family
		if family>=3 and family<6:
			var fern=_wood.fern_source.new()
			fern.tier=2
			instances.mesh=fern.fern(family-3)
			patch.material_override=_wood.fern_shader_lod
		else:
			var bush=_wood.shrub_source.new()
			bush.tier=2
			if family<3:
				instances.mesh=bush.grow(family)
			else:
				# Bending leaves from a low, common crown.
				bush.begin()
				for j in 22:
					var turn:=j*2.4
					var out:=Vector3(cos(turn),0.,sin(turn))
					var rank:=j/22.
					var dye:=Color("#24623a").lerp(Color("#93b742"),_range(.18,.83))
					var ray:=(out*(.28+rank*.87)+Vector3.UP*(1.19-rank*.85)).normalized()
					bush.blade(out*rank*.086,ray,_range(.18,.32),_range(.025,.054),dye,turn)
				instances.mesh=bush.finish()
			patch.material_override=_wood.shrub_shader_lod
		instances.instance_count=poses.size()
		for j in poses.size():instances.set_instance_transform(j,poses[j])
		patch.multimesh=instances
		patch.extra_cull_margin=.32
		_wood.add_child(patch)

# Sample the exact growth mask and position of the host's stone shoulders.
# The sparse edge carries little leaf rosettes beyond the continuous bedding.
var _tips := PackedVector3Array()
var _axes := PackedVector3Array()
var _size := PackedFloat32Array()

func rock_fuzz(point: Vector3, axis: Vector3, coverage: float, radius: float) -> void:
	if coverage < .19 or axis.y < .0: return
	_tips.append(point)
	_axes.append(axis)
	_size.append(radius*(1.18-coverage*.26))

func rock_code(source: String) -> String:
	return source.replace(" EMISSION=ALBEDO*(.061-.023*moss);", """
 vec4 cells=texture(nap_map,coord*6.01);
 float kale=texture(fluff,coord*10.43).r;
 float islands=smoothstep(.51,.78,.32*cells.b+.22*cells.a+.46*dapple+.15*kale);
 float edge_colour=smoothstep(-.084,.084,COLOR.g-COLOR.r);
 float cress=smoothstep(.31,.74,edge_colour+.73*(cells.a-.48)+.57*(kale-.18));
 float weathering=.27*islands*(1.-cress);
 vec3 base_rock=mix(vec3(.093,.069,.077),vec3(.392,.325,.285),.4*ore+.25*weather+.19*dapple+.16*cells.a);
 vec3 worn=base_rock*(.88+.19*weather-.26*cleft);
 vec3 leafy=coat_color(nap_sample(world),.21+.49*dapple)*(.49+.59*cells.a+.54*kale+.37*cells.b);
 ALBEDO=mix(worn,leafy,cress+weathering)*light;
 ALBEDO*=1.-.18*(1.-abs(cress*2.-1.));
 NORMAL=normalize(NORMAL+(VIEW_MATRIX[0].xyz*(cells.r-.5)+VIEW_MATRIX[2].xyz*(cells.g-.5))*.72*cress);
 BACKLIGHT=ALBEDO*(.11+.16*moss);
 EMISSION=ALBEDO*(.056-.022*moss);
 """)

func _grow_stone_moss() -> void:
	if _tips.is_empty():return
	var moss:=SurfaceTool.new()
	moss.begin(Mesh.PRIMITIVE_TRIANGLES)
	_random.seed=24928
	var first:=0
	for j in _tips.size():
		var p:=_tips[j]
		var axis:=_axes[j]
		var factor:=clampf(_size[j]*3.5,.7,1.25)
		var basis:=axis.cross(Vector3(.78,.1,.48)).normalized()
		var verdant:=.52+.23*sin(41.*p.x-26.*p.z)+.22*cos(p.y*43.+p.z*38.)
		var spread:=sin(27.*p.x+4.*p.y+8.*p.z)+.72*cos(37.*p.z-16.*p.y+5.*p.x)
		var colony:=smoothstep(-.52,.84,spread+.75*(verdant-.5))
		if _random.randf()>.044+.79*colony: continue
		factor*=.66+.42*colony+.18*_random.randf()
		var count:=_random.randi_range(3,6)
		for i in count:
			var a:=TAU*i/count+_range(-.36,.36)
			var radial:=basis.rotated(axis,a)
			var side:=radial.cross(axis)
			var h:=_range(.0055,.016)*factor
			var width:=h*_range(.117,.226)
			var base:=p-axis*.0027+radial*_range(.0,.0054)
			var curl:=radial*h
			var tint:=Color(.141,.182,.018).lerp(Color(.302,.368,.048),clampf(verdant*.75+_range(-.18,.29),0.,1.))
			for k in 3:
				var t:=k*.5
				var centre:=base+axis*h*(1.85*t-.85*t*t)+curl*(.13+.76*t*t)
				var span:=width*(1. if k==1 else .31)
				var normal:=(axis+Vector3.UP*.4+radial*(.59-t)).normalized()
				for direction in [-1.,1.]:
					moss.set_color(tint.darkened(.52*(1.-t)).lerp(Color(.367,.396,.054),t*t*.38))
					moss.set_normal(normal)
					moss.add_vertex(centre+side*span*direction)
				if k>0:
					for idx in [0,1,2,1,3,2]:moss.add_index(first+2*k-2+idx)
			first+=6
	if first==0:return
	var mat:=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.shader.code="""shader_type spatial;
render_mode cull_disabled;
void fragment(){
 NORMAL=FRONT_FACING ? NORMAL : -NORMAL;
 ALBEDO=COLOR.rgb;
 BACKLIGHT=ALBEDO*.65;
 EMISSION=ALBEDO*.19;
 ROUGHNESS=.88;
 SPECULAR=.16;
}"""
	var growth=_wood.install(moss.commit(),mat)
	growth.name="StoneSaxifrage"
	# Leaf tips are smaller than contact shadows. Keep the cap's silhouette.
	growth.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tips.clear()
	_axes.clear()
	_size.clear()
