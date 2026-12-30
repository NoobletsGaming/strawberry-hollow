extends Node3D
## Two living roots shelter the race channels. All geometry and marks use
## runnels-local coordinates. This scene adds no physics or processing.

const PAINT := preload("res://features/hollow/glen/rain/root_arch.gdshader")
const RILL := preload("res://features/hollow/glen/rain/runnels.gd")
const LEFT := -1
const RIGHT := 1
const HALF_SPAN := 0.76
const CROWN_Z := -4.20
const CLEAR_HALF_WIDTH := 0.30
const CLEAR_HEIGHT := 0.57

class Batch:
	var tool := SurfaceTool.new()
	var count := 0

	func _init() -> void:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	func vertex(p: Vector3, uv: Vector2, kind: float, tint: Color) -> int:
		tool.set_color(tint)
		tool.set_uv(uv)
		tool.set_uv2(Vector2(kind, 0.0))
		tool.add_vertex(p)
		count += 1
		return count - 1

	func tri(a: int, b: int, c: int) -> void:
		tool.add_index(a)
		tool.add_index(b)
		tool.add_index(c)

	func quad(a: int, b: int, c: int, d: int) -> void:
		tri(a, b, d)
		tri(d, b, c)

	func finish() -> ArrayMesh:
		tool.generate_normals()
		return tool.commit()

var _built := false
var _season := 0
var _rill: Node3D
var _parts: Array[MeshInstance3D] = []
var _paint: ShaderMaterial

static func _sign(side: int) -> float:
	return -1.0 if side < 0 else 1.0

static func _index(side: int) -> int:
	return 0 if side < 0 else 1

static func _unit(t: float) -> float:
	return clampf(t, 0.0, 1.0) if is_finite(t) else 0.0

static func arch_centre(side: int) -> Vector3:
	return Vector3(_sign(side) * 1.14, 0.0, CROWN_Z)

## The ends enter the surrounding floor. The centre follows the channel,
## rather than forming a straight beam across it.
static func root_point(side: int, u: float) -> Vector3:
	var t := _unit(u)
	var s := _sign(side)
	var c := arch_centre(side)
	var hump := maxf(0.0, sin(PI*t))
	# The two roots lean differently. A small returning bend in each crown
	# breaks the symmetry without moving the clear strip over the water.
	return Vector3(c.x + (t-0.5)*2.0*HALF_SPAN + s*0.035*hump + 0.018*sin(TAU*t)*hump,
		-0.10 + 1.41*pow(hump, 0.72) + 0.055*s*sin(TAU*t)*hump,
		c.z + 0.052*sin(TAU*t+s*0.6) + 0.043*s*hump + 0.018*sin(3.0*PI*t+s)*hump)

static func root_radius(u: float) -> float:
	var t := _unit(u)
	var h := maxf(0.0, sin(PI*t))
	return (0.090 + 0.102*pow(1.0-h, 1.18)) * \
		(1.0 + 0.10*sin(TAU*t+0.65)*h + 0.05*(1.0-t))

static func _frame(side: int, u: float) -> Basis:
	var t := _unit(u)
	var d := (root_point(side, minf(1.0, t+0.0001)) - root_point(side, maxf(0.0, t-0.0001))).normalized()
	var across := d.cross(Vector3.UP).normalized()
	var up := across.cross(d).normalized()
	return Basis(d, up, across)

## Surface at an angle around the root. PI/2 is its upper side and 0 faces
## downstream toward the source-side camera. The radius variation is shared
## with the mesh so these marks remain on its bark.
static func root_surface(side: int, u: float, angle: float) -> Vector3:
	var t := _unit(u)
	var a := angle if is_finite(angle) else 0.0
	var f := _frame(side, t)
	var r := root_radius(t) * (1.0 + 0.055*sin(3.0*a+7.0*t+_sign(side)) + \
		0.028*sin(7.0*a-4.0*t) + 0.012*sin(13.0*a+6.0*t))
	return root_point(side, t) + f.z*(r*cos(a)) + f.y*(0.88*r*sin(a))

static func crown_mark(side: int) -> Vector3:
	return root_surface(side, 0.5, PI*0.5)

## A camera frame looking at the crown from the open upstream side.
static func camera_mark(side: int) -> Transform3D:
	var c := arch_centre(side)
	var p := Vector3(c.x, 0.66, c.z+0.84)
	return Transform3D(Basis.looking_at((crown_mark(side)-p).normalized(), Vector3.UP), p)

## A downstream-facing camera or boat frame through the clear opening.
static func underpass_pose(side: int, progress: float, level: float) -> Transform3D:
	return RILL.channel_pose(side, lerpf(0.60, 0.86, _unit(progress)), level)

static func _tube(b: Batch, points: Array[Vector3], first: float, last_radius: float,
		kind: float, tint: Color, sides := 7) -> void:
	var previous := -1
	var distance := 0.0
	for i in points.size():
		var t := float(i)/float(maxi(1, points.size()-1))
		if i > 0:
			distance += points[i].distance_to(points[i-1])
		var tangent := (points[mini(i+1, points.size()-1)] - points[maxi(0, i-1)]).normalized()
		var right := tangent.cross(Vector3.UP).normalized()
		if right.length_squared() < 0.01:
			right = tangent.cross(Vector3.RIGHT).normalized()
		var up := right.cross(tangent).normalized()
		var start := b.count
		for j in sides+1:
			var a := TAU*float(j)/float(sides)
			var r := lerpf(first, last_radius, t)
			b.vertex(points[i] + right*cos(a)*r + up*sin(a)*r, Vector2(float(j)/sides, distance), kind, tint)
		if previous >= 0:
			for j in sides:
				b.quad(previous+j, previous+j+1, start+j+1, start+j)
		previous = start

static func _root(b: Batch, side: int, bark: Color) -> void:
	var previous := -1
	var distance := 0.0
	var last_p := root_point(side, 0.0)
	const N := 64
	const S := 18
	for i in N+1:
		var t := float(i)/float(N)
		var p := root_point(side, t)
		distance += p.distance_to(last_p)
		last_p = p
		var start := b.count
		for j in S+1:
			var a := TAU*float(j)/float(S)
			var shade := 0.76 + 0.20*(0.5+0.5*sin(a)) + 0.04*cos(6.0*a+5.0*t)
			b.vertex(root_surface(side, t, a), Vector2(float(j)/S, distance), 0.0, bark*shade)
		if previous >= 0:
			for j in S:
				b.quad(previous+j, previous+j+1, start+j+1, start+j)
		previous = start

static func _oval(b: Batch, p: Vector3, frame: Basis, size: Vector3, kind: float, tint: Color,
		phase := 0.0) -> void:
	var previous := -1
	for i in 6:
		var phi := 0.003 + (PI-0.006)*float(i)/5.0
		var start := b.count
		for j in 9:
			var a := TAU*float(j)/9.0
			var r := 1.0 + 0.06*sin(3.0*a+phase+phi)
			var q := Vector3(cos(a)*sin(phi)*size.x*r, cos(phi)*size.y, sin(a)*sin(phi)*size.z*r)
			b.vertex(p + frame*q, Vector2(float(j)/9.0, float(i)/5.0), kind,
				tint*(1.0-0.18*float(i)/5.0))
		if previous >= 0:
			for j in 9:
				var n := (j+1)%9
				b.quad(previous+j, previous+n, start+n, start+j)
		previous = start

## Curved leaves and petals are folded surfaces with a rounded tip and a
## raised midrib. Their geometry stays visible from either side.
static func _blade(b: Batch, base: Vector3, forward: Vector3, lateral: Vector3,
		normal: Vector3, width: float, cup: float, kind: float, tint: Color, notch := false) -> void:
	var previous := -1
	for i in 9:
		var t := float(i)/8.0
		var start := b.count
		for j in 5:
			var u := float(j)/2.0-1.0
			var v := t
			if notch:
				v -= 0.105*(1.0-absf(u))*pow(t, 8.0)
			var w := width*(0.025 + 0.975*pow(maxf(0.0, sin(PI*v)), 0.55))
			var p := base + forward*v + lateral*(u*w) + normal*(cup*sin(PI*v)*(0.35+0.65*u*u))
			b.vertex(p, Vector2(u, v), kind, tint*(0.72+0.28*v))
		if previous >= 0:
			for j in 4:
				b.quad(previous+j, previous+j+1, start+j+1, start+j)
		previous = start

static func _primrose(b: Batch, base: Vector3, direction: Vector3, scale: float, blush: bool) -> void:
	var green := Color("78933f").srgb_to_linear()
	var stem: Array[Vector3] = []
	var top := base + direction.normalized()*scale
	for i in 5:
		var t := float(i)/4.0
		stem.append(base.lerp(top, t) + Vector3(0.012*sin(PI*t), 0.0, 0.006*sin(PI*t)))
	_tube(b, stem, 0.007, 0.0035, 6.0, green, 6)
	var n := Vector3(0.18*direction.x, 1.0, 0.32).normalized()
	var x := n.cross(Vector3.BACK).normalized()
	var z := n.cross(x).normalized()
	for j in 3:
		var a := TAU*float(j)/3.0 + 0.4
		var d := x*cos(a) + z*sin(a)
		_blade(b, base+Vector3.UP*0.015, d*scale*0.42 + Vector3.UP*0.025,
			n.cross(d).normalized(), Vector3.UP, 0.022, 0.008, 6.0, green)
	var petal := Color("e5a1ae" if blush else "f3e3c3").srgb_to_linear()
	for j in 5:
		var a := TAU*float(j)/5.0 + 0.28
		var d := x*cos(a) + z*sin(a)
		_blade(b, top+d*0.008, d*scale*0.34, n.cross(d).normalized(), n,
			scale*0.14, scale*0.09, 3.0, petal, true)
	_oval(b, top+n*0.008, Basis(x, n, z), Vector3(scale*0.095, scale*0.055, scale*0.095),
		4.0, Color("e8b94b").srgb_to_linear())

static func _moss_tuft(b: Batch, at: Vector3, frame: Basis, tint: Color, phase: float) -> void:
	for j in 4:
		var a := phase + float(j)*2.39996
		var d := frame.x*cos(a) + frame.z*sin(a)
		var w := frame.y.cross(d).normalized()*0.0035
		var root := at+d*0.003
		var mid := root + frame.y*(0.017+0.004*sin(a)) + d*0.004
		var tip := root + frame.y*(0.026+0.005*sin(a)) + d*0.012
		var i := b.vertex(root-w, Vector2.ZERO, 2.0, tint*0.67)
		b.vertex(root+w, Vector2.ZERO, 2.0, tint*0.67)
		b.vertex(mid+w*0.55, Vector2.ZERO, 2.0, tint)
		b.vertex(mid-w*0.55, Vector2.ZERO, 2.0, tint)
		b.vertex(tip, Vector2.ZERO, 2.0, tint*1.10)
		b.quad(i, i+1, i+2, i+3)
		b.tri(i+3, i+2, i+4)

## A continuous cushion follows the bark. Its scalloped margins sink into the
## root, and the middle lifts into soft hummocks rather than separate spots.
static func _moss_point(side: int, along: float, across: float) -> Vector3:
	var u := _unit(along)
	var v := clampf(across, -1.0, 1.0)
	var t := lerpf(0.055, 0.945, u)
	var fade := maxf(0.035, pow(maxf(0.0, sin(PI*u)), 0.42))
	var centre := PI*0.5 - 0.20 + 0.11*sin(12.0*t+_sign(side))
	var width := (0.84 + 0.12*sin(31.0*t+_sign(side)) + 0.07*sin(57.0*t))*fade
	var angle := centre + v*width
	var f := _frame(side, t)
	var outward := (f.z*cos(angle) + f.y*sin(angle)).normalized()
	var cushion := pow(maxf(0.0, 1.0-v*v), 0.72)*fade
	var height := 0.023 + 0.005*sin(41.0*t+2.0*v) + 0.003*sin(73.0*t-3.0*v)
	return root_surface(side, t, angle) + outward*(-0.0025 + cushion*height)

static func _moss_strip(b: Batch, side: int) -> void:
	var low := Color("71833b").srgb_to_linear()
	var light := Color("a8ad58").srgb_to_linear()
	var previous := -1
	const ROWS := 80
	const WIDTH := 10
	for i in ROWS+1:
		var u := float(i)/ROWS
		var start := b.count
		for j in WIDTH+1:
			var v := 2.0*float(j)/WIDTH-1.0
			var sun := clampf(0.36 + 0.22*sin(19.0*u+_sign(side)) + \
				0.14*cos(37.0*u+2.0*v) + 0.16*(1.0-v*v), 0.0, 1.0)
			b.vertex(_moss_point(side, u, v), Vector2(v, u), 2.0, low.lerp(light, sun))
		if previous >= 0:
			for j in WIDTH:
				b.quad(previous+j, start+j, start+j+1, previous+j+1)
		previous = start
	# Fine shoots break the top edge in a few places, leaving the strip legible
	# at a distance. Their roots sit inside the continuous cushion.
	for i in 18:
		var u := (float(i)+0.65)/19.0
		var v := 0.47*sin(float(i)*2.39996+_sign(side))
		var t := lerpf(0.055, 0.945, u)
		var f := _frame(side, t)
		var normal := (f.y + f.z*(0.24 - v*0.45)).normalized()
		var frame := Basis(f.x, normal, f.x.cross(normal).normalized())
		var at := _moss_point(side, u, v) - normal*0.002
		_moss_tuft(b, at, frame, low.lerp(light, 0.48+0.22*sin(float(i)*1.8)), float(i)*1.9)

## Flattened, rolled cloth follows a curled centreline. The broad loose end
## turns back at its tip, while the shorter end tucks under the knot.
static func _ribbon_tail(b: Batch, knot: Vector3, s: float, short_end: bool, cloth: Color) -> void:
	var end := knot + (Vector3(s*0.11, -0.105, 0.08) if short_end else Vector3(s*0.36, -0.28, 0.17))
	var c1 := knot + (Vector3(s*0.06, 0.012, 0.07) if short_end else Vector3(s*0.12, 0.015, 0.10))
	var c2 := knot + (Vector3(s*0.18, -0.13, 0.15) if short_end else Vector3(s*0.44, -0.39, 0.25))
	var previous := -1
	for i in 29:
		var t := float(i)/28.0
		var a := knot.bezier_interpolate(c1, c2, end, maxf(0.0, t-0.001))
		var z := knot.bezier_interpolate(c1, c2, end, minf(1.0, t+0.001))
		var tangent := (z-a).normalized()
		var across := tangent.cross(Vector3.BACK).normalized()
		if across.length_squared() < 0.1:
			across = tangent.cross(Vector3.UP).normalized()
		across = across.rotated(tangent, s*(0.16+0.87*sin(PI*t)))
		var normal := tangent.cross(across).normalized()
		var width := (0.049+0.006*sin(PI*t))*(1.0-0.23*t)
		var start := b.count
		for j in 8:
			var phi := TAU*float(j)/8.0
			var v := cos(phi)
			var notch := 0.052*(1.0-absf(v))*pow(t, 12.0)
			var q := knot.bezier_interpolate(c1, c2, end, t-notch)
			q += across*v*width + normal*(0.0035*sin(phi)+0.006*(1.0-v*v)*sin(PI*t))
			b.vertex(q, Vector2(v, t), 5.0, cloth*(0.90+0.10*(1.0-absf(v))))
		if previous >= 0:
			for j in 8:
				var n := (j+1)%8
				b.quad(previous+j, previous+n, start+n, start+j)
		previous = start

static func _wrap(b: Batch, side: int, cloth: Color) -> void:
	var s := _sign(side)
	var centre := 0.19 if side < 0 else 0.81
	var previous := -1
	# A rounded, overlapping woven band, seated against the actual root surface.
	for i in 121:
		var t := float(i)/120.0
		var u := centre + s*0.066*(t-1.0)
		var angle := TAU*1.72*(t-1.0)
		var start := b.count
		for j in 8:
			var phi := TAU*float(j)/8.0
			var v := cos(phi)
			var at_u := u + v*(0.020+0.001*sin(PI*t))
			var f := _frame(side, at_u)
			var normal := (f.z*cos(angle)+f.y*sin(angle)).normalized()
			var p := root_surface(side, at_u, angle) + normal*(0.004+0.009*t+0.0035*sin(phi))
			b.vertex(p, Vector2(v, t), 8.0, cloth*(0.90+0.10*(1.0-absf(v))))
		if previous >= 0:
			for j in 8:
				var n := (j+1)%8
				b.quad(previous+j, previous+n, start+n, start+j)
		previous = start
	var knot := root_surface(side, centre, 0.0) + _frame(side, centre).z*0.022
	var twist := Basis(Vector3.BACK, s*0.35)
	_oval(b, knot, twist, Vector3(0.057, 0.040, 0.033), 8.3, cloth)
	_oval(b, knot+Vector3(-s*0.013, 0.003, 0.015), Basis(Vector3.BACK, -s*0.48),
		Vector3(0.024, 0.039, 0.019), 8.3, cloth*1.08)
	_ribbon_tail(b, knot, s, true, cloth)
	_ribbon_tail(b, knot, s, false, cloth)

func _ground(x: float, z: float) -> float:
	if is_instance_valid(_rill) and _rill.has_method("surface_height"):
		return float(_rill.call("surface_height", Vector2(x, z)))
	return 0.0

func _fingers(b: Batch, side: int, bark: Color) -> void:
	for end in 2:
		var dir := -1.0 if end == 0 else 1.0
		for j in 2:
			var t := (0.025+0.035*j) if end == 0 else (0.975-0.035*j)
			var start := root_point(side, t)
			var zdir := -1.0 if j == 0 or (side > 0 and end == 0) or (side < 0 and end == 1) else 1.0
			var x := clampf(start.x + dir*(0.12+0.05*j), -2.13, 2.13)
			var z := start.z + zdir*(0.26+0.13*j)
			var finish := Vector3(x, _ground(x, z)-0.035, z)
			var pts: Array[Vector3] = []
			for k in 9:
				var u := float(k)/8.0
				pts.append(start.bezier_interpolate(start+Vector3(dir*0.05, -0.02, zdir*0.07),
					finish+Vector3(-dir*0.04, 0.04, -zdir*0.08), finish, u))
			_tube(b, pts, 0.072-0.012*j, 0.009, 0.0, bark*0.86, 7)

func _build_arch(side: int) -> ArrayMesh:
	var b := Batch.new()
	var bark := Color("94613d").srgb_to_linear()
	var cloth := Color("e58b83").srgb_to_linear()
	_root(b, side, bark)
	_fingers(b, side, bark)
	var rng := RandomNumberGenerator.new()
	rng.seed = 88413 if side < 0 else 31697
	_moss_strip(b, side)
	for t: float in [0.075, 0.13, 0.87, 0.925]:
		var f := _frame(side, t)
		var p := root_surface(side, t, PI*0.5) - f.y*0.006
		var d := Vector3(0.18*_sign(side), 1.0, 0.28)
		_primrose(b, p, d, 0.14+rng.randf()*0.045, t < 0.5)
		if t < 0.10 or t > 0.90:
			_primrose(b, p+f.z*0.045, Vector3(-0.2*_sign(side), 1.0, 0.30), 0.12, t > 0.5)
	# Tiny layered shelf fungi stay on the landward faces of the feet.
	for t: float in [0.10, 0.89]:
		var f := _frame(side, t)
		for j in 2:
			var p := root_surface(side, t+0.015*j, 0.03) + f.z*(0.020+0.013*j)
			_oval(b, p, Basis.IDENTITY, Vector3(0.040+0.012*j, 0.012, 0.030), 7.0,
				Color("c49962").srgb_to_linear(), t*17.0)
	_wrap(b, side, cloth)
	return b.finish()

## Mount at identity beneath the initialized runnels node.
func setup(rill: Node3D = null) -> void:
	if _built:
		return
	_built = true
	_rill = rill
	_paint = ShaderMaterial.new()
	_paint.shader = PAINT
	_paint.set_shader_parameter(&"season", _season)
	for side: int in [LEFT, RIGHT]:
		var item := MeshInstance3D.new()
		item.name = "WestRoot" if side < 0 else "EastRoot"
		item.mesh = _build_arch(side)
		item.material_override = _paint
		add_child(item)
		_parts.append(item)

func set_season(season: int) -> void:
	_season = clampi(season, 0, 3)
	if _paint != null:
		_paint.set_shader_parameter(&"season", _season)

## A camera-only cutaway. Geometry has no collision or gameplay state.
func set_arch_visible(side: int, enabled: bool) -> void:
	if _built:
		_parts[_index(side)].visible = enabled
