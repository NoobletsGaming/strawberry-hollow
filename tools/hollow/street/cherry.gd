extends RefCounted
## Sculpt one flowering cherry for the stand of trees, and one low bough
## across the end of the lane. All distances are measured in the street.
const FORM := preload("res://features/hollow/art/forms.gd")
const ORCHARD := preload("res://features/hollow/art/orchard.gdshader")
const TINT := [Color("d45488"),Color("ff8cac"),Color("ec658d"),Color("f4809a"),Color("ffadc1")]
const WOOD := Color("98613f")
const UP := Vector3.UP
const PLANE := Vector3(.844,0.,-.537)
const FACE := Vector3(.537,-.054,.842)
var branch := FORM.new()
var foliage := FORM.new()
var flowers := FORM.new()
var buds := FORM.new()
var clusters := FORM.new()
var rng := RandomNumberGenerator.new()
var fine := false

func _leaf(point: Vector3, direction: Vector3, axis: Vector3, size: float) -> void:
	var vein := direction.normalized()
	var side := axis.cross(vein).normalized()
	if side.is_zero_approx():return
	var normal := vein.cross(side)
	var width := size*rng.randf_range(.248,.37)
	var yellow := rng.randf_range(.0,.9)
	var mid := Color("5b861c").lerp(Color("adbb2b"),yellow).srgb_to_linear()
	var curl := rng.randf_range(.12,.29)
	var twist := rng.randf_range(-.73,.65)
	var sweep := rng.randf_range(-.12,.11)
	var steps := 9 if fine else 4
	var sides := 4 if fine else 2
	for j in steps+1:
		var t := float(j)/steps
		var edge := pow(maxf(.0001,sin(t*PI)),.91)*(1.16-.38*t)
		if fine:edge*=1.03 if j%2 else .95
		var rib := point+size*(vein*t+normal*(curl*sin(PI*t)-.14*t*t)+side*sweep*sin(PI*t))
		var tangent := side.rotated(vein,t*twist)
		var face := vein.cross(tangent)
		for k in sides+1:
			var f := 2.*float(k)/sides-1.
			var v := rib+width*edge*(tangent*f+face*.34*absf(f))
			var n := (face+vein*(.28*t-PI*curl*cos(PI*t))-tangent*.33*signf(f)).normalized()
			var pigment := mid*(.63+.48*t+.16*absf(f))
			pigment.a=1.
			foliage.put(v,n,pigment,Vector2(f,t))
		if j:foliage.connect_strip(foliage.vertices.size()-2*(sides+1),sides,true)

func _bloom(at: Vector3, facing: Vector3, r: float, color: Color) -> void:
	var ray := facing.normalized()
	var axis := ray.cross(UP if absf(ray.y)<.94 else Vector3.RIGHT).normalized()
	var spin := rng.randf_range(-PI,PI)
	var light := color.lerp(Color("ffdee8"),.51).srgb_to_linear()
	var throat := color.lerp(Color("bd2359"),.46).srgb_to_linear()
	var steps := 5 if fine else 3
	var sides := 4 if fine else 2
	for i in 5:
		var vein := axis.rotated(ray,spin+float(i)*TAU/5.+rng.randf_range(-.053,.053))
		var across := ray.cross(vein)
		var reach := r*rng.randf_range(.93,1.08)
		var cup := rng.randf_range(.09,.46)
		for j in steps+1:
			var t := float(j)/steps
			var width := pow(maxf(.0001,sin(t*PI)),.42)*(.185+.36*t)+.02
			var tone := throat.lerp(light,pow(t,.8))
			for k in sides+1:
				var x := 2.*k/sides-1.
				var rim := width*x
				var rib := .119+t*.839
				if j==steps:rib-=.04*(1.-absf(x))
				var curl := .048+.108*sin(PI*t)+cup*t*t+.069*x*x+.035*x
				var p := at+reach*(vein*rib+across*rim+ray*curl)
				var n := (ray-vein*(cup*1.8*t+.38*cos(PI*t))-across*.3*x).normalized()
				var pigment := tone*(1.-.092*absf(x))
				pigment.a=1.
				flowers.put(p,n,pigment,Vector2(x,t))
			if j:flowers.connect_strip(flowers.vertices.size()-2*(sides+1),sides,true)
	var rot := Basis(Quaternion(UP,ray))
	buds.oval(at+ray*r*.158,Vector3(.224,.151,.224)*r,Color("f3aa20"),rot,8,4,.19)
	if fine:
		for j in 6:
			var stamen := axis.rotated(ray,float(j)*TAU/6.+spin)
			var a := at+ray*r*.18+stamen*.083*r
			var b := a+ray*r*rng.randf_range(.146,.24)+stamen*.078*r
			buds.twig(PackedVector3Array([a,b]),PackedFloat32Array([.023*r,.017*r]),Color("ffd15b"),4)
			buds.oval(b,Vector3(.04,.049,.041)*r,Color("ffdf6b"),rot,5,3)

func _bouquet(start: Vector3, direction: Vector3, outward: Vector3, radius: float) -> void:
	var across := direction.cross(outward).normalized()
	var near := outward.normalized()
	var base := start+direction*radius
	branch.path(start,start.lerp(base,.5)+UP*.024,base,radius*.115,radius*.062,WOOD,4,6,.07)
	for i in 5:
		var a := float(i)*2.39996
		var vec := (direction*cos(a)+across*sin(a)+near*rng.randf_range(-.52,.36)).normalized()
		var bud := base+radius*(vec*rng.randf_range(.59,1.42)+near*rng.randf_range(-.2,.7))
		var f := (near+vec*.74+UP*rng.randf_range(-.29,.32)).normalized()
		var size := radius*rng.randf_range(.57,.91)
		branch.path(base,base.lerp(bud,.5)+UP*.014,bud,radius*.044,radius*.03,Color("92633d"),3,5)
		if i==3:
			buds.oval(bud,Vector3(.49,.72,.48)*size,Color("e44d77"),Basis(Quaternion(UP,f)),7,5,-.36)
		else:
			_bloom(bud,f,size,TINT[rng.randi_range(0,4)])
		if i%2==0:
			_leaf(base,vec,near,radius*rng.randf_range(1.36,2.17))

# Fixed survey points laid out along the low arch. A player can walk
# beneath it and see all the backs of the flowers and the divided shoots.
func _arch(u: float,v: float,distance: float) -> Vector3:
	return Vector3(8.,1.45,17.3)+distance*(-FACE+PLANE*u*.7+Vector3(.029,.998,.045)*v*.396)

func overhang() -> Node3D:
	fine=true
	rng.seed=70113
	var stand := PackedVector3Array([Vector3(2.42,-.3,18.72),Vector3(2.45,.7,18.71),
		Vector3(2.14,1.75,18.37),Vector3(2.44,2.30,17.42),_arch(-1.12,.47,4.24),
		_arch(-.949,.694,4.27),_arch(-.826,.827,4.35),_arch(-.692,.869,4.48),
		_arch(-.57,.97,4.51),_arch(-.44,1.008,4.43),_arch(-.336,1.092,4.47)])
	branch.twig(stand,PackedFloat32Array([.405,.373,.312,.258,.153,.121,.092,.072,.049,.028,.014]),WOOD,22,.099,.39)
	# A lower branch carries several half-open flowers into the light.
	var spurs := [
		[4,-.988,.675,4.16,-.953,.986,3.89],[4,-1.13,.41,4.2,-1.03,.286,4.4],
		[5,-.901,.728,4.189,-.736,.89,4.18],[5,-.883,.712,4.312,-.803,.592,4.24],
		[6,-.754,.927,4.27,-.743,1.13,4.235],[7,-.599,.806,4.48,-.516,.756,4.52],
		[7,-.593,.966,4.588,-.495,1.014,4.9],[9,-.372,.982,4.32,-.239,1.032,4.58],
		[10,-.257,1.043,4.33,-.119,.997,4.51]]
	for s in spurs:
		var foot := stand[s[0]]
		var elbow := _arch(s[1],s[2],s[3])
		var tip := _arch(s[4],s[5],s[6])
		var span := foot.direction_to(tip)
		var n := span.cross(FACE).normalized()
		branch.twig(PackedVector3Array([foot,foot.lerp(elbow,.51)+UP*.021,elbow,tip]),PackedFloat32Array([.037,.025,.019,.006]),WOOD,11,.074,.24)
		for j in 3:
			var base := foot.lerp(elbow,.39+j*.46) if j<2 else tip
			var radial := (span+n*(.67 if j%2 else -.89)).normalized()
			var col := (FACE+n*rng.randf_range(-.83,.68)).normalized()
			if j!=1 or s[0]<7:
				_bouquet(base,radial,col,rng.randf_range(.066,.109))
			else:
				_leaf(base,radial,col,rng.randf_range(.16,.23))
				_leaf(base,radial.rotated(col,.66),col,rng.randf_range(.13,.17))
	return _mount("OrchardBough")

func tree() -> Node3D:
	rng.seed=78321
	branch.twig(PackedVector3Array([Vector3(0.,-.29,0.),Vector3(-.05,.215,.02),Vector3(-.124,.6,.12),Vector3(.036,1.65,.014),Vector3(.193,2.08,-.036),Vector3(.2,2.84,-.297),Vector3(-.05,3.95,-.1)]),
		PackedFloat32Array([.55,.395,.358,.259,.218,.145,.044]),WOOD,15,.12,.37)
	for j in 9:
		var d := Vector3.RIGHT.rotated(UP,2.39997*j)
		branch.path(Vector3(-.05,.31,.024),d*.43+UP*.037,d*.98-UP*.09,.21,.014,WOOD,6,8,.134)
	for k in 12:
		var phase := 2.39996*k
		var out := Vector3.RIGHT.rotated(UP,phase)
		var side := out.cross(UP)
		var high := k%3==1
		var axis := out*1.3+UP*(.74 if high else .19)
		var root := Vector3(.106,1.73+k*.085,.0)
		var end := out*rng.randf_range(1.87,2.83)*(.52 if high else 1.)+UP*rng.randf_range(3.17,4.22)+UP*(1.21 if high else .0)
		var elbow := root.lerp(end,.55)-UP*rng.randf_range(.09,.37)+side*rng.randf_range(-.36,.23)
		var shoulder := root.lerp(elbow,.48)+UP*.12
		var tip := elbow.lerp(end,.47)+UP*.19-side*.093
		branch.twig(PackedVector3Array([root,shoulder,elbow,tip,end]),PackedFloat32Array([.186,.131,.102,.074,.032]),WOOD,9,.093,.24)
		for i in 4:
			var toe := elbow.lerp(tip,i*.68) if i<2 else tip.lerp(end,i*.46-.38)
			var direct := (axis*.26+side*(-.82 if i%2 else .76)+UP*rng.randf_range(.36,1.4)).normalized()
			if i==3:direct = (out*.82+UP*.29).normalized()
			var bud := toe+direct*rng.randf_range(.57,.93)
			branch.path(toe,toe.lerp(bud,.52)+UP*.107,bud,.061,.009,WOOD,4,6,.074)
			var r := rng.randf_range(.46,.665)
			var blush: Color = TINT[rng.randi_range(0,4)]
			clusters.oval(bud,Vector3(.99,.76,.85)*r,blush,Basis(out,rng.randf_range(-.31,.31)),8,5,.175,.37)
			for j in 7:
				var ray := (Vector3.RIGHT.rotated(UP,2.39996*j+phase)+UP*rng.randf_range(-.77,1.51)).normalized()
				var near := bud+ray*Vector3(.94,.75,.814)*r
				var tint := blush.lerp(TINT[(i+j)%5],.58)
				clusters.oval(near,Vector3(.344,.288,.37)*r,tint,Basis(side,phase),7,4,.12,.32)
				if j%2:
					_bloom(near+ray*r*.31,ray,.264*r,TINT[rng.randi_range(0,4)])
				_leaf(near,ray,(ray+side+UP*.61).normalized(),rng.randf_range(.17,.33))
				_leaf(near,ray.rotated(UP,.68),(out+UP*.6).normalized(),rng.randf_range(.21,.36))
	return _mount("FloweringTree")

func _mount(label: String) -> Node3D:
	var model := Node3D.new()
	model.name=label
	var parts := [branch,foliage,flowers,buds,clusters]
	for index in parts.size():
		var geometry: FORM=parts[index]
		if geometry.vertices.is_empty():continue
		var mat:=ShaderMaterial.new()
		mat.shader=ORCHARD
		mat.set_shader_parameter("part",index)
		var part := geometry.finish(model,["Bark","Tips","OrchardPink","Buds","ShelteredPetals"][index],mat,index==0 or index==4 or fine)
		part.owner=model
		part.extra_cull_margin=.046
		print("Packed ",label," ",part.name," ",geometry.vertices.size()," vertices")
	return model
