extends Node3D
## Two small bark landings and the banks shaped by the beetles. Coordinates
## match runnels.gd. The caller owns the water, gestures and all game state.

const PAINT := preload("res://features/hollow/glen/rain/landings.gdshader")
const RILL := preload("res://features/hollow/glen/rain/runnels.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const SHAPE := preload("res://features/hollow/glen/rain/shape.gd")
const LEFT := -1
const RIGHT := 1
const LIFT := 4.0 / 6.0
const RELEASE_START := 0.57
const HELD_Y := 0.23
const RAFT_X := 1.61
const RAFT_Z := -6.10
const RAFT_HALF := Vector2(0.215, 0.245)
const SOLE_HEIGHT := 0.018
const SHAPE_ALONG := 24
const SHAPE_ACROSS := 16

## One indexed surface, with UV2 identifying the material on each piece.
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
var _rill: Node3D
var _season := 0
var _time := 0.0
var _levels := [0.0, 0.0]
var _painted_levels := [-1.0, -1.0]
var _painted_growth := [-1.0, -1.0]
var _shapes := [0.0, 0.0]
var _poses: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _rafts: Array[Node3D] = []
var _ties: Array[MeshInstance3D] = []
var _shape_nodes: Array[MeshInstance3D] = []
var _shape_mats: Array[ShaderMaterial] = []
## The same top vertices used by the mesh, including the three buried toe rows.
var _shape_grids: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
var _shape_row_bounds: Array = [[], []]
var _paint: ShaderMaterial

static func _side(side: int) -> float:
	return -1.0 if side < 0 else 1.0

static func _index(side: int) -> int:
	return 0 if side < 0 else 1

static func _unit(x: float) -> float:
	return clampf(x, 0.0, 1.0) if is_finite(x) else 0.0

static func release(level: float) -> float:
	return smoothstep(RELEASE_START, LIFT, _unit(level))

static func held_centre(side: int) -> Vector3:
	return Vector3(_side(side) * RAFT_X, HELD_Y, RAFT_Z)

static func peg_mark(side: int, slot: int) -> Vector3:
	var z := -5.93 if clampi(slot, 0, 1) == 0 else -6.27
	return Vector3(_side(side) * 1.92, 0.405, z)

static func boat_turn(side: int, level: float) -> Vector3:
	var p := RILL.water_mark(side, level)
	p.x -= _side(side) * 0.08
	p.z = -6.23
	return p

## The bank material grows from this low anchor toward the water.
static func shape_anchor(side: int) -> Vector3:
	return Vector3(-0.50, -0.07, -7.23) if side < 0 else Vector3(1.58, -0.07, -7.23)

static func _shape_curve(side: int, t: float) -> Vector3:
	var u := _unit(t)
	if side < 0:
		return Vector3(-0.50, -0.07, -7.23).bezier_interpolate(Vector3(-0.48, 0.54, -6.92),
			Vector3(-0.61, 0.52, -6.53), Vector3(-0.61, 0.10, -6.24), u)
	return Vector3(1.58, -0.07, -7.23).bezier_interpolate(Vector3(1.58, 0.54, -6.93),
		Vector3(1.54, 0.53, -6.64), Vector3(1.50, 0.14, -6.40), u)

## The tip moves with the same deformation as the bank mesh.
static func shape_tip(side: int, progress: float) -> Vector3:
	return shape_anchor(side).lerp(_shape_curve(side, 1.0), _unit(progress))

## Shared construction for round wood, thread and stones. UVs are local to
## each piece, so grain stays attached when the landing turns.
static func _tube(b: Batch, points: Array[Vector3], radius: float, kind: float, tint: Color, sides := 6, pole := Vector3.UP) -> void:
	var last := -1
	var length := 0.0
	for i in points.size():
		var p := points[i]
		if i > 0:
			length += p.distance_to(points[i-1])
		var axis := (points[mini(i+1, points.size()-1)] - points[maxi(i-1, 0)]).normalized()
		var u := axis.cross(pole).normalized()
		if u.length_squared() < 0.01:
			u = axis.cross(Vector3.RIGHT).normalized()
		var v := axis.cross(u).normalized()
		var start := b.count
		for j in sides:
			var a := TAU * float(j) / float(sides)
			b.vertex(p + (u * cos(a) + v * sin(a)) * radius, Vector2(float(j) / sides, length), kind, tint)
		if last >= 0:
			for j in sides:
				var n := (j + 1) % sides
				b.quad(last+j, start+j, start+n, last+n)
		last = start

## Bark folds around the slightly chamfered sawn ends. Duplicate the seam
## for UV continuity and separate the cut face for its concentric grain.
static func _slat(b: Batch, x: float, length: float, phase: float, tint: Color) -> void:
	const SIDES := 14
	var last := -1
	var levels: Array[float] = [0.0,0.006,0.018,0.075,0.178,0.301,0.411,0.562,0.68,0.815,0.935,0.982,0.994,1.0]
	for i in levels.size():
		var t := levels[i]
		var z := (t-0.5)*length
		var cx := x+0.004*sin(t*PI*1.7+phase)
		var cy := 0.007*sin(t*PI)+0.002*sin(t*TAU+phase)
		var w := 0.0495*(0.85+0.15*pow(maxf(0.0,sin(PI*t)),0.51))
		var cut := 1.0-smoothstep(0.0,0.022,minf(t,1.0-t))
		var bevel := 1.0-0.158*cut*cut
		var start := b.count
		var outline: Array[Vector2] = []
		for j in SIDES+1:
			var a := TAU*float(j)/SIDES
			var fluted := 1.0+0.049*sin(4.0*a+phase+0.64*sin(6.7*t))+0.028*cos(6.0*a-3.1*t)
			var q := Vector2(cos(a)*w,sin(a)*0.036)*fluted*bevel
			var at := Vector3(cx+q.x,cy+q.y,z)
			var shade := (0.79+0.20*sin(a))*(0.99+0.065*cos(phase+3.0*a))
			b.vertex(at,Vector2(float(j)/SIDES+phase, z),0.25,tint*shade)
			if j < SIDES:
				outline.append(q)
		if last >= 0:
			for j in SIDES:
				b.quad(last+j,last+j+1,start+j+1,start+j)
		if i == 0 or i == levels.size()-1:
			var centre := b.vertex(Vector3(cx,cy,z),Vector2.ZERO,1.0,tint.lightened(0.22))
			var edge := b.count
			for q: Vector2 in outline:
				b.vertex(Vector3(cx+q.x,cy+q.y,z),q,1.0,tint.lightened(0.064))
			for j in SIDES:
				var n := (j+1)%SIDES
				if i == 0:
					b.tri(centre,edge+n,edge+j)
				else:
					b.tri(centre,edge+j,edge+n)
		last = start

static func _stump(b: Batch, tint: Color) -> void:
	var last := -1
	const SIDES := 22
	var centre := Vector3(0.0, 0.0, -0.035)
	for i in 5:
		var t := float(i) / 4.0
		var start := b.count
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var r := lerpf(0.087, 0.061, t) * (1.0 + 0.065 * sin(5.0*a+0.4))
			var p := centre + Vector3(cos(a)*r + 0.013*t, lerpf(0.023, 0.138, t), sin(a)*r*0.86)
			b.vertex(p, Vector2(float(j)/SIDES, t*0.115), 0.0, tint)
		if last >= 0:
			for j in SIDES:
				var n := (j + 1) % SIDES
				b.quad(last+j, last+n, start+n, start+j)
		last = start
	var cap_centre := centre + Vector3(0.013, 0.138, 0.0)
	var middle := b.vertex(cap_centre, Vector2.ZERO, 1.0, tint.lightened(0.20))
	var edge := b.count
	for j in SIDES:
		var a := TAU * float(j) / SIDES
		var q := Vector2(cos(a)*0.061, sin(a)*0.061*0.86) * (1.0 + 0.065*sin(5.0*a+0.4))
		b.vertex(cap_centre + Vector3(q.x, 0.0, q.y), q, 1.0, tint.lightened(0.20))
	for j in SIDES:
		b.tri(middle, edge+(j+1)%SIDES, edge+j)

static func _raft_mesh() -> ArrayMesh:
	var b := Batch.new()
	var bark := Color("af7440").srgb_to_linear()
	var rope := Color("dcb471").srgb_to_linear()
	for i in 4:
		_slat(b, (float(i)-1.5)*0.098, 0.47 + 0.017*sin(float(i)*2.3), float(i)*1.7,
			bark.lerp(Color("bc8552").srgb_to_linear(), float(i)*0.10))
	for z: float in [-0.155, 0.155]:
		var bar: Array[Vector3] = []
		for j in 7:
			var t := float(j) / 6.0
			bar.append(Vector3(lerpf(-0.194, 0.194, t), -0.037 - 0.008*sin(PI*t), z))
		_tube(b, bar, 0.019, 0.0, bark.darkened(0.12), 7)
		# The cord passes under the crossbar. Along the upper
		# face it touches the rounded shoulders of all four sticks.
		var wrap: Array[Vector3] = []
		for j in 49:
			var a := TAU*float(j)/48.0
			var dir := Vector2(cos(a),sin(a))
			var x := 0.202*signf(dir.x)*pow(absf(dir.x),0.59)
			var h := 0.046 if dir.y>0.0 else 0.064
			var y := h*signf(dir.y)*pow(absf(dir.y),0.78)
			y += 0.002*sin(PI*x/0.052)*maxf(dir.y,0.0)
			wrap.append(Vector3(x,y,z+0.003*sin(2.0*a)))
		_tube(b, wrap, 0.0078, 3.0, rope, 8, Vector3.BACK)
		for i in 2:
			var twist: Array[Vector3] = []
			var cx := -0.146 if z>0.0 else 0.147
			for j in 14:
				var theta := TAU*float(j)/13.0
				twist.append(Vector3(cx+0.006*(float(i)-0.5)+theta*0.0011,
					0.037+0.011*cos(theta),z+0.012*sin(theta)))
			_tube(b,twist,0.0043,3.0,rope.lightened(0.08),6,Vector3.RIGHT)
	_stump(b, bark)
	return b.finish()

func _ground(p: Vector2) -> float:
	if is_instance_valid(_rill) and _rill.has_method("surface_height"):
		return float(_rill.call("surface_height", p))
	return 0.10

## Match the soil's support, including the floor outside the carved bark.
func _support(p: Vector2) -> float:
	var floor_y := MAP.turf_height(SHAPE.PLACE + p) - SHAPE.ORIGIN.y
	return maxf(floor_y, _ground(p))

static func _disc(b: Batch, at: Vector3, rx: float, rz: float, kind: float, tint: Color) -> void:
	var middle := b.vertex(at, Vector2.ZERO, kind, tint)
	var start := b.count
	for j in 12:
		var a := TAU * float(j) / 12.0
		var q := Vector2(cos(a)*rx, sin(a)*rz)
		b.vertex(at + Vector3(q.x, 0.0, q.y), q, kind, tint)
	for j in 12:
		b.tri(middle, start+(j+1)%12, start+j)

func _peg_mesh() -> ArrayMesh:
	var b := Batch.new()
	var wood := Color("895b36").srgb_to_linear()
	var thread := Color("c38863").srgb_to_linear()
	for side: int in [LEFT, RIGHT]:
		for j in 2:
			var mark := peg_mark(side, j)
			var base := _ground(Vector2(mark.x, mark.z)) - 0.045
			var top := maxf(0.445, base + 0.10)
			var pole: Array[Vector3] = []
			for k in 5:
				var t := float(k) / 4.0
				pole.append(Vector3(mark.x + 0.012*sin(PI*t), lerpf(base, top, t), mark.z + 0.009*t))
			_tube(b, pole, 0.022, 0.0, wood, 8)
			_disc(b, pole[-1] + Vector3.UP * 0.001, 0.021, 0.021, 1.0, wood.lightened(0.16))
			var wrap: Array[Vector3] = []
			for k in 21:
				var t := float(k) / 20.0
				var a := TAU * 1.7 * t
				wrap.append(Vector3(mark.x + cos(a)*0.027, 0.392 + 0.021*t, mark.z + sin(a)*0.027 + 0.006))
			_tube(b, wrap, 0.0055, 3.0, thread, 5)
	return b.finish()

static func _tie_mesh() -> ArrayMesh:
	var b := Batch.new()
	var pts: Array[Vector3] = []
	for i in 9:
		var t := float(i) / 8.0
		pts.append(Vector3(0.0, 0.020*sin(PI*t), t))
	_tube(b, pts, 0.006, 3.0, Color("c68760").srgb_to_linear(), 5)
	return b.finish()

static func _shape_width(side: int, t: float) -> float:
	var belly := pow(maxf(0.0, sin(PI*_unit(t))), 0.52)
	return (0.17 if side < 0 else 0.12) * (0.30 + 0.70*belly)

static func _shape_cross(side: int, t: float) -> Vector3:
	var a := _shape_curve(side, maxf(0.0, t-0.001))
	var b := _shape_curve(side, minf(1.0, t+0.001))
	return Vector3(-(b.z-a.z), 0.0, b.x-a.x).normalized()

static func _shape_top(side: int, t: float, u: float) -> Vector3:
	var p := _shape_curve(side, t) + _shape_cross(side, t) * _shape_width(side, t) * u
	p.y -= 0.044 * u * u
	return p

## A nearly even fall with rounded ends avoids the steep middle of smoothstep.
static func _shoulder_roll(u: float) -> float:
	var x := clampf((absf(u)-0.06)/0.94, 0.0, 1.0)
	const EASE := 0.12
	if x < EASE:
		return x*x/(2.0*EASE*(1.0-EASE))
	if x > 1.0-EASE:
		return 1.0-(1.0-x)*(1.0-x)/(2.0*EASE*(1.0-EASE))
	return (x-EASE*0.5)/(1.0-EASE)

## The crown is shared with the wet trace and the beetles. The shoulders spread
## into the free space on the landward half, then roll into the actual ground.
## They narrow again before the boat and landing, and beside the soil nests.
func shape_surface(side: int, t: float, u: float) -> Vector3:
	var along := _unit(t)
	var across := clampf(u, -1.0, 1.0)
	var p := _shape_top(side, along, across)
	var spread := 0.16 if side < 0 else 0.095
	if across < 0.0:
		spread = 0.0 if side < 0 else 0.028
	spread *= pow(maxf(0.0, sin(PI*along)), 0.8) * (1.0-smoothstep(0.52, 0.69, along))
	# The loose soil fans out onto the shore below the crest. The inner apron
	# stays narrower, and both disappear before the boat and landing approach.
	var outer := (side < 0 and across > 0.0) or (side > 0 and across < 0.0)
	var apron := 0.27 if outer else 0.12
	apron *= pow(maxf(0.0, sin(PI*along)), 0.72) * (1.0-smoothstep(0.43, 0.71, along))
	spread += apron
	var offset := signf(across)*spread*smoothstep(0.18, 1.0, absf(across))
	p += _shape_cross(side, along)*offset
	p.y += 0.006*sin(along*19.0+across*4.0)*sin(PI*along)*(1.0-across*across)
	# Settle the high, landward part of the bank toward its actual support.
	# The wet tip and the buried anchor retain their original coordinates.
	var ground := _support(Vector2(p.x, p.z))
	var rise := p.y-ground
	var settle := smoothstep(0.065, 0.135, rise) * (1.0-smoothstep(0.72, 0.98, along))
	p.y -= 0.54 * maxf(0.0, rise-0.065) * settle
	var roll := _shoulder_roll(across)
	if roll > 0.0:
		p.y = lerpf(p.y, ground-0.018, roll)
	return p

## Sample the actual triangles of the rendered crown. Wet marks and feet use
## this rather than the analytic curve, especially on the steep rolled edge.
func _shape_vertex(side: int, row: int, col: int) -> Vector3:
	var grid := _shape_grids[_index(side)]
	if not grid.is_empty():
		return grid[(row+3)*(SHAPE_ACROSS+1)+col]
	return shape_surface(side, float(row)/float(SHAPE_ALONG),
		2.0*float(col)/float(SHAPE_ACROSS)-1.0)

func shape_sample(side: int, t: float, u: float) -> Vector3:
	var a := _unit(t)*float(SHAPE_ALONG)
	var b := (clampf(u, -1.0, 1.0)+1.0)*0.5*float(SHAPE_ACROSS)
	var i := mini(floori(a), SHAPE_ALONG-1)
	var j := mini(floori(b), SHAPE_ACROSS-1)
	var v := a-float(i)
	var w := b-float(j)
	var top_left := _shape_vertex(side, i, j)
	var top_right := _shape_vertex(side, i, j+1)
	var bottom_left := _shape_vertex(side, i+1, j)
	var bottom_right := _shape_vertex(side, i+1, j+1)
	if v+w <= 1.0:
		return top_left*(1.0-v-w) + top_right*w + bottom_left*v
	return bottom_right*(v+w-1.0) + top_right*(1.0-v) + bottom_left*(1.0-w)

## The ends roll back below the ground instead of closing with a flat wall.
## Only the small toe extends past the original tip, away from the crown.
func shape_end(side: int, end: int, u: float, amount: float) -> Vector3:
	var t := 0.0 if end <= 0 else 1.0
	var p := shape_surface(side, t, u)
	var a := _shape_curve(side, 0.0 if t == 0.0 else 0.999)
	var c := _shape_curve(side, 0.001 if t == 0.0 else 1.0)
	var outward := Vector2(c.x-a.x, c.z-a.z).normalized() * (-1.0 if t == 0.0 else 1.0)
	var f := _unit(amount)
	var toe_length := 0.045 if t == 0.0 else 0.015
	var q := Vector2(p.x, p.z) + outward * (toe_length * f)
	p.x = q.x
	p.z = q.y
	p.y = lerpf(p.y, _support(q)-0.018, smoothstep(0.0, 1.0, f))
	return p

## Cache the rendered top, including both buried toes, for exact contact during
## growth. The shader moves each vertex from the same anchor by `growth`.
func _cache_shape(side: int) -> void:
	var grid := PackedVector3Array()
	for row in SHAPE_ALONG+7:
		for j in SHAPE_ACROSS+1:
			var u := 2.0*float(j)/float(SHAPE_ACROSS)-1.0
			if row < 3:
				grid.append(shape_end(side, 0, u, float(3-row)/3.0))
			elif row <= 3+SHAPE_ALONG:
				grid.append(shape_surface(side, float(row-3)/float(SHAPE_ALONG), u))
			else:
				grid.append(shape_end(side, 1, u, float(row-3-SHAPE_ALONG)/3.0))
	var bounds: Array[Rect2] = []
	for row in SHAPE_ALONG+6:
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for r in range(row, row+2):
			for j in SHAPE_ACROSS+1:
				var p := grid[r*(SHAPE_ACROSS+1)+j]
				var q := Vector2(p.x, p.z)
				lo = lo.min(q)
				hi = hi.max(q)
		bounds.append(Rect2(lo, hi-lo))
	_shape_grids[_index(side)] = grid
	_shape_row_bounds[_index(side)] = bounds

## Height on one triangle projected onto the ground, or -INF outside it.
static func _triangle_height(p: Vector2, a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab := Vector2(b.x-a.x, b.z-a.z)
	var ac := Vector2(c.x-a.x, c.z-a.z)
	var q := p-Vector2(a.x, a.z)
	var det := ab.cross(ac)
	if absf(det) < 0.0000000001:
		return -INF
	var v := q.cross(ac)/det
	var w := ab.cross(q)/det
	if v < -0.00001 or w < -0.00001 or v+w > 1.00001:
		return -INF
	return a.y+v*(b.y-a.y)+w*(c.y-a.y)

## Query the visible bank at a route-local foot position, after any lateral
## adjustment. A lerp of the rest-pose height is not enough on the rolled edge.
func helper_floor(side: int, p: Vector2, progress: float) -> float:
	var ground := _support(p)
	var g := _unit(progress)
	var grid := _shape_grids[_index(side)]
	if g <= 0.00001 or grid.is_empty():
		return ground
	var anchor := shape_anchor(side)
	var origin := Vector2(anchor.x, anchor.z)
	var rest := origin+(p-origin)/g
	var bounds: Array = _shape_row_bounds[_index(side)]
	var top := -INF
	for row in bounds.size():
		var rect: Rect2 = bounds[row]
		if rest.x < rect.position.x-0.00001 or rest.x > rect.end.x+0.00001 \
			or rest.y < rect.position.y-0.00001 or rest.y > rect.end.y+0.00001:
			continue
		for j in SHAPE_ACROSS:
			var k := row*(SHAPE_ACROSS+1)+j
			var a := grid[k]
			var b := grid[k+1]
			var c := grid[k+SHAPE_ACROSS+1]
			var d := grid[k+SHAPE_ACROSS+2]
			top = maxf(top, maxf(_triangle_height(rest, a, b, c), _triangle_height(rest, c, b, d)))
	if is_finite(top):
		return maxf(ground, lerpf(anchor.y, top, g))
	return ground

static func _pebble(b: Batch, at: Vector3, size: Vector3, tint: Color, phase: float, kind := 4.0) -> void:
	var last := -1
	for i in 5:
		var phi := 0.005 + (PI-0.010) * float(i) / 4.0
		var start := b.count
		for j in 8:
			var a := TAU * float(j) / 8.0
			var wobble := 1.0 + 0.09*sin(3.0*a + phase + phi)
			var p := at + Vector3(cos(a)*sin(phi)*size.x*wobble, cos(phi)*size.y,
				sin(a)*sin(phi)*size.z*wobble)
			b.vertex(p, Vector2(p.x-at.x, p.z-at.z), kind, tint.darkened(0.14*float(i)/4.0))
		if last >= 0:
			for j in 8:
				var n := (j+1)%8
				b.quad(last+j, last+n, start+n, start+j)
		last = start

static func _shoot(b: Batch, at: Vector3, phase: float, tint: Color) -> void:
	for j in 3:
		var a := phase + float(j)*2.39996
		var d := Vector3(cos(a), 0.0, sin(a))
		var w := Vector3.UP.cross(d) * 0.0028
		var root := at + d*0.002
		var mid := root + d*0.004 + Vector3.UP*0.010
		var tip := root + d*0.009 + Vector3.UP*(0.017+0.004*sin(a))
		var id := b.vertex(root-w, Vector2.ZERO, 2.0, tint.darkened(0.28))
		b.vertex(root+w, Vector2.ZERO, 2.0, tint.darkened(0.28))
		b.vertex(mid+w*0.5, Vector2.ZERO, 2.0, tint)
		b.vertex(mid-w*0.5, Vector2.ZERO, 2.0, tint)
		b.vertex(tip, Vector2.ZERO, 2.0, tint.lightened(0.08))
		b.quad(id, id+1, id+2, id+3)
		b.tri(id+3, id+2, id+4)

## Adjacent rows share vertices so the shoulders and toes shade continuously.
func _shape_row(b: Batch, side: int, t: float, end: int, amount: float,
		kind: float, main: Color, previous: int) -> int:
	var start := b.count
	var row := 3+roundi(t*float(SHAPE_ALONG))
	if end == 0:
		row = 3-roundi(amount*3.0)
	elif end == 1:
		row = 3+SHAPE_ALONG+roundi(amount*3.0)
	var grid := _shape_grids[_index(side)]
	var light := Color("d1b17e").srgb_to_linear() if side < 0 else Color("a7aa59").srgb_to_linear()
	var earth := Color("91704c").srgb_to_linear() if side < 0 else Color("72763d").srgb_to_linear()
	for j in SHAPE_ACROSS+1:
		var u := 2.0*float(j)/float(SHAPE_ACROSS)-1.0
		var p := grid[row*(SHAPE_ACROSS+1)+j]
		var grain := 0.5+0.5*sin(23.0*t+5.0*u)*sin(13.0*t-7.0*u)
		var tint := main.lerp(light, 0.10+0.22*grain)
		tint = tint.lerp(earth, 0.36*smoothstep(0.48, 1.0, absf(u)))
		b.vertex(p, Vector2(u, t), kind, tint)
	if previous >= 0:
		for j in SHAPE_ACROSS:
			b.quad(previous+j, previous+j+1, start+j+1, start+j)
	return start

## The bank grows from its landward anchor. All sand, moss and stones share
## the same reversible shader deformation.
func _shape_mesh(side: int) -> ArrayMesh:
	_cache_shape(side)
	var b := Batch.new()
	var last := -1
	var sand := Color("ba9463").srgb_to_linear()
	var moss := Color("87963d").srgb_to_linear()
	var main := sand if side < 0 else moss
	var kind := 4.0 if side < 0 else 2.0
	# The buried rows turn into the original crown at both ends.
	for j in range(3, 0, -1):
		last = _shape_row(b, side, 0.0, 0, float(j)/3.0, kind, main, last)
	for i in SHAPE_ALONG+1:
		last = _shape_row(b, side, float(i)/float(SHAPE_ALONG), -1, 0.0, kind, main, last)
	for j in range(1, 4):
		last = _shape_row(b, side, 1.0, 1, float(j)/3.0, kind, main, last)
	# Continue the buried edge into the soil. During the short growth motion
	# this narrow skirt also closes any gap over an uneven patch of bark.
	for edge: float in [-1.0, 1.0]:
		var prev_edge := -1
		for i in SHAPE_ALONG+1:
			var t := float(i)/float(SHAPE_ALONG)
			var p := shape_surface(side, t, edge)
			var top := b.vertex(p, Vector2(edge, t), kind, main.darkened(0.20))
			b.vertex(p-Vector3.UP*0.10, Vector2(edge, t), kind, main.darkened(0.30))
			if prev_edge >= 0:
				if edge < 0.0:
					b.quad(prev_edge, prev_edge+1, top+1, top)
				else:
					b.quad(prev_edge+1, prev_edge, top, top+1)
			prev_edge = top
	if side > 0:
		# A soft, slightly wandering damp vein on the mossy crown.
		var vein := Color("6d9e72").srgb_to_linear()
		var prev := -1
		for i in range(2, 23):
			var t := float(i)/24.0
			var u := 0.045*sin(t*9.0)
			var w := 0.055*(0.45+0.55*sin(PI*t))
			var first := b.count
			for v: float in [u-w, u+w]:
				b.vertex(shape_sample(side, t, v)+Vector3.UP*0.004, Vector2.ZERO, 5.0, vein)
			if prev >= 0:
				b.quad(prev, prev+1, first+1, first)
			prev = first
	var rng := RandomNumberGenerator.new()
	rng.seed = 48231 if side < 0 else 68913
	# Small, partly buried groups keep the shoulder from reading as a row of studs.
	for group in 5:
		var centre := 0.10 + 0.18*float(group) + rng.randf_range(-0.025, 0.025)
		var sign_value := -1.0 if group%2 == 0 else 1.0
		for j in 2:
			var t := clampf(centre + float(j)*0.018, 0.0, 1.0)
			var u := sign_value*rng.randf_range(0.58, 0.78)
			var at := shape_sample(side, t, u)-Vector3.UP*0.003
			if side < 0 or group%3 == 0:
				var col := Color("927e65").srgb_to_linear().lerp(Color("c6a67e").srgb_to_linear(), rng.randf())
				_pebble(b, at, Vector3(0.014, 0.009, 0.018)*rng.randf_range(0.65, 1.10), col, t*13.0)
		if side > 0 and group%3 != 0:
			var at := shape_sample(side, centre, sign_value*0.58)
			_pebble(b, at-Vector3.UP*0.005, Vector3(0.022, 0.013, 0.028), moss, centre*13.0, 2.0)
			for j in 3:
				_shoot(b, at+Vector3.UP*0.006, centre*19.0+j*2.4, moss.lightened(0.06*j))
	return b.finish()

func _mesh(parent: Node3D, mesh: Mesh, mat: Material, label: String, shadow := true) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = mesh
	item.material_override = mat
	if not shadow:
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item

func _material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = PAINT
	mat.set_shader_parameter(&"season", _season)
	return mat

## Call after the runnels have been set up. Both nodes use the same local
## origin. Passing the rill seats the pegs and bank edges on its actual mesh.
func setup(rill: Node3D = null) -> void:
	if _built:
		return
	_built = true
	_rill = rill
	_paint = _material()
	_mesh(self, _peg_mesh(), _paint, "ShorePegs")
	var raft_mesh := _raft_mesh()
	var tie_mesh := _tie_mesh()
	for i in 2:
		var side := LEFT if i == 0 else RIGHT
		var raft := Node3D.new()
		raft.name = "QuietLanding" if i == 0 else "SwiftLanding"
		add_child(raft)
		_rafts.append(raft)
		_mesh(raft, raft_mesh, _paint, "BarkAndStump")
		for j in 2:
			_ties.append(_mesh(self, tie_mesh, _paint, "Pegtether%d%d" % [i, j], false))
		var mat := _material()
		mat.set_shader_parameter(&"shaping", true)
		mat.set_shader_parameter(&"anchor", shape_anchor(side))
		_shape_mats.append(mat)
		_shape_nodes.append(_mesh(self, _shape_mesh(side), mat, "SandBeach" if i == 0 else "NurseryWick"))
	_update()

func set_season(season: int) -> void:
	_season = clampi(season, 0, 3)
	if _paint != null:
		_paint.set_shader_parameter(&"season", _season)
	for mat: ShaderMaterial in _shape_mats:
		mat.set_shader_parameter(&"season", _season)

## Levels match runnels.water_mark(). Shape is independent for each bank.
func present(left_level: float, right_level: float, left_shape: float, right_shape: float) -> void:
	_levels = [_unit(left_level), _unit(right_level)]
	_shapes = [_unit(left_shape), _unit(right_shape)]
	if _built:
		_update()

## The water state is supplied by present(). Only the free rafts drift.
func advance(delta: float, hour := 12.0) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	var day := fposmod(hour, 24.0) if is_finite(hour) else 12.0
	_time += minf(delta, 0.5) * (1.0 + 0.04*cos(day*TAU/24.0))
	if _built:
		_update()

static func _raft_pose(side: int, level: float, time: float) -> Transform3D:
	var d := _side(side)
	var r := release(level)
	var held := held_centre(side)
	var water := RILL.water_mark(side, level).y
	var tremor := smoothstep(RELEASE_START, 0.65, _unit(level)) * (1.0-r)
	var phase := time*1.65 + d*1.8
	held.y = lerpf(HELD_Y, water + 0.012 + 0.005*sin(phase), r) + 0.012*sin(PI*r)
	held.x += d * 0.009 * r * sin(phase*0.71)
	held.z += 0.013 * r * cos(phase*0.83)
	var yaw := d * r * (0.15 + 0.055*sin(phase*0.59))
	var pitch := r * 0.012*cos(phase*0.91)
	var roll := d * (0.022*tremor*sin(phase*2.1) + r*0.015*sin(phase))
	return Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll), held)

func _update() -> void:
	for i in 2:
		var side := LEFT if i == 0 else RIGHT
		var level := float(_levels[i])
		var pose := _raft_pose(side, level, _time)
		_poses[i] = pose
		_rafts[i].transform = pose
		var r := release(level)
		for j in 2:
			var tie := _ties[i*2+j]
			var z := 0.155 if j == 0 else -0.155
			var deck := pose * Vector3(_side(side)*0.185, 0.018, z)
			var peg := peg_mark(side, j)
			var end := peg.lerp(deck + Vector3.UP*0.012, smoothstep(0.08, 0.92, r))
			end.y += 0.078*sin(PI*r)
			var d := end-deck
			var length := d.length()
			tie.visible = r < 0.985 and length > 0.001
			if length > 0.001:
				var zaxis := d/length
				var xaxis := Vector3.UP.cross(zaxis).normalized()
				if xaxis.length_squared() < 0.01:
					xaxis = Vector3.RIGHT
				var yaxis := zaxis.cross(xaxis).normalized()
				tie.transform = Transform3D(Basis(xaxis, yaxis, zaxis).scaled_local(Vector3(1, 1, length)), deck)
		if _painted_levels[i] != level:
			_painted_levels[i] = level
			_shape_mats[i].set_shader_parameter(&"tide", RILL.water_mark(side, level).y)
		if _painted_growth[i] != _shapes[i]:
			_painted_growth[i] = _shapes[i]
			_shape_mats[i].set_shader_parameter(&"growth", _shapes[i])
			_shape_nodes[i].visible = float(_shapes[i]) > 0.001

func landing_pose(side: int) -> Transform3D:
	return _poses[_index(side)]

## The approach lies in the water, the step on the inner edge of the deck,
## and the stump on the cut top. These follow the floating frame exactly.
func frog_approach(side: int) -> Vector3:
	var p := landing_pose(side) * Vector3(-_side(side)*0.34, 0.0, 0.02)
	p.y = RILL.water_mark(side, float(_levels[_index(side)])).y
	return p

func frog_step(side: int) -> Vector3:
	return landing_pose(side) * Vector3(-_side(side)*0.155, 0.050, 0.025)

func frog_stump(side: int) -> Vector3:
	return landing_pose(side) * Vector3(0.013, 0.140, -0.035)

## Beetles approach opposite edges of the growing bank. Their marks stay on
## the sampled bark or on the visible top of the shaped material.
func helper_pose(side: int, slot: int, progress: float) -> Transform3D:
	var g := _unit(progress)
	# Both helpers work on the same landward shoulder, with room between
	# them. Neither has to stand behind the crest to reach the bank.
	var t := 0.27 if clampi(slot, 0, 1) == 0 else 0.59
	var u := (0.50 if clampi(slot, 0, 1) == 0 else 0.43) * (1.0 if side < 0 else -1.0)
	var full := shape_sample(side, t, u)
	var p := shape_anchor(side).lerp(full, g)
	p.y = helper_floor(side, Vector2(p.x, p.z), g) + SOLE_HEIGHT
	var aim := shape_tip(side, g) - p
	aim.y = 0.0
	if aim.length_squared() < 0.00001:
		aim = Vector3.BACK
	return Transform3D(Basis.looking_at(aim.normalized(), Vector3.UP), p)
