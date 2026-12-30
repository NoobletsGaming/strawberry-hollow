extends RefCounted
## The visitor in study 024B. Nose is local -Z. His elytra meet along
## the spine, so the seam and the bronze sternites also read in silhouette
## during the tumble. The six hip and two feeler pivots stay independent.
const Form := preload("res://features/hollow/art/forms.gd")
const Finish := preload("res://features/hollow/art/lustre.gdshader")
const BRONZE := Color("80503c")
const JOINT := Color("432a32")
const TIP := Color("bd6432")

static func sheen(strength: float, blue := 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Finish
	mat.set_shader_parameter("varnish", strength)
	mat.set_shader_parameter("enamel",blue)
	return mat

static func build(parent: Node3D, legs: Array[Node3D], feelers: Array[Node3D]) -> void:
	var shell := Form.new()
	var body := Form.new()
	var eyes := Form.new()
	var russet := sheen(0.37)
	var chest := Vector3(0,-0.004,0.015)
	body.oval(chest, Vector3(0.076,0.042,0.081), JOINT)
	body.oval(Vector3(0,0.002,-0.083),Vector3(0.052,0.037,0.044),Color("483344"),Basis.IDENTITY,24,17)
	for i in 6:
		var f := float(i)/5.0
		var a := lerpf(-0.71,1.10,f)
		var ring := Vector3(0,-0.013,0.019+0.093*sin(a))
		var k := cos(a)
		var colour := Color("764130").lerp(Color("57303b"),f)
		body.oval(ring, Vector3(0.079*k,0.036*k,0.019-0.005*f),colour)
	for s: float in [-1.0,1.0]:
		_half_shell(shell,s)
		var centre := Vector3(0.029*s,0.009,-0.112)
		body.oval(centre,Vector3(0.018,0.0195,0.014),BRONZE)
		eyes.oval(centre+Vector3(0.002*s,0.001,-0.003),Vector3(0.0148,0.016,0.014), Color("1d1420"))
		eyes.oval(centre+Vector3(0.006,0.007,-0.014),Vector3.ONE*0.0038,Color("fffce6"),Basis.IDENTITY,9,6)
		var antenna := Form.new()
		var joint := Vector3.ZERO
		var tip := Vector3.ZERO
		for j in 5:
			var f := float(j+1)*0.2
			tip = Vector3(0.035*s*f,0.042*f+0.004*sin(f*TAU),-0.036*f)
			antenna.capsule(joint,tip,0.0038+0.001*f,JOINT.lerp(BRONZE,f),0.14,0.14)
			joint = tip
		antenna.oval(tip, Vector3(0.008,0.010,0.008),TIP)
		var feeler := antenna.finish(parent,"Antenna%s" % feelers.size(),russet)
		feeler.position = Vector3(0.014*s,0.028,-0.098)
		feelers.append(feeler)
		for i in 3:
			var dir := float(i-1)
			var hip := Vector3(s*0.047,-0.027,0.043*dir-0.015)
			body.oval(hip,Vector3.ONE*0.013,BRONZE)
			var limb := Form.new()
			var knee := Vector3(s*(0.051-0.014*absf(dir)),0.018,dir*0.037)
			var heel := knee+Vector3(0.020*s,-0.039,0.016*dir)
			var toe := heel+Vector3(0.011*s,-0.015,0.006*dir)
			limb.capsule(Vector3.ZERO,knee,0.012,Color("65403c"),0.13,0.13)
			limb.oval(knee,Vector3.ONE*0.0083,JOINT)
			limb.capsule(knee,heel,0.0087,Color("533344"),0.26,-0.17)
			limb.capsule(heel,toe,0.0061,BRONZE)
			for side: float in [-1.0,1.0]:
				limb.path(toe,toe+Vector3(0.012*s,-0.002,0.007*side),toe+Vector3(0.007*s,-0.009,0.009*side),0.004,0.0006,TIP,5,6)
			var leg := limb.finish(parent,"Tarsus%s" % legs.size(),russet)
			leg.position = hip
			legs.append(leg)
	body.path(Vector3(-0.013,-0.009,-0.121),Vector3(0,-0.018,-0.127),Vector3(0.013,-0.009,-0.121),0.0023,0.0023,Color("1b0d19"))
	body.finish(parent,"Copper",russet)
	eyes.finish(parent,"Gleam",sheen(0.55))
	shell.finish(parent,"Elytra",sheen(0.91,1.0))

static func _half_shell(plate: Form,s: float) -> void:
	const LENGTH := 28
	const ARC := 19
	var edge := PackedVector3Array()
	var rim := PackedVector3Array()
	var seam := PackedVector3Array()
	var line := PackedFloat32Array()
	for j in LENGTH+1:
		var f := float(j)/LENGTH
		var lat := lerpf(-1.36,PI*0.493,f)
		var z := 0.018+0.100*sin(lat)
		for i in ARC+1:
			var u := float(i)/ARC
			var a := 1.83*pow(u,0.85)
			var x := 0.084*cos(lat)*sin(a)+0.0016
			var y := 0.002+0.069*cos(lat)*cos(a)
			var centre := Vector3(s*x,y,z+0.006*sin(a)*cos(lat))
			var normal := Vector3(s*cos(lat)*sin(a)/0.084,cos(lat)*cos(a)/0.069,sin(lat)/0.100).normalized()
			var ink := Color("2044ad").lerp(Color("211049"),pow(u,2.0)).lerp(Color("422e8c"),pow(absf(f-0.47)*1.72,4.0))
			plate.put(centre,normal,ink.srgb_to_linear(),Vector2(u,f))
			if i == ARC:
				edge.append(centre)
			if i == 0:
				seam.append(centre)
			if j == 0:
				rim.append(centre)
		line.append(0.0024)
		if j>0:
			plate.connect_strip(plate.vertices.size()-2*(ARC+1),ARC,s>0)
	plate.twig(edge,line,Color("5870c6"),8)
	plate.twig(seam,line,Color("14102d"),8)
	plate.twig(rim,line,Color("264ea2"),8)
