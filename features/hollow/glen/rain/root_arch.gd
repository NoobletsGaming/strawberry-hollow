extends Node3D
## Two living roots shelter the race channels. All geometry and marks use
## runnels-local coordinates. This scene adds no physics or processing.

const PAINT := preload("res://features/hollow/glen/rain/root_arch.gdshader")
const RILL := preload("res://features/hollow/glen/rain/runnels.gd")
const LEFT := -1
const RIGHT := 1
const HALF_SPAN := 0.931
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

const FLEECE := preload("res://features/hollow/glen/rain/arch_nap.gd")
var _nap: FLEECE
var _last_light := Vector3(-1,-1,-1)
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
	# Spread the shoulders over the water while keeping the outside foot away
	# from the walking trail. A low, off-centre elbow turns each crown back.
	var outward := s*(t-0.5)
	# As the two thinner limbs turn toward the stream, each planted
	# foot bears away from the bow. The western elbow sags a little
	# further towards the stone where the shoulders meet.
	var outer_foot := 0.124*smoothstep(0.31, 0.50, outward)
	var shoulder := smoothstep(0.105,0.285, outward)*(1.0-smoothstep(0.29,0.5,outward))
	var hollow := smoothstep(.175,.4,-outward)*(1.-smoothstep(.40,.5,-outward))
	var crown := smoothstep(0.32, 0.40, t)*(1.0-smoothstep(0.60, 0.68, t))
	var elbow_at := 0.385 if side < 0 else 0.615
	var elbow_dist := (t-elbow_at)/0.072
	var elbow := exp(-elbow_dist*elbow_dist)*crown
	return Vector3(c.x + (t-0.5)*2.0*HALF_SPAN - s*outer_foot + s*(0.035*hump + 0.047*shoulder - 0.018*hollow) + 0.018*sin(TAU*t)*hump,
		-0.10 + 1.285*pow(hump, 0.78) + 0.025*hump + 0.043*s*sin(TAU*t)*hump - 0.055*crown + 0.050*elbow
			- (0.058 if side<0 else 0.016)*shoulder - (0.034 if side>0 else 0.011)*hollow,
		c.z + 0.052*sin(TAU*t+s*0.6) + 0.043*s*hump + 0.018*sin(3.0*PI*t+s)*hump - 0.070*elbow
			+ (0.071 if side<0 else -0.046)*shoulder - 0.067*hollow)

static func root_radius(u: float) -> float:
	var t := _unit(u)
	var h := maxf(0.0, sin(PI*t))
	return (0.112 + 0.080*pow(1.0-h, 1.18)) * \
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
	# Long, gently turning folds carry the wood around the bend. The deeper
	# furrow meanders independently of the smaller, rounded outer ridges.
	var knot_at := 0.43 if side < 0 else 0.57
	var knot_dist := (t-knot_at)/0.085
	var knot := exp(-knot_dist*knot_dist)*pow(0.5+0.5*cos(a-PI), 4.0)
	var twist := a + 0.23*sin(8.0*t+_sign(side)*0.6) + 0.13*sin(14.0*t-2.0*a) + 0.22*knot
	var furrow := pow(0.5+0.5*cos(3.0*twist+0.9*sin(5.0*t)), 5.0)
	var r := root_radius(t) * (1.0 + 0.105*cos(4.0*twist+0.8*sin(3.0*t)) + \
		0.025*cos(9.0*twist-4.0*t) - 0.05*furrow + 0.035*knot)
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
	const S := 24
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

## Leave the cloth's band clear of the raised growth on the wood.
static func _wrap_clear(side: int, t: float) -> float:
	var middle := 0.277 if side < 0 else 0.723
	return smoothstep(0.045, 0.080, absf(t-middle))

## A few low bark plates lift from the grain. Their margins and tips sink into
## the same swept surface, so they read as wood folds rather than loose strips.
static func _bark_plates(b: Batch, side: int, bark: Color) -> void:
	var distance := PackedFloat32Array([0.0])
	var last := root_point(side, 0.0)
	for i in 64:
		var p := root_point(side, float(i+1)/64.0)
		distance.append(distance[i]+p.distance_to(last))
		last = p
	# Along-root start, end, facing angle and half width in radians.
	var plates: Array[Vector4] = [
		Vector4(0.035, 0.155, -0.30, 0.34),
		Vector4(0.245, 0.440, 0.18, 0.34),
		Vector4(0.365, 0.585, -0.40, 0.32),
		Vector4(0.555, 0.755, 0.22, 0.36),
		Vector4(0.845, 0.975, -0.24, 0.32),
		Vector4(0.055, 0.245, 0.12, 0.40),
		Vector4(0.345, 0.515, -0.20, 0.42),
		Vector4(0.545, 0.725, 0.18, 0.40),
		Vector4(0.785, 0.965, -0.22, 0.38),
	]
	for k in plates.size():
		var plate := plates[k]
		var previous := -1
		for i in 13:
			var q := float(i)/12.0
			var t := lerpf(plate.x, plate.y, q)
			var taper := pow(maxf(0.0, sin(PI*q)), 0.65)
			var angle := plate.z + 0.42*sin(PI*q+float(k)*0.5)*_sign(side)
			if k >= 5:
				angle = PI-angle
			var di := mini(63, floori(t*64.0))
			var along := lerpf(distance[di], distance[di+1], t*64.0-float(di))
			var f := _frame(side, t)
			var start := b.count
			for j in 5:
				var v := float(j)/2.0-1.0
				var a := angle + v*plate.w*(0.10+0.90*taper)
				var normal := (f.z*cos(a)+f.y*sin(a)).normalized()
				var ridge := taper*pow(maxf(0.0, 1.0-v*v), 1.4)
				var p := root_surface(side, t, a) + normal*(-0.006+0.021*ridge*_wrap_clear(side, t))
				var shade := 0.76 + 0.20*(0.5+0.5*sin(a)) + 0.04*cos(6.0*a+5.0*t)
				b.vertex(p, Vector2(a/TAU, along), 0.0, bark*shade*(1.0+0.035*ridge))
			if previous >= 0:
				for j in 4:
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
	# A rounded cushionlet and two short fibres catch light without looking
	# like a row of grass blades on the crown.
	var previous := -1
	for ring in 3:
		var height := float([-0.004, 0.009, 0.017][ring])
		var radius := float([0.006, 0.009, 0.0045][ring])
		var start := b.count
		for j in 5:
			var a := TAU*float(j)/5.0+phase
			var d := frame.x*cos(a)+frame.z*sin(a)
			var p := at+frame.y*height+d*radius+frame.x*(height*0.18*sin(phase))
			b.vertex(p, Vector2.ZERO, 2.0, tint*(0.75+0.22*float(ring)/2.0))
		if previous >= 0:
			for j in 5:
				var next := (j+1)%5
				b.quad(previous+j, previous+next, start+next, start+j)
		previous = start
	var tip := b.vertex(at+frame.y*0.020, Vector2.ZERO, 2.0, tint*1.10)
	for j in 5:
		b.tri(previous+j, previous+(j+1)%5, tip)
	for j in 2:
		var a := phase + float(j)*2.39996
		var d := frame.x*cos(a) + frame.z*sin(a)
		var w := frame.y.cross(d).normalized()*0.0025
		var root := at+d*0.003
		var mid := root + frame.y*(0.013+0.003*sin(a)) + d*0.004
		var end := root + frame.y*(0.023+0.004*sin(a)) + d*0.010
		var i := b.vertex(root-w, Vector2.ZERO, 2.0, tint*0.67)
		b.vertex(root+w, Vector2.ZERO, 2.0, tint*0.67)
		b.vertex(mid+w*0.55, Vector2.ZERO, 2.0, tint)
		b.vertex(mid-w*0.55, Vector2.ZERO, 2.0, tint)
		b.vertex(end, Vector2.ZERO, 2.0, tint*1.10)
		b.quad(i, i+1, i+2, i+3)
		b.tri(i+3, i+2, i+4)

## A narrow bed joins the cushions across the crown. Most of the visible
## moss is in the separate rounded growths on either face.
static func _moss_point(side: int, along: float, across: float) -> Vector3:
	var u := _unit(along)
	var v := clampf(across, -1.0, 1.0)
	var t := lerpf(0.055, 0.945, u)
	var fade := maxf(0.035, pow(maxf(0.0, sin(PI*u)), 0.42))
	var centre := PI*0.5 + 0.07*sin(12.0*t+_sign(side))
	var width := (0.40 + 0.06*sin(24.0*t+_sign(side)))*fade
	var angle := centre + v*width
	var f := _frame(side, t)
	var outward := (f.z*cos(angle) + f.y*sin(angle)).normalized()
	var cushion := pow(maxf(0.0, 1.0-v*v), 0.72)*fade
	var height := 0.028 + 0.005*sin(25.0*t+2.0*v)
	return root_surface(side, t, angle) + outward*(-0.006 + cushion*height*_wrap_clear(side, t))

static func _moss_strip(b: Batch, side: int) -> void:
	var low := Color("70853c").srgb_to_linear()
	var light := Color("bbc45d").srgb_to_linear()
	var previous := -1
	const ROWS := 48
	const WIDTH := 6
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
				b.quad(previous+j, previous+j+1, start+j+1, start+j)
		previous = start

## Large cushions and smaller hanging lobes overlap the crown. Each has its
## own centre, length, angle and depth, leaving little windows of bare bark.
static func _moss_layout(back: bool) -> Array[Vector4]:
	var layout: Array[Vector4] = [
		Vector4(0.105, 0.072, 0.96, 0.046), Vector4(0.255, 0.105, 0.80, 0.065),
		Vector4(0.415, 0.115, 1.01, 0.062), Vector4(0.565, 0.105, 0.77, 0.070),
		Vector4(0.725, 0.115, 1.00, 0.058), Vector4(0.875, 0.085, 0.84, 0.060),
		Vector4(0.180, 0.040, 0.23, 0.039), Vector4(0.355, 0.050, 0.20, 0.046),
		Vector4(0.500, 0.045, 0.14, 0.040), Vector4(0.665, 0.049, 0.27, 0.045),
		Vector4(0.805, 0.043, 0.19, 0.041),
	]
	if back:
		for k in layout.size():
			var lobe := layout[k]
			lobe.x += 0.012*sin(float(k)*2.3+0.5)
			lobe.z += 0.06*sin(float(k)*1.7)
			layout[k] = lobe
	# The long pads are the underlayer. Let little clusters break the
	# skyline instead of outlining an even row of full cushions.
	for k in layout.size():
		layout[k].w *= .82+.043*sin(3.73*float(k))
	return layout

static func _lobe_angle(side: int, t: float, q: float, v: float, lobe: Vector4, k: int, back: bool) -> float:
	var oval := sqrt(maxf(0.0004, 1.0-q*q))
	var width := (0.90+0.08*sin(float(k)*2.1)) if k < 6 else (0.49+0.06*cos(float(k)*1.8))
	# Scallop the lower margin in unequal, overlapping cushions. The upper
	# margin remains seated in the crown rather than forming a leaf edge.
	var lower := 1.0-smoothstep(-0.85, -0.15, v)
	var scallop := 1.0 + lower*(0.15*sin(2.1*PI*q+float(k)*1.7) + \
		0.055*sin(3.3*PI*q+float(k)*2.6))
	var lean := 0.23*sin(float(k)*2.4+_sign(side))
	var angle := lobe.z + lean*q + v*width*oval*scallop + 0.035*sin(16.0*t+_sign(side))
	return PI-angle if back else angle

static func _lobe_point(side: int, t: float, q: float, v: float, lobe: Vector4, k: int, back: bool) -> Vector3:
	var angle := _lobe_angle(side, t, q, v, lobe, k, back)
	var f := _frame(side, t)
	var outward := (f.z*cos(angle)+f.y*sin(angle)).normalized()
	var axial := pow(maxf(0.0, 1.0-q*q), 0.58)
	var roundness := pow(maxf(0.0, 1.0-v*v), 0.56)
	return root_surface(side, t, angle) + outward*(-0.006 + lobe.w*axial*roundness*_wrap_clear(side, t))

static func _moss_lobes(b: Batch, side: int) -> void:
	var low := Color("70853c").srgb_to_linear()
	var light := Color("bbc45d").srgb_to_linear()
	for back: bool in [false, true]:
		var lobes := _moss_layout(back)
		for k in lobes.size():
			var lobe := lobes[k]
			var previous := -1
			var rows := 9 if k < 6 else 7
			var columns := 7 if k < 6 else 6
			for i in rows:
				var q := 2.0*float(i)/float(rows-1)-1.0
				var t := lobe.x+q*lobe.y
				var start := b.count
				for j in columns:
					var v := 2.0*float(j)/float(columns-1)-1.0
					var sun := clampf(0.49+0.18*sin(18.0*t+float(k)) + \
						0.22*(1.0-v*v)-0.11*absf(q), 0.0, 1.0)
					b.vertex(_lobe_point(side, t, q, v, lobe, k, back), Vector2(v, q), 2.15, low.lerp(light, sun))
				if previous >= 0:
					for j in range(columns-1):
						if back:
							b.quad(previous+j, start+j, start+j+1, previous+j+1)
						else:
							b.quad(previous+j, previous+j+1, start+j+1, start+j)
				previous = start
			# Uneven velvet buds break the lower margin of each clump.
			var shoots := 2 if k < 6 else 1
			for i in shoots:
				var q := -0.45+float(i)*0.84 if shoots > 1 else 0.12
				var v := -0.62+0.18*sin(float(i)*2.4+float(k))
				var t := lobe.x+q*lobe.y
				var f := _frame(side, t)
				var angle := _lobe_angle(side, t, q, v, lobe, k, back)
				var normal := (f.z*cos(angle)+f.y*sin(angle)).normalized()
				var frame := Basis(f.x, normal, f.x.cross(normal).normalized())
				var at := _lobe_point(side, t, q, v, lobe, k, back) - normal*0.002
				if _wrap_clear(side, t) > 0.98:
					_moss_tuft(b, at, frame, low.lerp(light, 0.65+0.18*sin(float(i+k))), float(i+4*k)*1.9)

## Small open flowers nest inside the cushions, facing out over the water.
static func _moss_blossom(b: Batch, side: int, k: int, pink: bool, back: bool) -> void:
	var lobe := _moss_layout(back)[k]
	if _wrap_clear(side, lobe.x) < 0.98:
		return
	var base := _lobe_point(side, lobe.x, 0.0, 0.18, lobe, k, back)
	var n := Vector3(0.12*_sign(side), 0.74, -0.67 if back else 0.67).normalized()
	var x := n.cross(Vector3.RIGHT).normalized()
	var z := n.cross(x).normalized()
	var top := base + n*0.055
	var stem: Array[Vector3] = [base-n*0.004, base+n*0.024+Vector3.UP*0.005, top]
	_tube(b, stem, 0.0036, 0.0024, 6.0, Color("829943").srgb_to_linear(), 5)
	var petal := Color("f1a2b7" if pink else "f8e9c9").srgb_to_linear()
	for j in 5:
		var a := TAU*float(j)/5.0 + 0.26
		var d := x*cos(a)+z*sin(a)
		var across := n.cross(d).normalized()
		var previous := -1
		for i in 7:
			var u := float(i)/6.0
			var width := 0.019*(0.025+0.975*pow(maxf(0.0, sin(PI*pow(u, 0.78))), 0.56))
			var start := b.count
			for col in 3:
				var v := float(col)-1.0
				var p := top + d*(0.005+0.050*u) + across*(v*width) + \
					n*(0.012*sin(PI*u)*(0.55+0.45*v*v))
				b.vertex(p, Vector2(v, u), 3.0, petal*(0.78+0.22*u))
			if previous >= 0:
				for col in 2:
					b.quad(previous+col, previous+col+1, start+col+1, start+col)
			previous = start
	var disk_previous := -1
	for i in 5:
		var phi := PI*(0.02+0.96*float(i)/4.0)
		var start := b.count
		for j in 8:
			var a := TAU*float(j)/8.0
			var p := top+n*(0.011*cos(phi)) + (x*cos(a)+z*sin(a))*(0.014*sin(phi))
			b.vertex(p, Vector2(float(j)/8.0, float(i)/4.0), 4.0, Color("e9b950").srgb_to_linear())
		if disk_previous >= 0:
			for j in 8:
				var next := (j+1)%8
				b.quad(disk_previous+j, disk_previous+next, start+next, start+j)
		disk_previous = start

## Folded, tapered pinnae share the same midrib direction as their frond.
static func _fern_pinna(b: Batch, base: Vector3, forward: Vector3, normal: Vector3,
		width: float, tint: Color) -> void:
	var across := normal.cross(forward).normalized()
	var previous := -1
	for i in 5:
		var t := float(i)/4.0
		var w := width*(0.035+0.965*pow(maxf(0.0, sin(PI*t)), 0.64))
		var start := b.count
		for j in 3:
			var v := float(j)-1.0
			var p := base + forward*t + across*(v*w) + normal*(0.004*sin(PI*t)*(1.0-v*v))
			b.vertex(p, Vector2(v, t), 6.0, tint*(0.77+0.23*t))
		if previous >= 0:
			for j in 2:
				b.quad(previous+j, previous+j+1, start+j+1, start+j)
		previous = start

## One small fern at the outer foot, with four arching fronds and a curled
## emerging shoot. Fronds lean away from the channel and the fabric wrap.
static func _fern(b: Batch, side: int) -> void:
	var t := 0.105 if side < 0 else 0.895
	var u := (t-0.055)/0.89
	var f := _frame(side, t)
	var base := _moss_point(side, u, -0.12) - f.y*0.009
	var green := Color("829f42").srgb_to_linear()
	var stem := Color("78943b").srgb_to_linear()
	var s := _sign(side)
	for k in 4:
		var a := -1.05+float(k)*0.69
		var d := Vector3(s*cos(a), 0.0, 0.42+0.72*sin(a)).normalized()
		var sideward := Vector3.UP.cross(d).normalized()
		var h := 0.20+0.035*sin(float(k)*1.7+s)
		var reach := 0.14+0.025*float(k%3)
		var c1 := base + Vector3.UP*(h*0.62) + d*(reach*0.08)
		var c2 := base + Vector3.UP*(h*1.30) + d*(reach*0.68)
		var tip := base + Vector3.UP*(h*0.82) + d*reach
		var points: Array[Vector3] = []
		for j in 8:
			points.append(base.bezier_interpolate(c1, c2, tip, float(j)/7.0))
		_tube(b, points, 0.0055, 0.0018, 6.0, stem, 5)
		for j in 4:
			var q := 0.27+0.16*float(j)
			var p := base.bezier_interpolate(c1, c2, tip, q)
			var tangent := (base.bezier_interpolate(c1, c2, tip, q+0.001) - \
				base.bezier_interpolate(c1, c2, tip, q-0.001)).normalized()
			var normal := tangent.cross(sideward).normalized()
			var length := (0.048-0.0055*float(j))*(0.93+0.07*cos(float(k)*1.8))
			for sign_leaf: float in [-1.0, 1.0]:
				var leaf := (sideward*(sign_leaf*0.87)+tangent*0.49).normalized()*length
				_fern_pinna(b, p, leaf, normal, 0.010*(1.0-0.10*float(j)), green)
	var forward := Vector3(s*0.72, 0.0, 0.69).normalized()
	var centre := base + Vector3.UP*0.205 + forward*0.055
	var start := centre - Vector3.UP*0.032
	var curl: Array[Vector3] = []
	for i in 5:
		var q := float(i)/4.0
		curl.append(base.lerp(start, q) - forward*(0.018*sin(PI*q)))
	for i in 13:
		var q := float(i+1)/13.0
		var a := -PI*0.5+TAU*0.87*q
		var radius := 0.032*(1.0-0.76*q)
		curl.append(centre + forward*(cos(a)*radius) + Vector3.UP*(sin(a)*radius))
	_tube(b, curl, 0.0055, 0.0020, 6.0, stem, 5)

## A shallow fan with a rounded cream lip and shaded gills beneath it.
static func _shelf(b: Batch, side: int, t: float, size: float) -> void:
	var f := _frame(side, t)
	var out := f.z
	var across := Vector3.UP.cross(out).normalized()
	var base := root_surface(side, t, 0.08) - out*0.008
	var cap := Color("b87b45").srgb_to_linear()
	var lip := Color("ebc48a").srgb_to_linear()
	var gill := Color("aa835d").srgb_to_linear()
	var radii: Array[float] = [0.04, 0.30, 0.58, 0.82, 0.96, 1.0, 0.92, 0.60, 0.04]
	var previous := -1
	for i in radii.size():
		var r := radii[i]
		var start := b.count
		for j in 11:
			var a := PI*float(j)/10.0
			var scallop := 1.0+0.035*sin(5.0*a+side*0.7)+0.025*sin(9.0*a+t*17.0)
			var p := base + across*(cos(a)*size*0.75*r*scallop) + out*(sin(a)*size*r*scallop)
			var y := size*0.25*(1.0-0.78*r*r) if i < 5 else size*0.025
			if i >= 6:
				y = size*0.25*(-0.10+0.14*(1.0-r))
			p.y += y
			var kind := 7.0 if i < 4 else (7.2 if i < 6 else 7.4)
			var tint := cap.lerp(lip, smoothstep(0.72, 1.0, r)) if i < 6 else gill
			b.vertex(p, Vector2(float(j)/10.0, r), kind, tint)
		if previous >= 0:
			for j in 10:
				b.quad(previous+j, start+j, start+j+1, previous+j+1)
		previous = start

## A flat strip folds around the gathered ends. Its buried start and finish
## overlap the final winding, and the loose ends leave its outward face.
static func _binding_fold(b: Batch, centre: Vector3, f: Basis, cloth: Color) -> void:
	var outward := -f.z
	var previous := -1
	for i in 17:
		var t := float(i)/16.0
		var a := PI+TAU*1.05*t
		var radial := f.y*sin(a)+outward*cos(a)
		var mid := centre+f.x*lerpf(-0.009, 0.009, t)+f.y*(0.025*sin(a))+outward*(0.014*cos(a))
		var start := b.count
		for j in 6:
			var phi := TAU*float(j)/6.0
			var v := cos(phi)
			var p := mid+f.x*(v*0.018)+radial*(0.0025*sin(phi))
			b.vertex(p, Vector2(v, t), 8.3, cloth*(0.91+0.09*(1.0-absf(v))))
		if previous >= 0:
			for j in 6:
				var next := (j+1)%6
				b.quad(previous+j, previous+next, start+next, start+j)
		previous = start

## The long tail hangs vertically out of the binding then cups toward
## the stream. Keep a downhill tangent and a finite screen-plane normal,
## including at the hem, so the two cloth edges never trade sides.
static func _ribbon_tail(b: Batch, knot: Vector3, s: float, short_end: bool, cloth: Color) -> void:
	var drift := 0.150 if s < 0.0 else 0.142
	var fall := 0.248 if s < 0.0 else 0.211
	var end := knot + (Vector3(s*0.061, -0.130, -0.055) if short_end else Vector3(-s*drift, -fall, -0.135))
	var c1 := knot + (Vector3(s*0.048, -0.030, -0.052) if short_end else Vector3(s*0.023, -0.121, -0.057))
	var c2 := knot + (Vector3(s*0.068, -0.079, -0.056) if short_end else Vector3(-s*0.035, -fall+0.021, -0.099))
	var previous := -1
	var threads: Array[Vector3] = []
	for i in 23:
		var t := float(i)/22.0
		var a := knot.bezier_interpolate(c1, c2, end, maxf(0.0, t-0.001))
		var z := knot.bezier_interpolate(c1, c2, end, minf(1.0, t+0.001))
		var tangent := (z-a).normalized()
		var across := tangent.cross(Vector3.BACK).normalized()
		across = across.rotated(tangent, s*(0.13+0.40*sin(PI*t)-0.34*t))
		var normal := tangent.cross(across).normalized()
		var width := (0.035 if short_end else 0.058)*(0.66+0.34*smoothstep(0.0,0.34,t)+0.08*t*t)
		var start := b.count
		for j in 12:
			var phi := TAU*float(j)/12.0
			var v := cos(phi)
			var notch := (0.054*(1.0-absf(v))+0.014*(1.0-v)+0.008*sin(v*14.0))*pow(t, 9.0)
			var q := knot.bezier_interpolate(c1, c2, end, clampf(t-notch,0.0,1.0))
			var fold := (0.005+0.005*sin(PI*t))*(1.0-v*v)+0.0019*sin(8.0*v+t*4.0)
			q += across*v*width + normal*(0.0024*sin(phi)+fold)
			b.vertex(q, Vector2(v, t), 5.0, cloth*(0.94+0.12*(1.0-absf(v))))
			if not short_end and i == 22 and j > 0 and j < 6:
				threads.append(q)
		if previous >= 0:
			for j in 12:
				var n := (j+1)%12
				b.quad(previous+j, previous+n, start+n, start+j)
		previous = start
	if not short_end:
		var tangent := (end-c2).normalized()
		var across := tangent.cross(Vector3.BACK).normalized().rotated(tangent, -s*0.21)
		var hem_normal := tangent.cross(across).normalized()
		for j in threads.size():
			var root := threads[j]
			var v := cos(TAU*float(j+1)/12.0)
			var tip := root+tangent*(0.010+0.005*cos(float(j)*2.1)) + across*(0.005*sin(float(j)))
			var mid := root.lerp(tip, 0.52)+hem_normal*0.002
			var a := b.vertex(root-across*0.0014, Vector2(v, 1.0), 5.0, cloth*1.10)
			b.vertex(root+across*0.0014, Vector2(v, 1.0), 5.0, cloth*1.10)
			b.vertex(mid-across*0.0008, Vector2(v, 1.0), 5.0, cloth*1.14)
			b.vertex(mid+across*0.0008, Vector2(v, 1.0), 5.0, cloth*1.14)
			b.vertex(tip, Vector2(v, 1.0), 5.0, cloth*1.19)
			b.quad(a, a+1, a+3, a+2)
			b.tri(a+2, a+3, a+4)

static func _wrap(b: Batch, side: int, cloth: Color) -> void:
	var s := _sign(side)
	var centre := 0.226 if side < 0 else 0.765
	var previous := -1
	# A rounded, overlapping woven band, seated against the actual root surface.
	for i in 69:
		var t := float(i)/68.0
		var u := centre + s*0.054*(t-1.0)
		var angle := PI + TAU*1.72*(t-1.0)
		var start := b.count
		for j in 8:
			var phi := TAU*float(j)/8.0
			var v := cos(phi)
			var at_u := u + v*(0.0200+0.0010*sin(PI*t))
			var f := _frame(side, at_u)
			var normal := (f.z*cos(angle)+f.y*sin(angle)).normalized()
			# Each turn sits on the previous one, with a rounded selvedge.
			var p := root_surface(side, at_u, angle) + normal*(0.0045+0.015*t+0.0028*sin(phi))
			b.vertex(p, Vector2(v, t), 8.0, cloth*(0.90+0.10*(1.0-absf(v))))
		if previous >= 0:
			for j in 8:
				var n := (j+1)%8
				b.quad(previous+j, previous+n, start+n, start+j)
		previous = start
	var f := _frame(side, centre)
	var fold_centre := root_surface(side, centre, PI)-f.z*0.030
	_binding_fold(b, fold_centre, f, cloth)
	var join := fold_centre-f.z*0.012
	_ribbon_tail(b, join, s, true, cloth)
	_ribbon_tail(b, join, s, false, cloth)

func _ground(x: float, z: float) -> float:
	if is_instance_valid(_rill) and _rill.has_method("surface_height"):
		return float(_rill.call("surface_height", Vector2(x, z)))
	return 0.0

func _fingers(b: Batch, side: int, bark: Color) -> void:
	for end in 2:
		# The outer bank has a larger fork instead of two short rootlets.
		if (side < 0 and end == 0) or (side > 0 and end == 1):
			continue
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

## A buttress follows the outside bank and forks into the soil. The fluted
## sweep is kept beyond the water clearance slab and has no collision.
static func _bough(b: Batch, points: Array[Vector3], first: float, last_radius: float,
		bark: Color, sides: int) -> void:
	var previous := -1
	var distance := 0.0
	var right := Vector3.ZERO
	for i in points.size():
		var t := float(i)/float(maxi(1, points.size()-1))
		if i > 0:
			distance += points[i].distance_to(points[i-1])
		var tangent := (points[mini(i+1, points.size()-1)]-points[maxi(0, i-1)]).normalized()
		# Carry the previous ring around a downward bend. Rebuilding it
		# from world up can twist the bark at a vertical tangent.
		right = right.slide(tangent)
		if right.length_squared() < .00001:
			right = tangent.cross(Vector3.UP)
			if right.length_squared() < .00001:
				right = tangent.cross(Vector3.RIGHT)
		right = right.normalized()
		var up := right.cross(tangent).normalized()
		var start := b.count
		for j in sides+1:
			var a := TAU*float(j)/float(sides)
			var r := lerpf(first, last_radius, pow(t, 0.72)) * \
				(1.0+0.12*cos(3.0*a+2.5*t)+0.05*cos(7.0*a-3.0*t))
			var p := points[i]+right*(r*cos(a))+up*(r*0.88*sin(a))
			b.vertex(p, Vector2(float(j)/float(sides), distance), 0.0, bark*(0.82+0.12*sin(a)))
		if previous >= 0:
			for j in sides:
				b.quad(previous+j, previous+j+1, start+j+1, start+j)
		previous = start

func _support(b: Batch, side: int, bark: Color) -> void:
	var s := _sign(side)
	var t := 0.24 if side < 0 else 0.76
	var f := _frame(side, t)
	var start := root_point(side,t)-f.z*.018
	var end := Vector3(s*1.92, _ground(s*1.92, -4.68)-0.081, -4.68)
	var c1 := root_surface(side,t,PI)+Vector3(s*0.075, -0.13, -0.090)
	var c2 := end+Vector3(-s*0.10, 0.24, 0.10)
	var pts: Array[Vector3] = []
	for i in 15:
		pts.append(start.bezier_interpolate(c1, c2, end, float(i)/14.0))
	_bough(b, pts, 0.090, 0.012, bark*0.92, 10)
	var fork := pts[8]
	var tip := Vector3(s*1.78, _ground(s*1.78, -4.93)-0.081, -4.93)
	var branch: Array[Vector3] = []
	for i in 9:
		branch.append(fork.bezier_interpolate(fork+Vector3(-s*0.035, -0.08, -0.06),
			tip+Vector3(s*0.03, 0.06, 0.08), tip, float(i)/8.0))
	_bough(b, branch, 0.045, 0.008, bark*0.88, 7)

## A wet fork as seen from the downstream pool. Both toes follow the
## dry inside lip below the shelf, easing from the standing wood to the
## soil. The bases of these small roots are wider than their buried ends.
func _heel_line(side: int) -> Array[Vector3]:
	var s := _sign(side)
	var t := .884 if side < 0 else .129
	# The top ring begins inside the standing wood. In the frog's lens
	# the last curve used to turn upward just before disappearing into
	# the slope. Carry it steeply through the moss into the earth.
	var start := root_point(side,t)-_frame(side,t).z*.021
	var tip := Vector3(s*.556,0.,-4.865 if side<0 else -4.817)
	tip.y = minf(-.052,_ground(tip.x,tip.z)-.09)
	var elbow := root_surface(side,t,PI) + Vector3(-s*.037,-.175,-.054)
	var bend := tip + Vector3(-s*.165,.204,.148)
	var line: Array[Vector3] = []
	for i in 13:
		line.append(start.bezier_interpolate(elbow,bend,tip,float(i)/12.))
	return line

func _heel(b: Batch,side: int,bark: Color) -> void:
	var s := _sign(side)
	var line := _heel_line(side)
	_bough(b,line,.103,.019,bark*.89,9)
	var fork := line[5]
	var end := Vector3(s*.20,0.,-4.73 if side<0 else -4.84)
	end.y = minf(-.049,_ground(end.x,end.z)-.082)
	var second: Array[Vector3] = []
	for i in 9:
		second.append(fork.bezier_interpolate(fork+Vector3(-s*.038,-.122,-.075),
			end+Vector3(s*.103,.042,.013),end,i/8.))
	_bough(b,second,.045,.010,bark*.83,7)

func _build_arch(side: int) -> ArrayMesh:
	var b := Batch.new()
	var bark := Color("c69161").srgb_to_linear()
	var cloth := Color("ef8a79").srgb_to_linear()
	_root(b, side, bark)
	_bark_plates(b, side, bark)
	_fingers(b, side, bark)
	_support(b, side, bark)
	_heel(b,side,bark)
	var rng := RandomNumberGenerator.new()
	rng.seed = 88413 if side < 0 else 31697
	_moss_strip(b, side)
	_moss_lobes(b, side)
	_moss_blossom(b, side, 2, false, true)
	_moss_blossom(b, side, 3, true, true)
	_moss_blossom(b, side, 4 if side < 0 else 1, false, true)
	_moss_blossom(b, side, 3 if side < 0 else 2, true, false)
	_fern(b, side)
	for t: float in [0.075, 0.925]:
		var f := _frame(side, t)
		var p := root_surface(side, t, PI*0.5) - f.y*0.006
		var d := Vector3(0.18*_sign(side), 1.0, 0.28)
		_primrose(b, p, d, 0.14+rng.randf()*0.045, t < 0.5)
		if t < 0.10:
			_primrose(b, p+f.z*0.045, Vector3(-0.2*_sign(side), 1.0, 0.30), 0.12, t > 0.5)
	# The little shelves occupy the opposite foot from the fern.
	var shelf_t := 0.875 if side < 0 else 0.105
	for j in 3:
		_shelf(b, side, shelf_t+float(j-1)*0.016, 0.041+0.008*float(j))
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

## Called once the race and the soil are in place. Bare arches are
## still useful to previews and the clearance checks.
func grow() -> void:
	if not _built or is_instance_valid(_nap):
		return
	_nap = FLEECE.new()
	_nap.name = "NewMoss"
	add_child(_nap)
	_nap.setup(self)
	_nap.set_season(_season)
	if _last_light.x>=.0:
		_nap.set_sky(_last_light.x,_last_light.y,_last_light.z)
	for side: int in [LEFT,RIGHT]:
		_nap.set_arch_visible(side,_parts[_index(side)].visible)

## Same sun, warm low light and breeze seen on the water.
func set_sky(sun: float,glow: float,air: float) -> void:
	if not _built or not Vector3(sun,glow,air).is_finite():
		return
	var light := Vector3(clampf(sun,.0,1.),clampf(glow,.0,1.),clampf(air,.0,1.))
	if _last_light.is_equal_approx(light):
		return
	_last_light = light
	_paint.set_shader_parameter(&"sky_light",light)
	if is_instance_valid(_nap):
		_nap.set_sky(light.x,light.y,light.z)

func set_season(season: int) -> void:
	_season = clampi(season, 0, 3)
	if is_instance_valid(_nap):
		_nap.set_season(_season)
	if _paint != null:
		_paint.set_shader_parameter(&"season", _season)

## A camera-only cutaway. Geometry has no collision or gameplay state.
func set_arch_visible(side: int, enabled: bool) -> void:
	if _built:
		_parts[_index(side)].visible = enabled
		if is_instance_valid(_nap):
			_nap.set_arch_visible(side,enabled)
