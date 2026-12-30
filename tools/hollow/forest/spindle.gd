extends "res://features/hollow/art/forms.gd"
## Two generations of high woods behind the tiny path. Painted shadows
## live on the branches so these trees need no separate shadow passes.
var rng:=RandomNumberGenerator.new()
const BARK := Color("504634")
const PALE := Color("746040")
const MOSS := Color("4d6533")
const AGE := Color("446038")
const LIME := Color("c4cc53")
const MID := Color("688e38")

func _tone(c: Color) -> Color:
	return Color(c.r,c.g,c.b,.04)

func _ray(a: float) -> Vector3:
	return Vector3(cos(a),0.,sin(a))

func _leaves(p: Vector3, radius: float, dye: Color) -> void:
	var dusk:=dye.lerp(AGE,.42)
	oval(p,Vector3(1.02,.49,1.06)*radius,_tone(dusk),Basis.IDENTITY,11,5,.12,.46)
	# The next whorl sits inside the crown. Lower clusters hang loose
	# enough for the sun to dapple their neighbours.
	var phase:=rng.randf()*TAU
	for i in 12:
		var u:=i*.0833
		var axis:=_ray(phase+2.39996*i)
		var k:=rng.randf_range(.39,.59)
		var a:=p+radius*(axis*(.81-.34*u)+Vector3.UP*(u*.685-.138))
		var tint:=dusk.lerp(dye,.31+.69*u).lerp(LIME,rng.randf_range(.03,.25)*u)
		oval(a,Vector3(.97,.72,1.02)*(radius*k),_tone(tint),Basis.IDENTITY,7,4,.18,.37)
		for j in 7:
			var yaw:=i*.6+j*2.39996
			var shoot:=a+(_ray(yaw)*.8+Vector3.UP*rng.randf_range(-.25,.69))*k*radius
			var normal:=(Vector3.UP*.75+_ray(yaw)).normalized()
			var x:=normal.cross(Vector3.UP).normalized()
			var y:=x.cross(normal)
			var r:=radius*k*rng.randf_range(.26,.52)
			var ink:=_tone(tint.lerp(LIME,rng.randf_range(.08,.50))).srgb_to_linear()
			var index:=vertices.size()
			put(shoot-normal*.035*r,normal,ink)
			for m in 7:
				var v:=TAU*float(m)/6
				var d:=x*cos(v)+y*sin(v)
				put(shoot+(d+normal*.15)*r,(normal+d*.44).normalized(),ink)
				if m>0:
					triangles.append(index)
					triangles.append(index+m)
					triangles.append(index+m+1)

func crown(variant: int) -> ArrayMesh:
	rng.seed=23145+4826*variant
	var dye:=AGE.lerp(MID,rng.randf_range(.28,.89))
	var elbow:=_ray(rng.randf()*TAU)*rng.randf_range(2.,5.6)
	var top:=elbow*.73+Vector3.UP*44.
	var v:=Vector3(0.,16.,0.)+elbow*.38
	var w:=v+Vector3.UP*11.+elbow*.76
	var stem:=PackedVector3Array([
		Vector3.DOWN*9.,Vector3.DOWN*2.,Vector3.UP*2.,
		Vector3.UP*6.+elbow*.42,Vector3.UP*10.+elbow*.57,v,
		v+Vector3.UP*6.+elbow*.26,w,w+Vector3.UP*9.+elbow*.26,top])
	twig(stem,PackedFloat32Array([6.,5.1,3.5,2.83,2.48,2.01,1.89,1.7,1.2,.72]),BARK,14,.16,.17)
	for j in 6:
		var side:=_ray(j*1.047+variant*.481)
		path(stem[3],side*3.1+Vector3.UP*.46,side*rng.randf_range(8.,12.)+Vector3.DOWN*1.8,
			2.3,.31,BARK.lerp(MOSS,.38),5,7,.14)
	# Hints of vertical fissure and the moss around the base.
	for i in 9:
		var branch:=_ray(i*TAU/9.+variant*.167)
		var tone:=MOSS if i%4==0 else BARK.lerp(PALE,rng.randf_range(.09,.38))
		twig(PackedVector3Array([stem[1]+branch*4.6,stem[2]+branch*3.4,stem[3]+branch*2.56,
			stem[4]+branch*2.28,stem[5]+branch*1.90,stem[6]+branch*1.68]),
			PackedFloat32Array([.65,.53,.51,.34,.24,.08]),tone,5,.14,.08)
	for i in 7:
		var side:=_ray(i*2.4+variant*.45)
		var at: Vector3=stem[4+i/2]
		var end:=at+side*rng.randf_range(8.,18.)+Vector3.UP*rng.randf_range(4.3,10.4)
		var mid:=at.lerp(end,.5)-Vector3.UP*rng.randf_range(1.,4.1)
		path(at,mid,end,1.27,.163,PALE.lerp(BARK,.58),8,9,.16)
		var elbow2:=at.lerp(mid,.44).lerp(mid.lerp(end,.44),.44)
		var fork:=elbow2+side.rotated(Vector3.UP,1.2)*5.2+Vector3.UP*7.
		path(elbow2,elbow2.lerp(fork,.48)-Vector3.UP*2.,fork,.84,.17,BARK,6,7)
		_leaves(end,rng.randf_range(4.8,9.),dye.lerp(MID,.38))
		if i%2==0:_leaves(fork,rng.randf_range(3.2,5.4),dye)
	_leaves(top,12.5,dye)
	return mesh()

func floor_cover(variant: int) -> ArrayMesh:
	rng.seed=1282+777*variant
	oval(Vector3(0,-4.1,0),Vector3(13.43,6.,10.88),Color("465038"),Basis.IDENTITY,17,8,.0,.35)
	for i in 8:
		var q:=_ray(i*2.4)
		var p:=q*rng.randf_range(2.,8.)+Vector3.UP*rng.randf_range(-1.,2.4)
		_leaves(p,rng.randf_range(3.6,5.6),AGE.lerp(MID,rng.randf_range(.25,.93)))
	return mesh()
