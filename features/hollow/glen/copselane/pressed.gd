extends Node3D
## The scent comes from a flower Chibi has pressed into her existing seed book.
## One stitched spread and six small silhouettes. The pressed pigment and marks
## come from the original seed, including the player's own crosses.
const PAINT := preload("res://features/hollow/glen/copselane/pressed.gdshader")
const SEEDS := preload("res://features/hollow/glen/seed_book.gd")
const GRAIN := preload("res://features/hollow/glen/rain/grain.gd")
const LEATHER := Color("874635")
const CHAMOIS := Color("ce8663")
const LEAF := Color("7a9151")
const CREAM := Color("fbe4b0")
const PAGE := Color("fff2c8")
const GOLD := Color("d79632")
const WING := .120
const REACH := .086
const CENTRE := Vector2(.060,.024)
const ANGLE := .163
var printed := ""
var bound: MeshInstance3D
var petals: MeshInstance3D
var _mat: ShaderMaterial

class Page:
	var tool := SurfaceTool.new()
	var n := 0

	func _init() -> void:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	func v(p: Vector3, uv: Vector2, kind: float, tone: Color) -> int:
		tool.set_color(tone.srgb_to_linear())
		tool.set_uv(uv)
		tool.set_uv2(Vector2(kind,.0))
		tool.add_vertex(p)
		n += 1
		return n-1

	func tri(i: int,j: int,k: int) -> void:
		tool.add_index(i)
		tool.add_index(j)
		tool.add_index(k)

	func strip(i: int,j: int) -> void:
		tri(i,j,i+1)
		tri(i+1,j,j+1)

	func finish() -> ArrayMesh:
		tool.generate_normals()
		return tool.commit()

static func sheet(at: Vector2, above := .0) -> Vector3:
	var spread := absf(at.x)/WING
	var curl := .003*pow(spread,3.)*sin(21.*at.y+1.3*spread)
	return Vector3(at.x,.006+above+ANGLE*absf(at.x)+curl+.003*sin(PI*spread),at.y)

static func flower() -> Vector3:
	return sheet(CENTRE,.006)

static func hold(which: int,side := 0) -> Vector3:
	return sheet(Vector2(-.068 if which==0 else .068,-.060 if side==0 else .060),-.014)

func setup() -> void:
	if bound:
		return
	name = "APageFromTheSeedBook"
	_mat = ShaderMaterial.new()
	_mat.shader = PAINT
	bound = _part("UnbleachedPaper")
	petals = _part("WhatGrew")
	bound.mesh = _paper()

func _part(label: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.material_override = _mat
	add_child(part)
	return part

## Each little stack has a rolled fore-edge and covers thick enough to see
## between her palms. The valley at x=0 is the shared hinge.
func _folio(b: Page,side: float,surface: float,lower: float,extra: float,
		tint: Color,rim: Color,underside: bool) -> void:
	const ROWS := 10
	const COLUMNS := 9
	var columns := COLUMNS+1
	var corners := PackedVector2Array()
	var tile := b.n
	for k in ROWS+1:
		var v := 2.*k/ROWS-1.
		for j in columns:
			var u := float(j)/COLUMNS
			var fold := u*u*v*v
			var loose := .0018*sin(v*4.+u+1.)*u
			var mark := Vector2(side*((WING+extra)*u-.006*fold+loose),v*(REACH+extra-.005*fold))
			corners.append(mark)
			var c := tint.lerp(rim,.1*pow(u,6.))
			b.v(sheet(mark,surface),Vector2(u,v),.0 if not underside else 2.,c)
			if j>0 and k>0:
				var i := tile+(k-1)*columns+j-1
				b.strip(i,i+columns)
	var ring: Array[int] = []
	for j in COLUMNS:
		ring.append(j)
	for k in ROWS:
		ring.append(k*columns+COLUMNS)
	for j in COLUMNS:
		ring.append(ROWS*columns+COLUMNS-j)
	for k in ROWS:
		ring.append((ROWS-k)*columns)
	var first := b.n
	for k in ring:
		var q := corners[k]
		b.v(sheet(q,surface),Vector2.ZERO,1.,tint)
		b.v(sheet(q,lower),Vector2.DOWN,1.,rim)
	for i in ring.size():
		b.strip(first+i*2,first+posmod(i+1,ring.size())*2)
	if underside:
		var a := b.n
		for q in corners:
			b.v(sheet(q,lower),Vector2.ZERO,2.,rim)
		for k in ROWS:
			for j in COLUMNS:
				var i := a+k*columns+j
				b.strip(i+columns,i)

static func _stroke(b: Page,from: Vector2,to: Vector2,radius: float,offset: float,ink: Color) -> void:
	var normal := (to-from).normalized().orthogonal()*radius
	var first := b.n
	for i in 5:
		var t := .25*i
		var middle := from.lerp(to,t)
		b.v(sheet(middle-normal,offset),Vector2(-1.,t),4.,ink)
		b.v(sheet(middle+normal,offset),Vector2(1.,t),4.,ink.lightened(.12))
		if i>0:
			b.strip(first+(i-1)*2,first+i*2)

static func _leaf(b: Page,from: Vector2,to: Vector2,half_width: float,
		rise: float,root: Color,tip: Color,bend := .05,shape := .58) -> void:
	var edge := (to-from).normalized().orthogonal()*half_width
	var start := b.n
	for n in 10:
		var u := float(n)/9.
		var roll := maxf(.0,sin(PI*u))
		var swelling := .008+pow(roll,shape)*(.63+.63*u)
		for j in 5:
			var q := .5*j-1.
			var mark := from.lerp(to,u)+edge*(swelling*q+bend*roll)
			var tint := root.lerp(tip,clampf(u+.13*q*q,.0,1.))
			b.v(sheet(mark,rise+.0006*roll*(1.-q*q)),Vector2(q,u),3.,tint)
			if n>0 and j>0:
				var k := start+(n-1)*5+j-1
				b.strip(k,k+5)

static func _round(b: Page,at: Vector2,rad: float,lift: float,tone: Color) -> void:
	var i := b.v(sheet(at,lift+.001),Vector2.ZERO,4.,tone.lightened(.13))
	for j in 14:
		var end := at+Vector2.from_angle(TAU*j/14.)*rad
		b.v(sheet(end,lift),Vector2.ZERO,4.,tone)
	for j in 14:
		b.tri(i,i+j+1,i+(j+1)%14+1)

func _paper() -> ArrayMesh:
	var b := Page.new()
	for side in [-1.,1.]:
		_folio(b,side,-.010,-.014,.004,CHAMOIS,LEATHER,true)
		_folio(b,side,.0,-.010,.0,PAGE,CREAM,false)
	# A sketched green frond on the facing page. No invented lettering.
	_stroke(b,Vector2(-.072,-.050),Vector2(-.045,.046),.0018,.001,LEAF)
	for k in 3:
		var mid := Vector2(-.065+.006*k,-.024+.022*k)
		_leaf(b,mid,mid+Vector2(-.028,.015),.009,.0016,LEAF,Color("bbc877"))
		_leaf(b,mid,mid+Vector2(.019,.021),.008,.0015,LEAF,Color("adc078"))
	for k in 6:
		var z := -.060+.022*k
		_stroke(b,Vector2(-.003,z),Vector2(.003,z+.008),.0018,.002,Color("ad6550"))
	# A fixed sewn-in marker peeks out below the stack.
	_stroke(b,Vector2(-.026,-.071),Vector2(-.032,-.111),.006,-.004,Color("b45748"))
	return b.finish()

func print_line(code: String) -> void:
	if not SEEDS.valid(code) or printed==code:
		return
	printed = code
	var b := Page.new()
	var kind := SEEDS.gene(code,SEEDS.SHAPE)
	var tint := SEEDS.gene(code,SEEDS.MARKS)
	var dark: Color = GRAIN.DARK[tint]
	var light: Color = GRAIN.LIGHT[tint]
	var length: float = [.035,.034,.032,.030,.034,.037][kind]
	var width: float = [.017,.013,.014,.021,.009,.010][kind]
	var n: int = [5,6,6,4,10,7][kind]
	_stroke(b,Vector2(.073,-.063),CENTRE,.0018,.001,LEAF)
	_leaf(b,Vector2(.070,-.042),Vector2(.029,-.017),.010,.0016,LEAF,Color("9ab260"))
	_leaf(b,Vector2(.068,-.028),Vector2(.096,-.008),.008,.0017,LEAF,Color("a8c17c"))
	for j in n:
		var radius := length*(1.+.08*sin(5.*j))
		var a := TAU*j/float(n)+.69
		var u := Vector2.from_angle(a)
		var start := CENTRE+.006*u
		var end := CENTRE+radius*u
		var base := .0024+.00048*(j%2)
		_leaf(b,start,end,width,base,dark,light,.22*sin(a*2.),.36 if kind==3 else .65)
		if tint==4:
			_round(b,start.lerp(end,.68),.0017,base+.001,dark.darkened(.23))
		elif tint==1 or tint==5:
			_stroke(b,start,start.lerp(end,.77),.0013,base+.001,light)
	_round(b,CENTRE,.009,.005,GOLD)
	for k in 7:
		var petal := Vector2.from_angle(TAU*k/7.)*.006
		_round(b,CENTRE+petal,.0018,.006,CREAM)
	petals.mesh = b.finish()
