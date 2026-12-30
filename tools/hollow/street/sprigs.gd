extends "res://tools/hollow/street/joinery.gd"
## A small kit for hedge, gate and cherry. The flower cups and paired leaves
## can be seen from the back when the car turns or the wind moves a spray.

var rng := RandomNumberGenerator.new()
const DEG := 2.399963
const LIME := Color("93a83c")
const PINE := Color("32502a")
const POLLEN := Color("ffb83f")
const SHADE := Color("475b25")
const CREAM := Color("fff2d8")
const ROSE := Color("ea6288")
const LILAC := Color("9f83d8")

func stem(a: Vector3,b: Vector3,r: float,tone: Color) -> void:
	post(a,b,r,tone,.56,4)

func leaf(p: Vector3,dir: Vector3,width: float,base: Color,tip: Color,broad := false) -> void:
	var n := (dir.normalized()*.32+UP*.68).normalized()
	var across := n.cross(dir).normalized()
	if across.length_squared()<.4:
		across = Vector3.RIGHT
	var axis := dir.normalized()
	var size := dir.length()
	var fold := UP*size*.156
	var mid := p+dir*.48+fold
	var e := p+dir
	var a := vertices.size()
	var low := base.srgb_to_linear()
	var bright := tip.srgb_to_linear()
	put(p,(n-axis*.32).normalized(),low,Vector2(.0,.5))
	put(mid-across*width-fold*.54,(n-across*.43).normalized(),low.lerp(bright,.72),Vector2(.5,.0))
	put(mid,n,low.lerp(bright,.54),Vector2(.5,.5))
	put(mid+across*width-fold*.395,(n+across*.63).normalized(),low.lerp(bright,.86),Vector2(.5,1.))
	put(e,(n+axis*.78).normalized(),bright,Vector2(1.,.5))
	index(a,a+1,a+2)
	index(a,a+2,a+3)
	index(a+1,a+4,a+2)
	index(a+2,a+4,a+3)
	if broad:
		for j in 2:
			var side := -1. if j==0 else 1.
			var b := vertices.size()
			var edge := (n+across*side*.462).normalized()
			put(p+dir*.242+across*width*side*.846+fold*.434,edge,low.lerp(bright,.43),Vector2(.25,float(j)))
			put(e-dir*.25+across*width*side*.674+fold*.6,edge,bright,Vector2(.75,float(j)))
			index(a,b,a+1+j*2)
			index(a+1+j*2,b+1,a+4)

func bloom(p: Vector3,axis: Vector3,r: float,hue: Color,petals:=5,soft:=false) -> void:
	var n := axis.normalized()
	var d := (UP if absf(n.y)<.85 else Vector3.RIGHT).cross(n).normalized()
	var edge := hue.lerp(CREAM,.33).srgb_to_linear()
	var center := hue.lerp(Color("#c94b53"),.26).darkened(.153).srgb_to_linear()
	var twist := rng.randf()*TAU
	for j in petals:
		var out := d.rotated(n,twist+TAU*j/petals)
		var s := out.cross(n)
		var a := vertices.size()
		var k := r*rng.randf_range(.88,1.113)
		var w := k*.449*5./petals
		var mid := p+out*k*.615+n*k*.162
		var end := p+out*k+n*k*.39
		var bend := (n-out*.48).normalized()
		put(p,n,center,Vector2(.0,.5))
		put(mid+s*w+n*k*.079,(bend-s*.24).normalized(),edge,Vector2(.53,.0))
		put(mid,bend,hue.srgb_to_linear(),Vector2(.5,.5))
		put(mid-s*w+n*k*.079,(bend+s*.24).normalized(),edge,Vector2(.53,1.))
		put(end,(n-out*.66).normalized(),edge,Vector2(1.,.5))
		index(a,a+1,a+2)
		index(a,a+2,a+3)
		index(a+1,a+4,a+2)
		index(a+2,a+4,a+3)
		if soft:
			var tip := end-out*k*.095
			put(tip+s*w*.794,bend,edge,Vector2(.9,.09))
			put(tip-s*w*.794,bend,edge,Vector2(.9,.91))
			index(a+1,a+5,a+4)
			index(a+4,a+6,a+3)
	var face := vertices.size()
	put(p+n*r*.36,n,Color("#fff492").srgb_to_linear())
	for i in 7:
		var l := d.rotated(n,TAU*i/6.)
		put(p+(n*.055+l*.261)*r,(n+l*.48).normalized(),POLLEN.srgb_to_linear())
		if i>0: index(face,face+i+1,face+i)

func tuft(id: int) -> void:
	rng.seed = id*1474+29
	var tint := Color("#74902d") if id % 2==0 else Color("#a5ad30")
	for i in 21:
		var d := Vector3(cos(DEG*i),0.,sin(DEG*i))
		var blade := d*rng.randf_range(.06,.22)+UP*rng.randf_range(.073,.277)
		leaf(d*randf_length(i)-UP*.031,blade,.013+rng.randf()*.015,PINE,tint)
	if id==0 or id==3:
		return
	for i in 3:
		var d := Vector3(cos(DEG*i),0.,sin(DEG*i))
		var base := d*.117
		var at := d*rng.randf_range(.143,.235)+UP*rng.randf_range(.195,.354)
		stem(base,at,.005,SHADE)
		var shade := CREAM if id==1 else Color("#ffc043")
		bloom(at,UP+d*.56,rng.randf_range(.04,.057),shade,7)

func randf_length(i: int) -> float:
	return sqrt((i+.5)/21.)*.244

func mound(id: int) -> void:
	rng.seed = id*4832+488
	var tint := [ROSE,CREAM,LILAC,Color("#f88e6d"),Color("#ec6a99")][id] as Color
	for i in 27:
		var d := Vector3(cos(DEG*i),0.,sin(DEG*i))
		var p := d*rng.randf_range(.12,.364)+UP*rng.randf_range(.0,.23)
		var end := d*rng.randf_range(.132,.237)+UP*rng.randf_range(.03,.13)
		leaf(p,end,end.length()*.38,PINE,LIME,true)
		if i>10: continue
		var n := d*.72+UP*rng.randf_range(.16,1.18)
		var up := p+UP*rng.randf_range(.18,.246)
		stem(p,up,.009,PINE)
		for j in 6:
			var step := (Vector3(cos(DEG*j),0.,sin(DEG*j))*.68+UP*(j*.187-.485)).normalized()
			var pos := up+step*.084
			bloom(pos,n+step,rng.randf_range(.057,.102),tint.lightened(rng.randf()*.247),4)

func sprig(id: int) -> void:
	rng.seed=2922+id*391
	for i in 6:
		var d := Vector3(cos(DEG*i),0.,sin(DEG*i))
		var at := (d*.103+UP*rng.randf_range(-.053,.132))*rng.randf_range(.79,1.25)
		stem(Vector3.ZERO,at,.007,Color("88623a"))
		leaf(at*.4,d*.214+UP*rng.randf_range(-.073,.154),.073,SHADE,Color("#a4b721"),true)
		var tone := [Color("f48daa"),Color("ffe6dd"),Color("fa82a7"),Color("ec667d")][id] as Color
		bloom(at,d+UP*rng.randf_range(-1.42,1.2),rng.randf_range(.093,.129),tone.lightened(rng.randf()*.163),5,true)

func bushy(id:int) -> void:
	rng.seed=63341+id
	for i in 95:
		var h := (i+.5)/95.
		var up := (h-.48)*1.85
		var w := sqrt(1.-up*up)
		var n := Vector3(cos(DEG*i)*w,up,sin(DEG*i)*w)
		var len := rng.randf_range(.117,.213)
		var c := Color("#e1cc36") if id==1 else Color("#a7bf33")
		leaf(n*.413,n*len+UP*.042,len*.418,PINE.lerp(SHADE,h),c.darkened(.36*(1.-h)),true)
