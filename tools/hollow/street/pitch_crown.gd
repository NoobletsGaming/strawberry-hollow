extends "res://tools/hollow/street/cherry.gd"
## The upper leaders of the same tree seen from the window and under
## the low branch. Branches follow the centre line of the sculpted trunk.
const LIGHT := [Color("ffd2d4"),Color("ffa6bc"),Color("fb8eb2"),Color("e96291")]

func _pink(at:Vector3, radius:float, turn:float, outside:Vector3, light:float) -> void:
	var colour:Color=LIGHT[rng.randi_range(1,3)].lerp(LIGHT[0],light*.43)
	var scale_:=Vector3(1.04,.82,1.)
	clusters.oval(at,radius*scale_,colour,Basis(UP,turn),10,7,.15,.37)
	for i in 16:
		var height:float=-1.+(i+.5)/8.
		var along:=sqrt(1.-height*height)
		var ray:=Vector3(cos(turn+2.39996*i)*along,height,sin(turn+2.39996*i)*along)
		var facing:=(ray+outside*.31+Vector3.LEFT*.25).normalized()
		var pos:=at+ray*rng.randf_range(.82,1.02)*radius*scale_
		var size:=rng.randf_range(.26,.43)*radius
		var tint:Color=colour.lerp(LIGHT[rng.randi_range(0,3)],.74)
		if height>.49:tint=tint.lerp(LIGHT[0],.25)
		clusters.oval(pos,Vector3(1.1,.83,.97)*size,tint,Basis(UP,turn),7,4,.16,.39)
		_bloom(pos+ray*size*.84,facing,size*.85,tint)
		if i%2:
			_leaf(pos,ray.rotated(UP,.19), (facing+UP*.4+outside*.35).normalized(),size*rng.randf_range(1.32,1.84))
			_leaf(pos,ray.rotated(UP,-.42),facing,size*1.52)

func top() -> Node3D:
	rng.seed=415225
	var root:=Vector3(.104,2.26,.005)
	var fork:=Vector3(.32,3.33,-.12)
	var shoulder:=Vector3(.06,4.88,.027)
	var head:=Vector3(.69,6.17,.32)
	branch.twig(PackedVector3Array([root,fork,shoulder,head]),PackedFloat32Array([.238,.172,.134,.072]),WOOD,14,.12,.33)
	for i in 17:
		var a:=2.39996*i
		var d:=Vector3(cos(a),0.,sin(a))
		var s:=UP.cross(d)
		var t:=float(i)/16.
		var at:=root.lerp(fork,.63+t) if t<.37 else fork.lerp(shoulder,(t-.37)/.63)
		var reach:float=sqrt(1.-t*t*.96)*rng.randf_range(3.75,4.84)
		var high:=4.42+t*3.83+rng.randf_range(-.36,.28)
		var tip:=d*reach+UP*high+Vector3.RIGHT*t*.8
		var elbow:=at.lerp(tip,.41)+s*rng.randf_range(-.33,.36)+UP*.357
		var end:=elbow.lerp(tip,.65)-UP*.169-s*.13
		branch.twig(PackedVector3Array([at,elbow,end,tip]),PackedFloat32Array([.148,.099,.066,.029]),WOOD,10,.087,.24)
		var scale_:=rng.randf_range(.85,1.16)
		for j in 4:
			var toe:=elbow.lerp(end,.37) if j==0 else end.lerp(tip,(j-1)*.5)
			var axis:=(d*.73+s*(1. if j%2 else -1.)+UP*rng.randf_range(.26,1.6)).normalized()
			var bud:=toe+axis*rng.randf_range(.48,1.21)
			branch.path(toe,toe.lerp(bud,.46)+UP*.174,bud,.075,.018,WOOD,5,7,.096)
			_pink(bud,rng.randf_range(.6,.88)*scale_,a+j,d,t)
	_pink(head,1.12,.4,UP,.8)
	return _mount("UpperBlossom")
