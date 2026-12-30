extends RefCounted
## A lichen-coated, broken hazel twig. The centre of the arch and the
## beetle's feet meet at (0.855, .135, .265), both ends rest in the moss.

const Form := preload("res://features/hollow/art/forms.gd")

static func build(parent: Node3D) -> void:
	var bark := Form.new()
	var herbs := Form.new()
	var pts := PackedVector3Array()
	var radii := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 24071
	for i in 33:
		var t := i/32.0
		var pt := _arc(t)
		var r := _radius(t)
		pts.append(pt)
		radii.append(r)
		if i%2==0 and absf(t-0.5)>0.095:
			for j in 3:
				var m := t+rng.randf_range(-0.02,0.02)
				var at := _arc(m)
				var n := Vector3.UP.rotated(Vector3.RIGHT,rng.randf_range(-0.64,1.45))
				var x := at+n*_radius(m)*0.92
				var green := Color("66831a").lerp(Color("a7ac39"),rng.randf())
				herbs.oval(x,Vector3(0.026,0.016,0.024),green.darkened(0.22),Basis.IDENTITY,7,5)
				for k in 8:
					var aim := n.rotated(Vector3.RIGHT,rng.randf_range(-1.21,1.21)) + Vector3.RIGHT*rng.randf_range(-0.54,0.54)
					herbs.capsule(x,x+aim*rng.randf_range(0.013,0.039),0.0062,green.lightened(rng.randf()*0.19),0.8,-0.23,6)
	bark.twig(pts,radii,Color("945f38"),18,0.092,0.51)
	for i in 16:
		var angle := i*TAU/16.0
		for j in 5:
			var t := j*0.2+rng.randf_range(0,0.064)
			var u := minf(1.00,t+rng.randf_range(0.052,0.19))
			var a := _surface(t,angle)
			var b := _surface((u+t)*0.5,angle+rng.randf_range(-0.18,0.19))
			var c := _surface(u,angle+rng.randf_range(-0.07,0.07))
			bark.path(a,b,c,0.004,0.00045,Color("bd8352") if (i+j)%4==0 else Color("563526"),5,5,0.16)
	for t: float in [0.0,1.0]:
		var slope := Basis(Quaternion(Vector3.UP,_arc(t).direction_to(_arc(t+0.002))))
		var end := _arc(t)
		var r := _radius(t)
		bark.oval(end,Vector3(r,0.004,r),Color("daa168"),slope,17,7)
		bark.oval(end,Vector3(r*0.61,0.0049,r*0.65),Color("aa7446"),slope,16,6)
		bark.oval(end,Vector3(r*0.48,0.005,r*0.51),Color("d8a364"),slope,16,6)
	var joint := _arc(0.705)
	var bud := joint+Vector3(0.23,0.085,-0.22)
	bark.path(joint,joint+Vector3(0.13,0.016,-0.11),bud,0.024,0.010,Color("754431"),9,11,0.15)
	herbs.oval(bud,Vector3(0.022,0.058,0.029),Color("8d9e37"),Basis(Quaternion(Vector3.UP,joint.direction_to(bud))),15,10,0.31)
	var wood := ShaderMaterial.new()
	wood.shader = preload("res://features/hollow/art/softwood.gdshader")
	wood.set_shader_parameter("bark",.91)
	var moss := ShaderMaterial.new()
	moss.shader = wood.shader
	moss.set_shader_parameter("silk",.51)
	bark.finish(parent,"LooseTwig",wood)
	herbs.finish(parent,"LooseFork",moss)

static func _arc(t: float) -> Vector3:
	return Vector3(0.22+1.27*t,0.041+0.050*sin(t*PI)+0.005*sin(t*PI*4.0),
		0.70-0.87*t+0.034*sin(TAU*t))

static func _radius(t: float) -> float:
	return 0.055-0.022*t+0.0028*sin(t*TAU*5.0)

static func _surface(t: float, a: float) -> Vector3:
	var axis := _arc(t).direction_to(_arc(t+0.002))
	return _arc(t)+Vector3.UP.slide(axis).normalized().rotated(axis,a)*_radius(t)*1.015
