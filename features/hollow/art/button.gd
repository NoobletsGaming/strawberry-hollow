extends RefCounted
## A little flower-backed weaver. Match the eight working landmarks of
## the grove rig. Both moving forearms and the amber mitts meet the bead.
const Form := preload("res://features/hollow/art/forms.gd")
const Beetle := preload("res://features/hollow/art/beetle.gd")
const VELVET := preload("res://features/hollow/silk/velvet.gdshader")
const BROWN := Color("b35a2e")
const FUDGE := Color("74331e")
const PEACH := Color("e79449")
const HONEY := Color("ffc170")
const CREAM := Color("ffe3a8")
const COCOA := Color("39141b")
const ROSE := Color("ff8965")
const FACE := Vector3(0,0.114,0.045)
const MASK := Vector3(0,0.111,0.077)
const RUMP := Vector3(0,0.133,-0.076)
const ROUND := Vector3(0.125,0.115,0.126)
const MOUTH := Vector3(0,0.094,0.146)
var arms: Array[MeshInstance3D] = []
var eyes: Array[Node3D] = []
var mitts: Array[Node3D] = []
var velvet := ShaderMaterial.new()

func build(parent: Node3D, feet: Array) -> void:
	velvet.shader = VELVET
	var skin := Form.new()
	var flank := Form.new()
	var nose := Form.new()
	skin.oval(RUMP,ROUND,BROWN,Basis.IDENTITY,32,22,0.05,0.39)
	skin.oval(FACE,Vector3(0.118,0.109,0.096),Color("d9793a"),Basis.IDENTITY,30,19,0.0,0.23)
	skin.oval(MASK,Vector3(0.111,0.090,0.069),HONEY,Basis.IDENTITY,30,20,0.03,0.18)
	skin.oval(MASK+Vector3(0,-0.027,0.034),Vector3(0.084,0.054,0.036),Color("ffdaa0"),Basis.IDENTITY,26,16)
	for dir: Vector3 in [Vector3(0,1,-0.1), Vector3(-1,.58,.22),Vector3(1,.58,.22),
			Vector3(-.42,.61,-.95), Vector3(.67,.22,-.93), Vector3(.96,-.12,-.56),Vector3(-1,-.12,-.45)]:
		var n := dir.normalized()
		_daisy(flank, RUMP+ROUND*n,n,0.028)
	_daisy(flank, FACE+Vector3(-0.069,0.083,0.019),Vector3(-0.65,0.78,0.23).normalized(),0.018)
	var eye_mat := Beetle.sheen(0.35)
	for s: float in [-1.,1.]:
		var flip := Vector3(s,1,1)
		var tilt := Basis(Vector3.UP,0.32*s)
		var centre := Vector3(0.045,0.12,0.138)*flip
		var eye := Form.new()
		eye.oval(Vector3.ZERO,Vector3(.027,.030,.016),Color("ffe7bc"),tilt,18,13)
		eye.oval(Vector3(0,0,0.005),Vector3(.024,.028,.017),Color("462125"),tilt,22,15)
		eye.oval(Vector3(-.001,-.003,.009),Vector3(.021,.023,.016),Color("20121a"),tilt,20,13)
		eye.oval(Vector3(-.005,.012,.021),Vector3.ONE*0.0068,Color("fffde9"),tilt,12,8)
		eye.oval(Vector3(.005,-.008,.023),Vector3.ONE*0.0027,Color("ffcc92"),tilt,8,5)
		var lid := eye.finish(parent,"AmberEye",eye_mat,false)
		lid.position = centre
		eyes.append(lid)
		var brow := Vector3(.054,.165,.128)*flip
		nose.path(brow+Vector3(-.014*s,.003,.003),brow+Vector3(0,.009,0),
			brow+Vector3(.014*s,-.006,-.007),.0038,.0018,FUDGE)
		skin.oval(Vector3(.070,.092,.126)*flip, Vector3(.024,.012,.007),ROSE,tilt,18,11)
		for j in 3:
			var at: Vector3 = feet[j]*flip
			var start := Vector3(.076,.091,.014-.046*j)*flip
			var knee := at+Vector3(-.036*s,.105,.018)
			var finish := at+Vector3(0,.021,0)
			skin.capsule(start,knee,.032,Color("c66a34"),.84,-.15)
			skin.capsule(knee,finish,.031,PEACH,.96,-.12)
			skin.oval(finish,Vector3(.030,.031,.032),HONEY)
		var paw := Form.new()
		paw.oval(Vector3.ZERO,Vector3(.024,.024,.024),CREAM,Basis.IDENTITY,14,11)
		mitts.append(paw.finish(parent,"Mitten",velvet,false))
		var arm := Form.new()
		arm.oval(Vector3(0,0.39,0),Vector3(.030,.66,.032),PEACH,Basis.IDENTITY,16,13,.16)
		arm.oval(Vector3(0,0.72,0),Vector3(.026,.45,.029),HONEY,Basis.IDENTITY,16,12)
		arms.append(arm.finish(parent,"Sleeve",velvet,false))
	nose.path(MOUTH+Vector3(-.016,.005,.001),MOUTH+Vector3(0,-.014,.005),MOUTH+Vector3(.016,.005,.001),.0029,.0028,COCOA,12)
	skin.finish(parent,"Caramel",velvet,false)
	flank.finish(parent,"Daisies",velvet,false)
	nose.finish(parent,"Smile",velvet,false)

func reach(i: int, end: Vector3) -> void:
	var origin := Vector3(-0.064 if i==0 else 0.064,0.079,0.060)
	var basis := Basis(Quaternion(Vector3.UP,origin.direction_to(end)))
	basis.y *= origin.distance_to(end)
	arms[i].transform = Transform3D(basis,origin)
	mitts[i].position = end

func blink(t: float) -> void:
	var phase := fposmod(t+0.3,5.37)
	var w := 1.0-0.95*(smoothstep(1.6,1.68,phase)-smoothstep(1.72,1.83,phase))
	for pair in eyes:
		pair.scale.y = w

func _daisy(f: Form,at: Vector3,n: Vector3,r: float) -> void:
	var basis := Basis(Quaternion(Vector3.UP,n))
	for i in 6:
		var b := basis.rotated(n,TAU*i/6.)
		f.oval(at+b.x*r*.61,Vector3(.51,.19,.31)*r,CREAM,b,11,6)
	f.oval(at+n*r*.14,Vector3(.38,.23,.38)*r,Color("ffb037"),basis,11,6)
