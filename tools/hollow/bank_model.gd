extends RefCounted
## The bank in study 023 is photographed from the height of the trainer.
## Scatter in human metres. At the reverse angle a clover crown is a roof.
const Form := preload("res://features/hollow/art/forms.gd")
const NAP := preload("res://features/hollow/bank/pincushion.gdshader")
const LEAF := preload("res://features/hollow/bank/wood_sorrel.gdshader")
const PATCH := Rect2(-1.94,-.878,1.813,1.739)
const PRINT := Vector2(-.668,.122)
const STEM := Color("83a13d")
const PEARL := Color("fffbdf")
const ROSY := Color("f68caa")
const OLIVE := Color("6d9229")

var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var ground := Form.new()
var fuzz := Form.new()
var leaves := Form.new()
var stems := Form.new()
var petals := Form.new()
var gravel := Form.new()
var high := Form.new()

func build() -> Node3D:
	rng.seed = 89364
	noise.seed = 353
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	_moss()
	_undergrowth()
	_uphill()
	var garden := Node3D.new()
	garden.name = "SorrelBank"
	var s := ShaderMaterial.new()
	s.shader = NAP
	ground.finish(garden,"OakLoam",s,false)
	var pile := ShaderMaterial.new()
	pile.shader = NAP
	pile.set_shader_parameter("sprigs",true)
	fuzz.finish(garden,"CarpetMoss",pile,false)
	var green := ShaderMaterial.new()
	green.shader = LEAF
	green.set_shader_parameter("veins",true)
	var cream := ShaderMaterial.new()
	cream.shader = LEAF
	leaves.finish(garden,"Sorrel",green,false)
	petals.finish(garden,"Windflowers",cream,false)
	stems.finish(garden,"Filaments",cream,false)
	gravel.finish(garden,"RiverStones",null,false)
	high.finish(garden,"Bracken",green,false)
	for group in garden.get_children():
		group.owner = garden
		# Do not pay for individual leaf hairs in the wide approach.
		group.visibility_range_end = 64. if group.name==&"CarpetMoss" else 146.
		group.visibility_range_end_margin = 4.
	return garden

func _mound(p: Vector2) -> float:
	var carpet := .29+.16*sin(8.*p.x+4.*p.y)+noise.get_noise_2dv(p*5.61)*.63
	var underfoot := 1.-smoothstep(.101,.305,Vector2((p.x+.65)*.86,p.y-.063).length())
	var near_root := 1.-smoothstep(.073,.249,Vector2(p.x+1.23,p.y*.239).length())
	var undergrowth := smoothstep(.227,.477,absf(p.y))
	return clampf(carpet+undergrowth*.52+near_root*.54+underfoot*.743,.0,1.)

func _height(p: Vector2) -> float:
	var border := PATCH.size*.5-(p-PATCH.get_center()).abs()
	var edge := smoothstep(.0,.139,minf(border.x,border.y))
	var at := noise.get_noise_2dv(p*11.)*.021+noise.get_noise_2dv(p*36.)*.007
	var loam := .0032+_mound(p)*(.018+at)+noise.get_noise_2dv(p*8.9)*.006
	var on_shoe := 1.-smoothstep(.113,.317,Vector2(.75*(p.x+.602),p.y-.04).length())
	loam = lerpf(loam,.0158+at*.171,on_shoe)
	var on_leaf := 1.-smoothstep(.081,.134,p.distance_to(PRINT))
	loam = lerpf(loam,.0127+at*.05,on_leaf)
	return -p.x/3.-.012+lerpf(-.009,maxf(.001,loam),edge)

func _base(p: Vector2) -> Vector3:
	return Vector3(p.x,_height(p),p.y)

func _moss() -> void:
	const N := 152
	for y in N+1:
		for x in N+1:
			var uv := Vector2(float(x)/N,float(y)/N)
			var p := PATCH.position+PATCH.size*uv
			var across := _base(p+Vector2(.006,0.))-_base(p-Vector2(.006,0.))
			var ahead := _base(p+Vector2(0.,.006))-_base(p-Vector2(0.,.006))
			ground.put(_base(p),ahead.cross(across).normalized(),Color(_mound(p),0.,0.),uv)
		if y>0:
			ground.connect_strip((y-1)*(N+1),N,true)
	# A bed of small bent rosettes. Vary stem width and height with shade.
	for i in 12764:
		var p := Vector2(rng.randf_range(-1.611,-.293),rng.randf_range(-.458,.657))
		if i%2==0:
			p = Vector2(rng.randf_range(-1.427,-.466),rng.randf_range(.083,.462))
		var m := _mound(p)
		if m<rng.randf_range(.093,1.) or p.distance_to(PRINT)<.087: continue
		var underfoot := smoothstep(.122,.262,Vector2(.886*(p.x+.616),p.y-.055).length())
		var a := rng.randf()*TAU
		var extent := (1.+.385*noise.get_noise_2dv(p*17.))*(.32+.849*underfoot)
		var at := _base(p)-Vector3.UP*.00246
		for j in rng.randi_range(3,5):
			var n := Vector3(cos(a),0.,sin(a))
			var edge := n.cross(Vector3.UP)*rng.randf_range(.00047,.00128)*extent
			var tip := Vector3.UP*extent*rng.randf_range(.006,.016)
			var left := at+n*.00062
			var centre := left+tip*.667+n*.0021
			var end := left+tip+n*.0054
			var norm := (n*.78+Vector3.UP).normalized()
			var tint := Color(m,.0,.0)
			var q := fuzz.vertices.size()
			fuzz.put(left-edge*.49,norm,tint)
			fuzz.put(left+edge*.49,norm,tint,Vector2.RIGHT)
			fuzz.put(centre-edge,norm,tint,Vector2(0,.64))
			fuzz.put(centre+edge,norm,tint,Vector2(1,.64))
			fuzz.put(end,Vector3.UP,tint,Vector2(.5,1.))
			fuzz.triangles.append_array(PackedInt32Array([q,q+1,q+2,q+2,q+1,q+3,q+2,q+3,q+4]))
			a+=rng.randf_range(1.65,2.31)
	for i in 173:
		var p := Vector2(rng.randf_range(-1.465,-.28),rng.randf_range(-.54,.668))
		if p.distance_to(PRINT)<.153 or _mound(p)>.59: continue
		var tone := Color("855546").lerp(Color("e4c693"),rng.randf())
		var size := Vector3(.76,.48,.85)*rng.randf_range(.003,.017)
		gravel.oval(_base(p),size,tone,Basis(Vector3.UP,rng.randf()*TAU),8,5)

func _undergrowth() -> void:
	# Tufts tucked around the near fork and spaces between its toes.
	for spec in [[-1.16,.34,.119],[-1.21,.217,.12],[-1.12,.068,.069],
			[-1.068,.357,.052],[-1.38,-.30,.159],[-1.32,.42,.117],
			[-1.047,-.246,.131],[-.98,-.361,.144],[-.874,-.486,.21],
			[-.63,-.367,.087],[-.36,-.447,.171],[-.369,.26,.059],
			[-.85,.38,.082],[-.708,.343,.048],[-.553,.401,.082]]:
		var centre := Vector2(spec[0],spec[1])
		var span: float = spec[2]
		for i in rng.randi_range(5,9):
			var v := Vector2.from_angle(i*2.4)
			var p := centre+v*rng.randf_range(.0,.69)*span
			if p.distance_to(PRINT)<.143: continue
			var h := span*rng.randf_range(.313,.85)
			if i%2==0:
				_sorrel(_base(p),h,v)
			else:
				var tint := PEARL if rng.randf()<.53 else ROSY.lerp(Color("ffc1d3"),rng.randf())
				_bloom(_base(p),h,clampf(.25*h,.010,.036),tint)
	# A few dropped petals echo the flower colour in the far sunlight.
	for i in 17:
		var p := Vector2(rng.randf_range(-1.28,-.28),rng.randf_range(-.198,.482))
		if p.distance_to(PRINT)<.166 or (p.x>-.85 and p.y<.191): continue
		var axis := Basis(Vector3.BACK,-atan(1./3.))*Basis(Vector3.UP,rng.randf()*TAU)
		petals.oval(_base(p)+Vector3.UP*.005,Vector3(.010,.0021,.006)*rng.randf_range(.49,1.16),
			ROSY.lerp(PEARL,rng.randf()),axis,9,6,-.25)
	# The tips closest to the lens are shallow, leaving the print legible.
	for spec in [[-1.093,.412,.146],[-1.23,.391,.161],[-1.038,-.39,.304],
			[-1.386,-.409,.367],[-1.14,-.708,.598],[-.368,-.642,.351],[-1.036,.519,.172],[-1.108,.572,.185]]:
		var p := Vector2(spec[0],spec[1])
		_fan(_base(p),float(spec[2]),rng.randf()*TAU)

func _uphill() -> void:
	# The reverse angle faces uphill. Dress the banks above the root
	# without obscuring its ribbon, the slide or the hand gripping it.
	for i in 26:
		var side := -1. if i%2==0 else 1.
		var x := rng.randf_range(-4.4,-1.59)
		var z := side*rng.randf_range(.52,1.26)
		var h := rng.randf_range(.41,.934)
		if side>0. and x< -1.90:
			z+=1.36
			h*=.61
		elif side>0.:
			# Below the root the trainer passes behind the near frond.
			# Short new growth keeps the rim without crossing the foot.
			h*=.33
		_fan(Vector3(x,-x/3.-.031,z),h,rng.randf()*TAU)
	for i in 39:
		var x := rng.randf_range(-4.5,-1.43)
		var z := rng.randf_range(.57,1.21)*(-1. if i%2 else 1.)
		var h := rng.randf_range(.32,.642)
		if z>0. and x< -1.80:
			z+=1.35
			h*=.49
		_bloom(Vector3(x,-x/3.-.025,z),h,.104*h,PEARL if i%3 else ROSY)
	for i in 19:
		var x := rng.randf_range(-1.69,-.53)
		var z := rng.randf_range(-.79,-.39)
		var h := rng.randf_range(.18,.416)
		_bloom(Vector3(x,-x/3.-.014,z),h,.106*h,PEARL if i%3 else ROSY)

func _sorrel(at: Vector3, h: float, direction: Vector2) -> void:
	var tip := at+h*Vector3(direction.x*.51,.89,direction.y*.53)
	stems.path(at-Vector3.UP*.004,at+Vector3.UP*.47*h,tip,.033*h,.021*h,STEM,5,5)
	for i in 3:
		var dir := direction.rotated(i*TAU/3.)
		var end := tip+h*Vector3(.57*dir.x,.15+.12*dir.y,.57*dir.y)
		var c := OLIVE.lerp(Color("93b643"),rng.randf())
		_lamina(leaves,tip,end,.214*h,h*.104,c,true)

func _lamina(form: RefCounted, a: Vector3, b: Vector3, half: float, lift: float, c: Color, heart := false) -> void:
	var ray := a.direction_to(b)
	var tang := Vector3.UP.cross(ray).normalized()
	var up := ray.cross(tang).normalized()
	var rows := 9 if heart else 4
	var tint := c.srgb_to_linear()
	for j in rows+1:
		var s := float(j)/rows
		var pos := a.lerp(b,s)+Vector3.UP*lift*sin(PI*s)
		var w := half*pow(maxf(.036,sin(PI*pow(s,1.345 if heart else .882))),.65)
		for k: float in [-1.,0.,1.]:
			var centre := 1.-absf(k)
			var point: Vector3 = pos+tang*w*k+up*half*(1.-centre)*.34*sin(PI*s)
			if heart:
				point -= ray*centre*half*.39*pow(s,4.)
			var n := (up-.46*tang*k+ray*.41*(s-.35)).normalized()
			form.put(point,n,tint.lerp(tint.darkened(.41),1.-s),Vector2(.5+.5*k,s))
		if j: form.connect_strip(form.vertices.size()-6,2,true)

func _bloom(at: Vector3,h: float,r: float,c: Color) -> void:
	var turn := rng.randf()*TAU
	var tilt := Vector3(cos(turn)*.35,1.,sin(turn)*.29)
	var tip := at+tilt*h
	var middle := at+Vector3(.17,.731,.13)*h
	var start := at-Vector3(0.,minf(.011,h*.13),0.)
	stems.path(start,middle,tip,.067*r,.041*r,STEM,6,5)
	for i in 2:
		var k := .227+.218*i
		var p := start.lerp(middle,k).lerp(middle.lerp(tip,k),k)
		var a := turn+2.63*i
		var end := p+Vector3(cos(a),.77,sin(a))*.24*h
		_lamina(leaves,p,end,.44*r,.089*h,OLIVE)
	var n := Vector3(.523*cos(turn),rng.randf_range(.51,1.),.56+.26*sin(turn)).normalized()
	var crown := Basis(Quaternion(Vector3.UP,n))
	for i in 5:
		var axis := crown*Basis(Vector3.UP,turn+i*TAU/5.)*Basis(Vector3.BACK,.281+rng.randf_range(-.07,.12))
		petals.oval(tip+axis.x*.554*r,Vector3(.514,.131,.365)*r,c,axis,8,5,-.23)
	petals.oval(tip+n*r*.21,Vector3(.275,.201,.275)*r,Color("ffb32c"),crown,9,5)
	for i in 5:
		var exposed := n*.351+crown.x.rotated(n,i*TAU/5.)*.205
		petals.oval(tip+exposed*r,Vector3.ONE*r*.072,Color("ffe276"),Basis.IDENTITY,5,3)

func _fan(at: Vector3,h: float,turn: float) -> void:
	for i in 6:
		var a := turn+2.42*i
		var d := Vector3(cos(a),0.,sin(a))
		var tang := Vector3.UP.cross(d)
		var height := h*rng.randf_range(.61,1.09)
		var start := at-Vector3.UP*height*.06
		var end := at+height*(Vector3.UP*(.986-.14*i)+d*(.27+.13*i))
		var middle := at+height*(Vector3.UP*(1.082-.073*i)+d*.12)
		var shade := Color("628728").lerp(Color("afbc37"),rng.randf())
		stems.path(start,middle,end,.0097*height,.0024*height,shade,10,5)
		for j in 13:
			var f := .138+.0645*j
			var pivot := start.lerp(middle,f).lerp(middle.lerp(end,f),f)
			var slope := start.direction_to(middle).lerp(middle.direction_to(end),f).normalized()
			var length := height*(.045+.143*sin(PI*pow(f,.816)))
			for side in [-1.,1.]:
				var tip := pivot+(slope*.65+tang*.794*float(side))*length
				var tint := shade.lightened(.11*f)
				_lamina(high,pivot,tip,height*(.013+.017*sin(f*PI)),.12*length,tint)
