extends RefCounted
# Alternate shoots, petioles and folded leaves for the woodland canopy.
# Every vertex is constructed from the branch graph below.
var st := SurfaceTool.new()
var count := 0

func point(p: Vector3, c: Color, u: float, v: float):
	st.set_color(c.srgb_to_linear())
	st.set_uv(Vector2(u,v))
	st.add_vertex(p)
	count += 1

func bridge(a: int, b: int, c: int, d: int):
	for i in [a,b,c,c,b,d]: st.add_index(i)

func twig(a: Vector3, b: Vector3, c: Vector3):
	var axis := (c-a).normalized()
	var side := axis.cross(Vector3.UP).normalized()
	var cross := axis.cross(side).normalized()
	var first := count
	for j in 3:
		var p: Vector3 = [a,b,c][j]
		var r: float = [.015,.009,.0025][j]
		for k in 4:
			var t := TAU*k/4.
			point(p+r*(side*cos(t)+cross*sin(t)),Color("#76532d"),2.,j*.5)
		if j:
			for k in 4:
				var n := first+(j-1)*4+k
				var m := first+(j-1)*4+(k+1)%4
				bridge(n,m,n+4,m+4)

func leaf(base: Vector3, d: Vector3, length: float, width: float, tint: Color, roll: float):
	var side := Vector3.UP.cross(d).normalized().rotated(d,roll)
	var normal := d.cross(side).normalized()
	var first := count
	for j in 5:
		var t := j*.25
		var w := maxf(.0001,sin(PI*t))*(.65+.52*t)
		var p := base+d*length*t+normal*length*(.09*sin(PI*t)-.13*t*t*t)
		for k in 3:
			var x := float(k-1)
			point(p+side*width*x*w+normal*width*absf(x)*w*.23,tint.darkened(.18*(1.-t)),x*w,t)
		if j:
			for k in 2:
				var a := first+(j-1)*3+k
				bridge(a,a+1,a+3,a+4)

func build(style: int) -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3151+style*871
	for j in 24:
		var a := j*2.39996+style*.81
		var out := Vector3(cos(a),0,sin(a))
		var side := out.cross(Vector3.UP)
		var radius := sqrt((j+.8)/24.)
		var root := out*radius*.12-Vector3.UP*.09
		var mid := out*radius*.57+Vector3.UP*(.22+.10*sin(a*3.))+side*rng.randf_range(-.1,.1)
		var tip := out*radius+Vector3.UP*(.24-.34*radius)+side*rng.randf_range(-.12,.12)
		twig(root,mid,tip)
		for k in 8:
			var t := .19+.81*k/7.
			var p := root.lerp(mid,t*2.) if t<.5 else mid.lerp(tip,t*2.-1.)
			var sign_ := -1. if k%2 else 1.
			var d := (out*(.30+.07*k)+side*sign_+Vector3.UP*rng.randf_range(-.64,.81)).normalized()
			var l := rng.randf_range(.14,.23)*(1.-.025*k)
			var tint := Color("#194a29").lerp(Color("#a8bb40"),clampf(.16+.071*k+rng.randf_range(-.19,.17),0.,1.))
			leaf(p,d,l,l*rng.randf_range(.30,.43),tint,rng.randf_range(-.95,.95))
	st.generate_normals()
	return st.commit()
