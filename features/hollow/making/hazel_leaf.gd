extends RefCounted
## Hazels have an uneven heart at the stalk, a drawn-out tip and a
## second tooth between the ends of the branching veins.
const LOOM := preload("res://features/hollow/moss/loom.gd")
const RIBS := [-1.0,-0.94,-0.68,-0.35,-0.07,0.0,0.07,0.35,0.68,0.94,1.0]


static func _blade(t: float, side: float) -> Vector3:
	var w := absf(side)
	var h := maxf(0.0005,sin(PI*t))
	var width := 0.146*pow(h,0.63)*(1.0-0.56*t)
	var heart := maxf(0.0,1.0-4.2*t)
	var x := 0.066+0.31*t-heart*w*(0.034 if side < 0.0 else 0.030)
	var z := width*side+0.007*sin(5.0*t)+0.009*h
	var y := 0.012+0.024*h+0.035*pow(t,5.0)
	y += 0.010*side*sin(7.5*t)-0.023*h*w+0.010*w*w*w*w
	return Vector3(x,y,z)


static func build(paper: ShaderMaterial) -> ArrayMesh:
	var m := LOOM.new()
	m.spool.set_material(paper)
	var n := RIBS.size()
	for i in 33:
		var t := i/32.0
		for side: float in RIBS:
			var point := _blade(t,side)
			var shade := Color("f8ae26") if side < 0.0 else Color("ffdb4b")
			var vein := 0.5+0.5*cos(TAU*(t*6.0-absf(side)*0.68))
			shade = shade.lerp(Color("ffef81"),0.27*vein)
			shade = shade.lerp(Color("e7701d"),0.70*smoothstep(0.58,1.0,t))
			if absf(side) > 0.96:
				var teeth := 0.014 if i%4 == 1 else (0.009 if i%4 == 3 else 0.0)
				teeth *= sin(PI*t)
				point += Vector3(teeth,0.15*teeth,side*teeth)
				shade = Color("bf5519")
			elif absf(side) > 0.89:
				shade = Color("ef8b1e")
			elif side == 0.0:
				shade = Color("fff79f")
			m._point(point,shade)
		if i:
			for j in n-1:
				m._stitch((i-1)*n+j,(i-1)*n+j+1,n)
	# Raised midrib with branchlets. The petiole starts at the exact point
	# caught in the loop, so the strand stays through it as the tip lifts.
	m.cord([Vector3.ZERO,Vector3(0.027,0.002,0.002),_blade(0,0)],
		[0.006,0.004,0.0035],"a5421a",6)
	var spine := []
	for i in 15:
		spine.append(_blade(i/15.0,0.0)+Vector3.UP*0.001)
	m.cord(spine,[0.004,0.0032,0.0028,0.0023,0.0019],"fff6a4",5)
	for side: float in [-1.0,1.0]:
		for i in 5:
			var t := 0.08+0.145*i+side*0.014
			var rib := []
			for j in 5:
				var v := j*0.234
				rib.append(_blade(t+v*(0.1+0.055*v),v*side)+Vector3.UP*0.0013)
			m.cord(rib,[0.0024,0.0018,0.0015,0.0011,0.0007],"fff19b",4)
	m.spool.generate_normals()
	return m.spool.commit()
