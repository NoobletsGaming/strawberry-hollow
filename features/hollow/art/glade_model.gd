extends RefCounted
## Seated clearing, composed from 024B. Centred on Chibi's real seat. The
## path goes north along X=0. Keep the approach from the west and the first
## climb clear. Build once with tools/hollow/bake_glade.gd for the mobile
## renderer. The small mesh library used here is shared by the animal cast.
const Form := preload("res://features/hollow/art/forms.gd")
const Leaf := preload("res://features/hollow/art/heartleaf.gd")
const WOOD := preload("res://features/hollow/art/softwood.gdshader")
const LEAF := preload("res://features/hollow/art/lamina.gdshader")
const MOSS := preload("res://features/hollow/art/moss.gdshader")
const WATER := preload("res://features/hollow/silk/water.gdshader")
const YELLOW := Color("ffaf36")
const PALE := Color("fff1c7")
const ROSE := Color("ff90a9")
const GREEN := Color("6a8d2e")
const BLOOM := Color("cf6697")

var bark := Form.new()
var stems := Form.new()
var flecks := Form.new()
var flowers := Form.new()
var leaves := Form.new()
var roof := Form.new()
var poles := Form.new()
var dew := Form.new()
var ground := Form.new()
var turf := Form.new()
var rng := RandomNumberGenerator.new()

func build() -> Node3D:
	rng.seed = 874014
	_soil()
	_bower()
	_heart_cover()
	_in_bloom()
	_tufts()
	_pocket()
	var root := Node3D.new()
	root.name = "CloverBower"
	var wood := ShaderMaterial.new()
	wood.shader = WOOD
	wood.set_shader_parameter("bark",.87)
	var soft := ShaderMaterial.new()
	soft.shader = WOOD
	soft.set_shader_parameter("silk",.64)
	var greens := ShaderMaterial.new()
	greens.shader = LEAF
	var turf_mat := ShaderMaterial.new()
	turf_mat.shader = MOSS
	var soil_mat := ShaderMaterial.new()
	soil_mat.shader = MOSS
	soil_mat.set_shader_parameter("carpet",true)
	var beads := ShaderMaterial.new()
	beads.shader = WATER
	beads.set_shader_parameter("pinched",false)
	bark.finish(root,"Arch",wood,false)
	stems.finish(root,"Curls",soft,false)
	flowers.finish(root,"Blooms",soft,false)
	flecks.finish(root,"Lichen",soft,false)
	leaves.finish(root,"Hearts",greens,false)
	roof.finish(root,"Canopy",greens,false)
	poles.finish(root,"TallStems",soft,false)
	dew.finish(root,"DiamondDust",beads,false)
	ground.finish(root,"Carpet",soil_mat,false)
	turf.finish(root,"Tufts",turf_mat,false)
	for item in root.get_children():
		item.owner = root
		item.visibility_range_end = 17.0
		item.visibility_range_end_margin = 2.5
	return root

func _soil() -> void:
	const STEPS := 72
	for j in STEPS+1:
		var z := lerpf(-2.96,2.53,j/float(STEPS))
		for i in STEPS+1:
			var x := lerpf(-2.32,4.34,i/float(STEPS))
			var p := Vector3(x,_level(x,z),z)
			ground.put(p,Vector3.UP,Color.WHITE,Vector2(x,z))
		if j > 0:
			ground.connect_strip(ground.vertices.size()-2*(STEPS+1),STEPS,true)

func _level(x: float, z: float) -> float:
	var a := .004*cos(x*21.+z*18.)+.003*sin(z*33.-x*8.)
	var roll := .027+.031*sin(x*7.+z*3.1)+.009*sin(z*17.+x*11.)
	var near := smoothstep(.36,.93,absf(z+.13))*smoothstep(.44,.95,absf(x))
	return .029+a+maxf(.0,roll)*near

func _bower() -> void:
	# A folded crook against the tall blades. Twist the longitudinal
	# ridges together under the bark. The tiny mushroom families sit at
	# different heights, largely in its shade.
	_root(Vector3(-1.12,-.13,-.65),Vector3(-.65,.31,-.61),Vector3(-1.18,1.15,-.50),Vector3(.31,1.81,-.65),.31,.102,63)
	_root(Vector3(-1.6,.18,-1.),Vector3(-1.13,1.27,-1.21),Vector3(-.22,1.12,-1.68),Vector3(-.75,-.03,-2.29),.26,.134,57)
	_root(Vector3(-1.16,.66,-.69),Vector3(-.88,.06,-.84),Vector3(-.64,.30,-1.44),Vector3(-.46,.023,-1.64),.149,.053,36)
	_root(Vector3(-1.5,.06,-.17),Vector3(-1.28,.19,.14),Vector3(-1.11,.07,.24),Vector3(-.48,.038,.34),.17,.042,27)
	_root(Vector3(.87,-.05,-2.72),Vector3(1.47,.23,-3.08),Vector3(1.58,1.53,-3.17),Vector3(2.91,.37,-3.12),.10,.36,68)
	_root(Vector3(4.42,.08,-2.86),Vector3(3.64,1.04,-2.42),Vector3(2.78,-.08,-2.68),Vector3(2.17,.015,-1.32),.36,.058,55)
	_root(Vector3(4.65,.03,-1.85),Vector3(4.25,.36,-1.77),Vector3(3.68,2.16,-1.56),Vector3(2.22,2.29,-.98),.20,.06,42)
	# The fine broken spur points toward the centre above the path.
	_root(Vector3(-.49,1.04,-1.56),Vector3(.08,.98,-1.32),Vector3(.57,1.2,-1.57),Vector3(.86,1.31,-1.83),.055,.017,12)
	for pair in [[Vector3(-.74,.08,-.69),.84],[Vector3(-.9,.14,-1.14),.49],
			[Vector3(-.18,.065,-1.03),.68],[Vector3(.913,.068,-1.82),.58],
			[Vector3(3.15,.017,-1.33),.78],[Vector3(1.86,.03,-1.58),.56]]:
		var at: Vector3 = pair[0]
		var k: float = pair[1]
		_mushroom(at,.30*k,.151*k)
		_mushroom(at+Vector3(.124,.0,.068)*k,.17*k,.092*k)
		_mushroom(at+Vector3(-.12,.025,.055)*k,.123*k,.076*k)
	for plant in [[Vector3(.14,.02,-1.29),.85], [Vector3(.29,.02,-1.56),1.10],
			[Vector3(1.38,.02,-2.04),.64],[Vector3(1.55,.02,-2.23),.79],
			[Vector3(2.45,.05,-1.58),.35], [Vector3(-.67,.02,-.30),.43]]:
		_fern(plant[0],plant[1])

func _root(a: Vector3,b: Vector3,c: Vector3,d: Vector3,r0: float,r1: float, tufts: int) -> void:
	var pts := PackedVector3Array()
	var radii := PackedFloat32Array()
	const STEPS := 24
	for j in STEPS+1:
		var t := j/float(STEPS)
		var k := lerpf(r0,r1,t)
		var point := a.bezier_interpolate(b,c,d,t)+Vector3(.07*sin(t*PI*3.),.062*sin(t*PI*5.),.052*cos(t*PI*4.))*k
		pts.append(point)
		radii.append(k*(1.+.09*sin(t*PI*5.)))
	bark.twig(pts,radii,Color("835039"),18,.114,.62)
	for i in 22:
		var angle := TAU*i/22.
		var x := Vector3.BACK
		var track := PackedVector3Array()
		var widths := PackedFloat32Array()
		for j in STEPS+1:
			var dir := pts[maxi(0,j-1)].direction_to(pts[mini(STEPS,j+1)])
			if absf(x.dot(dir))>.967: x=Vector3.RIGHT
			x = x.slide(dir).normalized()
			var at := pts[j]+x.rotated(dir,angle+j*.038+sin(i+j*.64)*.11)*radii[j]*.97
			track.append(at)
			widths.append((.088+.055*sin(i*7.+j*.47))*radii[j])
		var colour := [Color("56362a"),Color("a16340"),Color("6c4532")][i%3] as Color
		bark.twig(track,widths,colour,6,.14,.42)
	for i in tufts*2:
		var t := rng.randf_range(.03,.98)
		var f := floori(STEPS*t)
		var axis := pts[f].direction_to(pts[f+1])
		var n := Vector3(0,1,.73).slide(axis).normalized().rotated(axis,rng.randf_range(-.85,.81))
		var p := pts[f].lerp(pts[f+1],fposmod(STEPS*t,1.))+n*radii[f]*1.056
		_lichen(p,clampf(radii[f]*rng.randf_range(.24,.58),.016,.064))
		if i%7==0 and radii[f]>.13:
			_star(p+Vector3.UP*.064,rng.randf_range(.024,.077),PALE if i%2==0 else ROSE)

func _lichen(at: Vector3,r: float) -> void:
	var c := Color("53642b").lerp(Color("97a333"),rng.randf())
	flecks.oval(at,Vector3(r,r*.68,r*.8),c.darkened(.19),Basis.IDENTITY,8,5,-.16,.35)
	for j in 7:
		var a := rng.randf()*TAU
		var h := rng.randf_range(.17,1.35)
		var n := Vector3(cos(a)*cos(h),sin(h),sin(a)*cos(h))
		var m := at+r*n*.59
		var dir := n+Vector3.UP*.51
		flecks.oval(m+dir*r*.21,Vector3(.11,.53+.172*sin(j*2.8),.115)*r,c.lightened(rng.randf()*.17),
			Basis(Quaternion(Vector3.UP,dir.normalized())),5,4,-.18)

func _mushroom(at: Vector3,h: float, r: float) -> void:
	var top := at+Vector3(-.12,1.,0.)*h
	stems.path(Vector3(at.x,-.035,at.z),at+Vector3(.09,.6,.07)*h,top,.156*h,.091*h,Color("f1c592"),7,10,.067)
	var sun := Color("c87c41").lerp(Color("9d4927"),rng.randf()*.82)
	flowers.oval(top,Vector3(r,.59*r,r),sun,Basis(Vector3.BACK,.085),18,10,.48)
	flowers.oval(top-Vector3.UP*.21*r,Vector3(1.04*r,.14*r,1.04*r),Color("e8b981"),Basis(Vector3.BACK,.085),16,7)
	for i in 13:
		var a := rng.randf()*TAU
		var u := rng.randf_range(.17,.9)
		var p := top+Vector3(cos(a)*u,.55*sqrt(1.-u*u)-.19*u,sin(a)*u)*r
		flowers.oval(p,Vector3.ONE*r*rng.randf_range(.039,.084),PALE,Basis.IDENTITY,6,4)

func _fern(at: Vector3,h: float) -> void:
	var top := at+Vector3(-.12,1.,.0)*h
	stems.path(at,at+Vector3(-.25,.65,.13)*h,top,minf(.021,h*.046),minf(.013,h*.026),Color("7c9827"))
	var pts:=PackedVector3Array()
	var widths:=PackedFloat32Array()
	for i in 33:
		var t := i/32.
		var a := PI-4.3*PI*t
		var m := top + minf(.56,h)*(Vector3(.157,0,0)+Vector3(cos(a),sin(a),.04*t)*.157*(1.-.91*t))
		pts.append(m)
		widths.append(minf(h,.56)*lerpf(.026,.012,t))
	stems.twig(pts,widths,Color("b0ae2e"),8)
	for i in 12:
		var f := i/12.
		var p := at.lerp(at+Vector3(-.25,.65,.13)*h,f).lerp((at+Vector3(-.25,.65,.13)*h).lerp(top,f),f)
		for side: float in [-1.,1.]:
			stems.capsule(p,p+h*Vector3(.046*side,.055,0),.014*h,Color("92a82b"),.65,-.27,6)

func _heart_cover() -> void:
	Leaf.whorl(roof,poles,Vector3(1.35,-.06,-1.33),Vector3(1.57,1.32,-1.16),
		Vector3(.986,1.445,-.89),.89,Vector3(-.09,1.,-.415),-.26,Color("758d18"),3,true)
	Leaf.whorl(roof,poles,Vector3(-2.17,.14,-.83),Vector3(-1.91,1.45,-1.0),
		Vector3(-.83,2.2,-.86),1.24,Vector3(-.23,.96,-.45),.39,Color("5e821d"),3,true)
	Leaf.whorl(roof,poles,Vector3(4.54,-.05,-1.12),Vector3(4.28,1.87,-1.18),
		Vector3(2.33,1.88,-.46),.86,Vector3(.26,1.,-.28),-.62,Color("788f24"),3,true)
	for stem in [Vector3(-.54,.76,-1.04),Vector3(.055,.88,-1.85),
			Vector3(1.72,.53,-1.69),Vector3(1.87,1.03,-1.81),
			Vector3(3.04,1.36,-2.28),Vector3(3.91,.64,-1.91)]:
		var k := rng.randf_range(.19,.36)
		Leaf.whorl(roof,poles,Vector3(stem.x-.22,.0,stem.z-.14),stem-Vector3(.055,.38,.03),stem,k,
			Vector3(.12,.88,.31),rng.randf()*TAU,Color("87a832"))
	for i in 64:
		var x := rng.randf_range(-1.63,4.0)
		var z := rng.randf_range(-2.23,-1.22)
		if x>-.41 and x<.73: continue
		_scatter(Vector3(x,.02,z),rng.randf_range(.16,.62))
	for i in 31:
		var x := rng.randf_range(-1.82,3.6)
		if x>-.24 and x<3.82: continue
		_scatter(Vector3(x,.01,rng.randf_range(-1.25,.14)),rng.randf_range(.093,.37))
	for plant: Vector3 in [Vector3(-.56,.11,.81),Vector3(-.19,.17,.96),
			Vector3(-.014,.07,1.026),Vector3(1.725,.094,.973),Vector3(1.98,.19,.72),
			Vector3(2.33,.27,.47),Vector3(-.85,.22,.44)]:
		var size := rng.randf_range(.137,.246)
		Leaf.whorl(leaves,stems,plant-Vector3.UP*(plant.y+.02),plant-Vector3(.035,.086,0.),
			plant,size,Vector3(.35,.66,.96),rng.randf()*TAU,Color("81992c"),3,true)

func _scatter(at: Vector3,h: float) -> void:
	var mid := at+Vector3(rng.randf_range(-.52,.52),.69,-.24)*h
	var tip := mid+Vector3(rng.randf_range(-.55,.4),.31,.09)*h
	var up := Vector3(rng.randf_range(-.55,.48),1.,rng.randf_range(.18,.84))
	var size := h*rng.randf_range(.33,.61)
	var green := GREEN.lerp(Color("97bd43"),rng.randf())
	var angle := rng.randf()*TAU
	Leaf.whorl(leaves,stems,at,mid,tip,size,up,angle,green)
	if h>.32:
		# Use a real ridge vertex. No droplets hanging above the leaf.
		var idx := leaves.vertices.size()-3*11+5
		var drop := size*rng.randf_range(.032,.086)
		var p := leaves.vertices[idx]+leaves.normals[idx]*drop*.61
		dew.oval(p,Vector3.ONE*drop,Color.WHITE,Basis.IDENTITY,9,5)

func _in_bloom() -> void:
	for bed: Vector3 in [Vector3(-.74,.0,.18),Vector3(-.68,.015,.53),
			Vector3(-1.5,.03,-.2),Vector3(-.52,.03,-.93),Vector3(.75,.012,-1.64),
			Vector3(.742,.001,-1.90),Vector3(-1.16,.045,-.67),Vector3(1.76,.042,-1.72),
			Vector3(2.16,.019,-.06),Vector3(2.46,.039,.15),Vector3(3.16,.028,-.43),
			Vector3(3.7,.032,-.58),Vector3(1.64,.01,.88),Vector3(-.19,.011,.89),
			Vector3(.27,.01,.96),Vector3(-.88,.036,.79),Vector3(1.86,.01,1.14)]:
		var colour := PALE if bed.z<0.0 and rng.randf()>.35 else ROSE.lerp(BLOOM,rng.randf()*.61)
		for i in rng.randi_range(3,7):
			var root := bed+Vector3(rng.randf_range(-.17,.17),0,rng.randf_range(-.16,.16))
			var h := rng.randf_range(.041,.141) if bed.z>.34 else rng.randf_range(.08,.225)
			var tip := root+Vector3(.16,1.,.18)*h+Vector3.UP*_level(root.x,root.z)
			var size := rng.randf_range(.027,.066)
			stems.path(root-Vector3.UP*.027,root+Vector3(-.25,.7,.04)*h,tip,.0056,.0034,Color("6e8b37"),5,6)
			_star(tip,size,colour)
			for s: float in [-1.,1.]:
				var k := Vector3(s,.43,.21).normalized()
				stems.oval(root+k*size,Vector3(.49,1.,.4)*size,GREEN,Basis(Quaternion(Vector3.UP,k)),7,4,-.20)

func _star(tip: Vector3,r: float,c: Color) -> void:
	var n := Vector3(rng.randf_range(-.69,.69),rng.randf_range(.29,1.),.73).normalized()
	var axis := Basis(Quaternion(Vector3.UP,n))
	var start := rng.randf()*TAU
	var petals := rng.randi_range(5,6)
	for i in petals:
		var turn := axis.rotated(n,start+i*TAU/petals)
		var tilt := turn.rotated(turn.z,.21)
		flowers.oval(tip+tilt.x*.55*r,Vector3(.515,.184,.34)*r,c,tilt,8,6)
	flowers.oval(tip+n*r*.12,Vector3(.28,.22,.28)*r,YELLOW,axis,10,6)
	for j in 5:
		var dir := axis.x.rotated(n,j*TAU/5.)
		flowers.oval(tip+n*r*.29+dir*.186*r,Vector3.ONE*r*.077,Color("ffda52"),Basis.IDENTITY,5,4)

func _tufts() -> void:
	# Small, round-ended bent blades. Unequal clusters leave the central
	# yellow patch quiet. A single indexed surface, no alpha or overdraw.
	for i in 5450:
		var x := rng.randf_range(-1.56,3.79)
		var z := rng.randf_range(-1.92,1.68)
		var weight := smoothstep(.24,1.21,Vector2(x-.81,z*1.42).length())
		var factor := (.60+.36*weight)*rng.randf_range(.60,1.36)
		if minf(Vector2(x,z).length(),Vector2(x-1.50,z).length()) < .30:
			factor *= .37
		if x>.49 and x<1.27 and z>-.25 and z<.65:
			factor*=.39
		var at := Vector3(x,_level(x,z)-.008,z)
		var angle := rng.randf()*TAU
		for j in rng.randi_range(3,6):
			var n := Vector3(cos(angle),0,sin(angle))
			var edge := n.cross(Vector3.UP)*factor*rng.randf_range(.004,.014)
			var start := at+n*.005*factor
			var up := Vector3.UP*factor*rng.randf_range(.018,.059)
			var centre := start+up*.63+n*.013*factor
			var point := start+up+n*.027*factor
			var tint := Color("747f20").lerp(Color("9ab12d"),rng.randf()).srgb_to_linear()
			var normal := (.8*n+Vector3.UP).normalized()
			var q := turf.vertices.size()
			turf.put(start-edge*.34,normal,tint,Vector2.ZERO)
			turf.put(start+edge*.34,normal,tint,Vector2.RIGHT)
			turf.put(centre-edge,normal,tint,Vector2(0,.68))
			turf.put(centre+edge,normal,tint,Vector2(1,.68))
			turf.put(point,Vector3.UP,tint,Vector2(.5,1.))
			turf.triangles.append_array(PackedInt32Array([q,q+1,q+2,q+2,q+1,q+3,q+2,q+3,q+4]))
			angle+=rng.randf_range(1.35,2.31)

## The bank falls away behind the two friends. These need low horizontal
## lines to show the scale of the doorway under the clover, and an opening
## either side of the path for walking back once the meeting is over.
func _pocket() -> void:
	rng.seed = 425124
	_root(Vector3(-1.79,.15,-1.64),Vector3(-1.1,1.87,-1.8),Vector3(-.1,.77,-1.97),Vector3(.51,.202,-1.97),.279,.08,96)
	_root(Vector3(-1.39,.59,-1.05),Vector3(-.62,.77,-1.21),Vector3(-.16,.18,-1.45),Vector3(.58,-.09,-1.37),.178,.052,76)
	_root(Vector3(-1.3,.597,-1.17),Vector3(-.37,.71,-1.6),Vector3(.26,.5,-1.65),Vector3(.431,.226,-1.99),.13,.049,49)
	_root(Vector3(1.28,.019,-1.76),Vector3(1.72,.28,-1.38),Vector3(2.75,.85,-1.21),Vector3(3.62,.096,-1.68),.061,.214,69)
	for i in 4:
		var c := [Vector3(-.47,.603,-1.23),Vector3(.23,.151,-1.48),
			Vector3(-.83,.765,-.69),Vector3(2.71,.375,-.99)][i] as Vector3
		var r := rng.randf_range(.050,.103)
		var honey := Color("99512a")
		for j in 6:
			var root := c + Vector3(rng.randf_range(-.12,.12),rng.randf_range(-.05,.053),rng.randf_range(-.07,.01))
			var k := r*rng.randf_range(.44,1.2)
			var top := root+Vector3(.22,.882,.53)*k
			stems.path(root-Vector3.UP*k*.64,root+Vector3(.31,.46,.55)*k,top,.15*k,.121*k,Color("eac296"),5,7,.045)
			var axis := Basis(Vector3.BACK,.147*sin(j*1.8))
			flowers.oval(top,Vector3(.76,.36,.71)*k,honey.lerp(Color("d48347"),j/7.),axis,13,7,.21,.22)
			flowers.oval(top-Vector3.UP*.134*k,Vector3(.79,.087,.74)*k,Color("eac08c"),axis,11,5)
	for spot: Vector3 in [Vector3(-1.09,.981,-.50),Vector3(-.67,1.201,-1.42),Vector3(-.86,.565,.23),
			Vector3(-.747,1.496,-.50),Vector3(.18,.24,-1.54),Vector3(2.154,.18,-.945),
			Vector3(2.467,.295,-.87),Vector3(-.88,.14,.47)]:
		for i in 9:
			var at := spot+Vector3(rng.randf_range(-.12,.17),rng.randf_range(-.08,.16),rng.randf_range(-.056,.051))
			var green := Color("719324").lerp(Color("9ca845"),rng.randf())
			var tip := at+Vector3(rng.randf_range(-.028,.028),rng.randf_range(.046,.112),.026)
			stems.path(at-Vector3.UP*.021,at+Vector3(.013,.042,.01),tip,.004,.0029,green,4,5)
			_star(tip,rng.randf_range(.026,.064),PALE if i%3 == 1 else ROSE.lerp(Color("e6799e"),rng.randf()))
			if i%3==0:
				Leaf.whorl(leaves,stems,at-Vector3(0,.067,.05),at,at+Vector3(.042,.018,.052),
					rng.randf_range(.048,.159),Vector3(.34,1.,.64),rng.randf()*TAU,green)
	# Dew beads catch the backlight above the shelter of the curled fronds.
	for group in 5:
		var base := [Vector3(-.59,.293,-.54),Vector3(1.86,.356,-1.49),Vector3(.621,.051,-2.147),
			Vector3(1.201,.095,-1.937),Vector3(-.78,.61,-1.327)][group] as Vector3
		var tip := base+Vector3(rng.randf_range(-.09,.13),rng.randf_range(.158,.346),.082)
		Leaf.whorl(leaves,stems,base-Vector3.UP*.183,(base+tip)*.5+Vector3(.123,.024,0),tip,
			rng.randf_range(.196,.293),Vector3(-.139,.864,.53),rng.randf()*TAU,Color("85a135"))
		for j in 24:
			var index := leaves.vertices.size()-1-rng.randi_range(3,281)
			var d := rng.randf_range(.002,.012)
			dew.oval(leaves.vertices[index]+leaves.normals[index]*.58*d, Vector3.ONE*d,Color.WHITE,Basis.IDENTITY,7,5)
