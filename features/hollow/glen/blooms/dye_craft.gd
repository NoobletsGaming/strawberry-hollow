extends RefCounted
## Small carved dye press. All dimensions are metres on the workbank tabletop.

const C := preload("res://features/hollow/glen/blooms/case_craft.gd")
const WALNUT := Color("805235")
const WOOD := Color("a86c42")
const LIGHT := Color("d39a59")
const DARK := Color("563829")
const BRASS := Color("d5a557")
const CLAY := Color("936046")
const GLAZE := Color("c39267")
const GREEN := Color("788945")
const KINDS := ["bilberry", "marigold", "lilac"]
const COLOURS := {
	"bilberry": Color("485a9e"),
	"marigold": Color("cb702f"),
	"lilac": Color("ab88c4"),
}
const PIVOT := Vector3(-0.135, 0.123, -0.128)
const TRAY := Vector3(-0.135, 0.042, 0.0)
const WELL := Vector3(0.211, 0.042, 0.0)
const GRIP := Vector3(0.0, 0.120, 0.272)


static func colour(kind: String) -> Color:
	return COLOURS.get(kind, COLOURS["bilberry"]) as Color


static func _dish(c: C, at: Vector3, rx: float, rz: float, outlet: float) -> void:
	# The inside turns back down to a shallow, glazed floor.
	var profile := [Vector2(0.48, 0.0), Vector2(0.64, 0.003), Vector2(0.93, 0.023),
		Vector2(1.0, 0.030), Vector2(0.98, 0.036), Vector2(0.90, 0.036),
		Vector2(0.85, 0.030), Vector2(0.66, 0.009), Vector2(0.001, 0.008)]
	var last := -1
	for i in profile.size():
		var p: Vector2 = profile[i]
		var d: Vector2 = profile[mini(i + 1, profile.size() - 1)] - profile[maxi(i - 1, 0)]
		var start := -1
		for j in 48:
			var a := TAU * float(j) / 48.0
			var n := Vector3(d.y * cos(a) / rx, -d.x, d.y * sin(a) / rz).normalized()
			var notch := (1.0-smoothstep(0.10,0.38,absf(wrapf(a-outlet,-PI,PI))))*smoothstep(0.64,0.89,p.x)
			var y := p.y-maxf(0.0,p.y-0.006)*notch
			var point := at + Vector3(rx * p.x * cos(a), y, rz * p.x * sin(a))
			var tint := CLAY.lerp(GLAZE, 0.32 if i < 3 else 0.76)
			var id := c.point(point, n, tint, C.ENAMEL)
			if j == 0:
				start = id
		if last >= 0:
			c.join(last,start,48)
		last = start
	var bead := []
	for j in 49:
		var a := outlet+0.39+(TAU-0.78)*float(j)/48.0
		bead.append(at+Vector3(rx*0.98*cos(a),0.033,rz*0.98*sin(a)))
	c.tube(bead,[0.0014,0.0020,0.0014],BRASS,C.BRASS,8)

static func _trough(c: C) -> void:
	# The shallow enamel channel reaches inside both notched rims.
	var cross := [Vector2(-0.027,0.042),Vector2(-0.021,0.052),Vector2(-0.017,0.055),
		Vector2(-0.011,0.049),Vector2(0.0,0.046),Vector2(0.011,0.049),
		Vector2(0.017,0.055),Vector2(0.021,0.052),Vector2(0.027,0.042)]
	var previous := -1
	for i in 17:
		var x := lerpf(-0.038,0.151,float(i)/16.0)
		var start := -1
		for j in cross.size():
			var p: Vector2 = cross[j]
			var d: Vector2 = cross[mini(j+1,cross.size()-1)]-cross[maxi(j-1,0)]
			var id := c.point(Vector3(x,p.y,p.x),Vector3(0.0,d.x,-d.y),GLAZE if j==2 or j==6 else CLAY,C.ENAMEL)
			if j==0:
				start=id
		if previous>=0:
			for j in cross.size()-1:
				c.triangle(previous+j,start+j,previous+j+1)
				c.triangle(previous+j+1,start+j,start+j+1)
		previous=start
	for z: float in [-0.018,0.018]:
		c.tube([Vector3(-0.026,0.054,z),Vector3(0.048,0.055,z),Vector3(0.140,0.054,z)],
			[0.0014,0.0017,0.0012],GLAZE,C.ENAMEL,8)


static func base() -> ArrayMesh:
	var c := C.new()
	# A stepped walnut foot, with a narrow inset brass bead.
	c.box(Vector3(0, 0.012, 0), Vector3(0.735, 0.021, 0.365), 0.018, DARK, C.WOOD)
	c.box(Vector3(0, 0.024, 0), Vector3(0.728, 0.005, 0.358), 0.012, BRASS, C.BRASS)
	c.box(Vector3(0, 0.033, 0), Vector3(0.717, 0.016, 0.350), 0.015, WOOD, C.WOOD)
	for x: float in [-0.332, 0.332]:
		for z: float in [-0.145, 0.145]:
			c.oval(Vector3(x, 0.043, z), Vector3(0.008, 0.003, 0.008), BRASS, C.BRASS)
	_dish(c,TRAY,0.115,0.094,0.0)
	_dish(c,WELL,0.086,0.083,PI)
	_trough(c)
	for x: float in [-0.238, -0.032]:
		c.box(Vector3(x, 0.080, PIVOT.z), Vector3(0.036, 0.076, 0.054), 0.014, WALNUT, C.WOOD)
		c.oval(Vector3(x, PIVOT.y, PIVOT.z), Vector3(0.021, 0.019, 0.019), LIGHT, C.WOOD)
		c.oval(Vector3(x, PIVOT.y, PIVOT.z + 0.018), Vector3(0.009, 0.009, 0.004), BRASS, C.BRASS)
	c.tube([Vector3(-0.263, PIVOT.y, PIVOT.z), Vector3(-0.007, PIVOT.y, PIVOT.z)],
		[0.008], BRASS, C.BRASS)
	# A tiny spindle holds the undyed ribbon behind the well.
	for x: float in [0.197, 0.325]:
		c.box(Vector3(x, 0.074, -0.124), Vector3(0.025, 0.064, 0.036), 0.011, WALNUT, C.WOOD)
		c.oval(Vector3(x, 0.111, -0.124), Vector3(0.015, 0.014, 0.014), LIGHT, C.WOOD)
	c.tube([Vector3(0.196, 0.111, -0.124), Vector3(0.326, 0.111, -0.124)], [0.007], BRASS, C.BRASS)
	c.tube([Vector3(0.219, 0.111, -0.124), Vector3(0.300, 0.111, -0.124)], [0.019], Color("e3c696"), C.PAPER, 12)
	for j in 9:
		var x := lerpf(0.222, 0.297, float(j) / 8.0)
		c.loop(Vector3(x, 0.111, -0.124), Vector3.UP * 0.019, Vector3.BACK * 0.019,
			0.0015, Color("f2dbae"), C.PAPER)
	return c.finish()


static func lever() -> ArrayMesh:
	var c := C.new()
	for x: float in [-0.068, 0.068]:
		c.tube([Vector3(x, 0, 0), Vector3(x, 0.030, 0.095), Vector3(x, 0.071, 0.186),
			Vector3(x, GRIP.y, GRIP.z)], [0.015, 0.013, 0.012, 0.014], WOOD, C.WOOD, 18)
		c.oval(Vector3(x, 0, 0), Vector3(0.016, 0.016, 0.016), BRASS, C.BRASS)
		var side := signf(x)
		c.oval(Vector3(x+side*0.014,0,0),Vector3(0.002,0.008,0.008),LIGHT,C.BRASS)
		# An inlaid line sits within the arm's existing profile.
		c.tube([Vector3(x+side*0.013,0.013,0.022),Vector3(x+side*0.011,0.044,0.127),
			Vector3(x+side*0.011,0.087,0.219)],[0.0010,0.0013,0.0008],LIGHT,C.BRASS,8)
	# The cross-pin bears on the central plunger, linking the arms to the plate.
	c.tube([Vector3(-0.068, 0.055, 0.130), Vector3(0.068, 0.055, 0.130)],
		[0.007], BRASS, C.BRASS, 9)
	c.oval(Vector3(0, 0.055, 0.130), Vector3(0.015, 0.012, 0.013), LIGHT, C.BRASS)
	c.tube([GRIP + Vector3.LEFT * 0.128, GRIP + Vector3.RIGHT * 0.128], [0.011], BRASS, C.BRASS, 10)
	for sign: float in [-1.0, 1.0]:
		var grip := GRIP + Vector3.RIGHT * sign * 0.068
		c.tube([grip + Vector3.LEFT * 0.044, grip, grip + Vector3.RIGHT * 0.044],
			[0.013, 0.017, 0.013], Color("925b39"), C.WOOD, 20)
		for k in 4:
			var x := grip.x + (float(k) - 1.5) * 0.018
			c.loop(Vector3(x, GRIP.y, GRIP.z), Vector3.UP * 0.016, Vector3.BACK * 0.016,
				0.0010, WALNUT, C.WOOD)
		c.oval(GRIP + Vector3.RIGHT * sign * 0.130, Vector3(0.009, 0.017, 0.017), BRASS, C.BRASS)
	return c.finish()


static func plunger() -> ArrayMesh:
	var c := C.new()
	c.box(Vector3.ZERO,Vector3(0.176,0.020,0.140),0.023,CLAY,C.ENAMEL)
	c.box(Vector3.UP*0.009,Vector3(0.155,0.006,0.120),0.019,GLAZE,C.ENAMEL)
	c.oval(Vector3.UP*0.010,Vector3(0.070,0.004,0.052),GLAZE.lightened(0.08),C.ENAMEL)
	c.star(Vector3.UP * 0.012, 0.029, Basis.IDENTITY, BRASS, C.BRASS)
	c.tube([Vector3.UP * 0.011, Vector3.UP * 0.050], [0.009, 0.008], BRASS, C.BRASS, 10)
	c.oval(Vector3.UP * 0.052, Vector3(0.014, 0.010, 0.014), BRASS, C.BRASS)
	return c.finish()

# The liquid spans the tray, the trough and the middle of the well. UV.x
# records progress along it so the wet front can advance without moving it.
static func flow() -> ArrayMesh:
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROWS := 48
	const SIDES := 12
	for i in range(ROWS+1):
		var t := float(i)/ROWS
		var x := lerpf(-0.031,WELL.x,t)
		var rise := smoothstep(0.69,1.0,t)
		var y := 0.051+0.014*rise
		var slope := 0.014*(smoothstep(0.69,1.0,minf(1.0,t+0.001)) \
			-smoothstep(0.69,1.0,maxf(0.0,t-0.001)))/(0.002*(WELL.x+0.031))
		for j in range(SIDES+1):
			var a := TAU*float(j)/SIDES
			var n := Vector3(-slope*cos(a),cos(a),0.17*sin(a)).normalized()
			surf.set_normal(n)
			surf.set_uv(Vector2(t,0.5+0.5*sin(a)))
			surf.add_vertex(Vector3(x,y+0.0015*cos(a),0.010*sin(a)))
		if i:
			for j in range(SIDES):
				var k := (i-1)*(SIDES+1)+j
				for ix: int in [k,k+SIDES+1,k+1,k+1,k+SIDES+1,k+SIDES+2]:
					surf.add_index(ix)
	return surf.commit()

# Curved highlights lie on the unit ellipsoid used for the liquid surface.
static func pool_mark(swirl: bool) -> ArrayMesh:
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEPS := 48
	for i in range(STEPS+1):
		var t := float(i)/STEPS
		var a := 0.4+TAU*1.10*t if swirl else lerpf(3.55,5.03,t)
		var r := lerpf(0.12,0.62,t) if swirl else 0.77
		var w := (0.020 if swirl else 0.035)*pow(maxf(0.0,sin(PI*t)),0.65)
		for side: float in [-1.0,1.0]:
			var rr := r+side*w
			var x := rr*cos(a)
			var z := rr*sin(a)
			var y := sqrt(maxf(0.0,1.0-x*x-z*z))+0.025
			surf.set_normal(Vector3(x,y,z).normalized())
			surf.add_vertex(Vector3(x,y,z))
		if i:
			var k := (i-1)*2
			for ix: int in [k,k+2,k+1,k+1,k+2,k+3]:
				surf.add_index(ix)
	return surf.commit()


static func mash(kind: String) -> ArrayMesh:
	var c := C.new()
	var main := colour(kind)
	if kind == "bilberry":
		for j in 9:
			var a := float(j) * 2.39996
			var r := 0.018 * sqrt(float(j))
			var p := Vector3(cos(a) * r * 1.30, 0.014 + 0.004 * sin(a), sin(a) * r)
			c.oval(p, Vector3(0.016, 0.015, 0.016), main.lerp(Color("7888ba"), 0.14 + 0.04 * (j % 3)), C.ENAMEL)
			if j % 3 == 0:
				c.star(p + Vector3.UP * 0.014, 0.006, Basis.IDENTITY, GREEN, C.PAPER)
	else:
		for j in 3:
			var at := Vector3((float(j) - 1.0) * 0.043, 0.009, 0.018 * sin(float(j) * 2.4))
			var petals := 7 if kind == "marigold" else 5
			for k in petals:
				var a := TAU * float(k) / petals + float(j)
				var turn := Basis(Vector3.UP, a)
				var p := at + turn * Vector3.BACK * 0.016
				c.oval(p, Vector3(0.008, 0.0055, 0.017), main.lerp(Color("f1bd78") if kind == "marigold" else Color("d9b8e1"),
					0.15 + 0.07 * (k % 3)), C.PAPER, turn)
			c.oval(at + Vector3.UP * 0.004, Vector3(0.010, 0.008, 0.010), BRASS, C.ENAMEL)
	return c.finish()


static func _ribbon_path(t: float) -> Vector3:
	if t<0.30:
		return Vector3(0.260,0.111,-0.124).bezier_interpolate(Vector3(0.287,0.118,-0.099),
			Vector3(0.233,0.092,-0.088),Vector3(0.218,0.085,-0.077),t/0.30)
	if t<0.48:
		return Vector3(0.218,0.085,-0.077).bezier_interpolate(Vector3(0.204,0.077,-0.052),
			Vector3(0.207,0.063,-0.020),Vector3(0.211,0.063,0.0),(t-0.30)/0.18)
	if t<0.77:
		return Vector3(0.211,0.063,0.0).bezier_interpolate(Vector3(0.220,0.057,0.022),
			Vector3(0.206,0.094,0.057),Vector3(0.215,0.085,0.075),(t-0.48)/0.29)
	return Vector3(0.215,0.085,0.075).bezier_interpolate(Vector3(0.222,0.090,0.103),
		Vector3(0.216,0.049,0.133),Vector3(0.236,0.044,0.154),(t-0.77)/0.23)


## A narrow, folded cloth strip. UV.y runs from the spindle through the well
## and onto the loose end, so the shader can draw the wet colour along it.
static func ribbon() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns := 7
	var rows := 49
	for face in 2:
		var sign_value := 1.0 if face == 0 else -1.0
		for i in rows:
			var t := float(i) / float(rows - 1)
			var centre := _ribbon_path(t)
			var tangent := (_ribbon_path(minf(1.0, t + 0.001)) -
				_ribbon_path(maxf(0.0, t - 0.001))).normalized()
			var side := Vector3.UP.cross(tangent).normalized()
			for j in columns:
				var u := float(j) / float(columns - 1) * 2.0 - 1.0
				var p := centre + side * u * 0.014
				p.y += 0.0018 * (1.0 - u * u) + sign_value * 0.0007
				tool.set_uv(Vector2((u + 1.0) * 0.5, t))
				tool.set_normal((Vector3.UP + side * u * 0.10).normalized() * sign_value)
				tool.add_vertex(p)
			if i > 0:
				for j in columns - 1:
					var a := face * rows * columns + (i - 1) * columns + j
					var b := a + columns
					if face == 0:
						for index in [a, b, a + 1, a + 1, b, b + 1]:
							tool.add_index(index)
					else:
						for index in [a, a + 1, b, a + 1, b + 1, b]:
							tool.add_index(index)
	var layer := rows*columns
	for i in rows-1:
		for edge: int in [0,columns-1]:
			var a := i*columns+edge
			var b := a+columns
			for ix: int in [a,b,a+layer,b,b+layer,a+layer]:
				tool.add_index(ix)
	for row: int in [0,rows-1]:
		for j in columns-1:
			var a := row*columns+j
			for ix: int in [a,a+1,a+layer,a+1,a+1+layer,a+layer]:
				tool.add_index(ix)
	return tool.commit()
