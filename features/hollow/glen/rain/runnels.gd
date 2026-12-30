extends Node3D
## A fallen piece of bark carries rain around a turning stone into two pools.
## All marks are local to the floor of the hollow. State and timing belong to
## the caller. There is no collision, input or processing in this scene.

const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const PROFILE := preload("res://features/hollow/glen/rain/shape.gd")
const BARK := preload("res://features/hollow/glen/rain/runnels_bark.gdshader")
const STONE := preload("res://features/hollow/glen/rain/runnels_stone.gdshader")
const WATER := preload("res://features/hollow/glen/rain/runnels_water.gdshader")

const LEFT := -1
const RIGHT := 1
const MAX_ANGLE := 0.95993109 # 55 degrees around +Y
const STONE_CENTRE := Vector3(0.0, 0.39, -1.98)
const WICK_BASIN := Vector3(-0.57, 0.45, -1.98)
const POOL_X := 1.13
const POOL_Z := -5.75
const POOL_RADIUS := Vector2(0.83, 1.12)
const POOL_CREST := 1.015
const POOL_WATER_EDGE := 0.995
const LEVEL_LOW := 0.13
const LEVEL_HIGH := 0.28
const OUTSIDE := -0.05
const FLOOR_BOX := AABB(Vector3(-2.15, -0.05, -7.4), Vector3(4.30, 0.91, 7.4))
const SAMPLES := 28

var _built := false
var _season := 0
var _angle := 0.0
var _stone: MeshInstance3D
var _source: MeshInstance3D
var _channels: Array[MeshInstance3D] = []
var _pools: Array[MeshInstance3D] = []
var _sun_at := Vector3(-1,-1,-1)
var _tide := Vector2(-1,-1)
var _water_mats: Array[ShaderMaterial] = []
var _pool_mats: Array[ShaderMaterial] = []
var _bark_mat: ShaderMaterial
var _stone_mat: ShaderMaterial
var _paths: Array[PackedVector3Array] = []

static func _side(side: int) -> float:
	return -1.0 if side < 0 else 1.0

static func _unit(value: float) -> float:
	return clampf(value, 0.0, 1.0) if is_finite(value) else 0.0

static func _bezier(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	return a.bezier_interpolate(b, c, d, t)

## Cubic Hermite interpolation for a smooth fall through the hidden fork.
static func _hermite(a: float, b: float, da: float, db: float, t: float) -> float:
	var t2 := t*t
	var t3 := t2*t
	return (2.0*t3-3.0*t2+1.0)*a + (t3-2.0*t2+t)*da + (-2.0*t3+3.0*t2)*b + (t3-t2)*db

## The source and the first 18% of each branch share a tangent. The public
## centreline and all boat frames retain their original heights from t=0.18.
static func _grade_source(t: float) -> float:
	return _hermite(0.74, 0.47, -0.36, -0.060, _unit(t))

static func _grade_fork(t: float) -> float:
	const JOIN := 0.18
	var u := _unit(t)
	if u >= JOIN:
		return channel_point(LEFT, u).y
	var f := JOIN/0.56
	var end_y := lerpf(0.47, 0.28, smoothstep(0.0, 1.0, f))
	var end_slope := (0.28-0.47)*6.0*f*(1.0-f)/0.56
	# The source drops 0.060 m over its final 0.55 m of run. The first
	# channel segment covers 1.88 m over 0.56 units of progress.
	var start_slope := (-0.060/0.55)*(1.88/0.56)
	return _hermite(0.47, end_y, start_slope*JOIN, end_slope*JOIN, u/JOIN)

## Nominal water centreline, from the split stone to the pool inlet. The clear
## width is at least 0.46 m from t=0.18. Use channel_surface for a live level.
static func channel_point(side: int, t: float) -> Vector3:
	var d := _side(side)
	var u := _unit(t)
	var split := 0.56
	if u <= split:
		var f := u / split
		var p := _bezier(Vector3(d * 0.13, 0.0, -1.72), Vector3(d * 0.80, 0.0, -2.346667),
			Vector3(d * 0.87, 0.0, -2.973333), Vector3(d * 1.05, 0.0, -3.60), f)
		p.y = lerpf(0.47, 0.28, smoothstep(0.0, 1.0, f))
		return p
	var f := (u - split) / (1.0 - split)
	var p := _bezier(Vector3(d * 1.05, 0.0, -3.60), Vector3(d * 1.16, 0.0, -4.106667),
		Vector3(d * 1.13, 0.0, -4.613333), Vector3(d * POOL_X, 0.0, -5.12), f)
	p.y = lerpf(0.28, 0.205, smoothstep(0.0, 1.0, f))
	return p

static func source_point(t: float) -> Vector3:
	var u := _unit(t)
	return Vector3(0.0, _grade_source(u), lerpf(-1.17, -1.72, u))

static func half_width(t: float) -> float:
	return lerpf(0.125, 0.23, smoothstep(0.0, 0.18, _unit(t)))

static func water_mark(side: int, level: float) -> Vector3:
	return Vector3(_side(side) * POOL_X, lerpf(LEVEL_LOW, LEVEL_HIGH, _unit(level)), POOL_Z)

static func pool_landing(side: int, level: float) -> Vector3:
	var p := water_mark(side, level)
	p.z = -5.02
	return p

static func pool_exit(side: int, level: float) -> Vector3:
	var p := water_mark(side, level)
	p.z = -6.45
	return p

## Matches the water shader's small submerged overlap at the pool inlet.
static func channel_surface(side: int, t: float, level: float) -> Vector3:
	var p := channel_point(side, t)
	p.y = _grade_fork(t)
	var y := water_mark(side, level).y - 0.012
	p.y = lerpf(p.y, y, smoothstep(0.76, 1.0, _unit(t)))
	return p

static func channel_pose(side: int, t: float, level: float) -> Transform3D:
	var u := _unit(t)
	var p := channel_surface(side, u, level)
	var a := channel_surface(side, maxf(0.0, u - 0.001), level)
	var b := channel_surface(side, minf(1.0, u + 0.001), level)
	var direction := b - a
	return Transform3D(Basis.looking_at(direction.normalized(), Vector3.UP), p)

static func bounds() -> AABB:
	return FLOOR_BOX

func _path(side: int) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in SAMPLES + 1:
		var t := float(i) / SAMPLES
		var p := source_point(t) if side == 0 else channel_point(side, t)
		p.y = _grade_source(t) if side == 0 else _grade_fork(t)
		points.append(p)
	return points

## Closest centreline sample, in XZ. The returned values are distance, water
## height, half width and progress. This is used only while building the mesh.
static func _nearest(p: Vector2, line: PackedVector3Array, source: bool) -> Vector4:
	var last := line.size()-1
	# The inlet is straight in XZ. Its height samples still follow the grade.
	if source:
		var f := clampf((p.y-line[0].z)/(line[last].z-line[0].z), 0.0, 1.0)*last
		var source_i := mini(floori(f), last-1)
		var source_u := f-float(source_i)
		var z := lerpf(line[source_i].z, line[source_i+1].z, source_u)
		var source_t := f/last
		return Vector4(Vector2(p.x,p.y-z).length(), lerpf(line[source_i].y,line[source_i+1].y,source_u),
			lerpf(0.26,0.125,smoothstep(0.0,1.0,source_t)), source_t)
	# Both branches are monotone in Z. Start at the nearest Z interval, then
	# visit only intervals whose Z distance could improve the exact XZ hit.
	var lo := 0
	var hi := last
	while hi-lo > 1:
		var mid := (lo+hi) >> 1
		if line[mid].z > p.y:
			lo = mid
		else:
			hi = mid
	var left := lo
	var right := lo+1
	var best := INF
	var best_i := lo
	var best_u := 0.0
	while left >= 0 or right < last:
		var dl := INF if left < 0 else maxf(0.0, maxf(line[left+1].z-p.y, p.y-line[left].z))
		var dr := INF if right >= last else maxf(0.0, maxf(line[right+1].z-p.y, p.y-line[right].z))
		if minf(dl,dr)*minf(dl,dr) > best:
			break
		var i := left if dl <= dr else right
		if dl <= dr:
			left -= 1
		else:
			right += 1
		var a := line[i]
		var b := line[i+1]
		var ax := Vector2(a.x,a.z)
		var delta := Vector2(b.x-a.x,b.z-a.z)
		var u := clampf((p-ax).dot(delta)/maxf(0.000001,delta.length_squared()),0.0,1.0)
		var dist := p.distance_squared_to(ax+delta*u)
		if dist < best or (dist == best and i < best_i):
			best = dist
			best_i = i
			best_u = u
	var t := (float(best_i)+best_u)/float(last)
	return Vector4(sqrt(best),lerpf(line[best_i].y,line[best_i+1].y,best_u),half_width(t),t)

static func _channel_bank(hit: Vector4, p: Vector2, source: bool) -> float:
	var d := hit.x
	var w := hit.z
	var inlet := 0.0 if source else smoothstep(0.76, 1.0, hit.w)
	var floor_y := lerpf(hit.y - 0.058, 0.073, inlet)
	var ridge := lerpf(hit.y + 0.088, 0.365, inlet) + 0.009 * sin(p.y * 7.1 + p.x * 4.8)
	var h := lerpf(floor_y, ridge, smoothstep(w - 0.015, w + 0.075, d))
	h = lerpf(h, OUTSIDE, smoothstep(w + 0.105, w + 0.32, d))
	if not source:
		# The channel's raised sides dissolve into the pool. Otherwise their
		# final cross-section leaves two submerged ridges across the landing.
		var pool_q := Vector2(absf(p.x)-POOL_X, p.y-POOL_Z)/POOL_RADIUS
		var into_pool := 1.0-smoothstep(0.80, 1.04, pool_q.length())
		h = lerpf(h, minf(h, 0.073), into_pool)
	return h

static func _pool_wobble(a: float, side: int) -> float:
	return 1.0 + 0.035*sin(3.0*a+float(side)) + 0.022*cos(5.0*a)

static func _pool_bank(p: Vector2, side: int) -> float:
	var c := Vector2(_side(side) * POOL_X, POOL_Z)
	var q := (p - c) / POOL_RADIUS
	var a := atan2(q.y, q.x)
	var r := q.length() / _pool_wobble(a, side)
	# A broad, shallow shelf rises toward a low irregular crest. Keeping the
	# inner edge above the 60 cm landing disk preserves the boat clearance.
	var inner := 0.680 + 0.005*sin(3.0*a-0.7*float(side))
	var rim := 0.331 + 0.008*sin(4.0*a+float(side)*1.7) + 0.003*cos(7.0*a)
	var h := lerpf(0.040, rim, smoothstep(inner, POOL_CREST, r))
	# On the outside, the skirt ends below the floor before the ground mesh
	# boundary. Limit the outward span only where it meets the outer x edge.
	var outward_x := maxf(0.0, cos(a)*_side(side))
	var limit := (2.15-POOL_X) / maxf(0.001, POOL_RADIUS.x*outward_x*_pool_wobble(a, side))
	var skirt := maxf(POOL_CREST+0.03, minf(1.25, limit-0.02))
	h = lerpf(h, OUTSIDE, smoothstep(POOL_CREST, skirt, r))
	# The inlet cuts through the rim so the channel reaches the pool at every
	# level. It is broad at the water and softly rounded at its edges.
	var notch := (1.0 - smoothstep(0.19, 0.36, absf(p.x - c.x)))
	notch *= smoothstep(-5.65, -5.30, p.y) * (1.0 - smoothstep(-4.42, -4.14, p.y))
	return lerpf(h, minf(h, 0.075), notch)

## The outside of the pool rolls down onto the turf. This is a visual skirt
## only. The water, channel bed, support queries and walking profile stay fixed.
static func _soil_roll(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	const EASE := 0.20
	if x < EASE:
		return x*x/(2.0*EASE*(1.0-EASE))
	if x > 1.0-EASE:
		return 1.0-(1.0-x)*(1.0-x)/(2.0*EASE*(1.0-EASE))
	return (x-EASE*0.5)/(1.0-EASE)

## Height of the loose outer soil, or OUTSIDE where it is buried. The old
## crest is retained. The notch and the landing side stay open. The skirt
## stops short of the walker's minimum distance from the pool profile.
static func _pool_soil(p: Vector2, side: int) -> float:
	var c := Vector2(_side(side)*POOL_X, POOL_Z)
	var q := (p-c)/POOL_RADIUS
	var a := atan2(q.y, q.x)
	var wobble := _pool_wobble(a, side)
	var r := q.length()/wobble
	if r <= POOL_CREST or r >= 1.45:
		return OUTSIDE
	var safe := smoothstep(-6.25, -6.00, p.y)*(1.0-smoothstep(-5.04, -4.74, p.y))
	if safe <= 0.0:
		return OUTSIDE
	var gap := PROFILE.gap(PROFILE.PLACE+p)
	if gap >= 0.30:
		return OUTSIDE
	safe *= 1.0-smoothstep(0.0, 0.30, gap)
	var dir := Vector2(cos(a),sin(a))*POOL_RADIUS*wobble
	var limit := INF
	if absf(dir.x) > 0.0001:
		limit = minf(limit, ((2.38 if dir.x > 0.0 else -2.38)-c.x)/dir.x-0.012)
	if dir.y < -0.0001:
		limit = minf(limit, (-7.49-c.y)/dir.y-0.012)
	var skirt := minf(1.37+0.035*sin(3.0*a+float(side)*1.7)+0.018*cos(5.0*a-0.9*float(side)), limit)
	if skirt <= POOL_CREST or r >= skirt:
		return OUTSIDE
	var rim := 0.331+0.008*sin(4.0*a+float(side)*1.7)+0.003*cos(7.0*a)
	var h := lerpf(rim, OUTSIDE, _soil_roll((r-POOL_CREST)/(skirt-POOL_CREST)))
	var notch := 1.0-smoothstep(0.19,0.36,absf(p.x-c.x))
	notch *= smoothstep(-5.65,-5.30,p.y)*(1.0-smoothstep(-4.42,-4.14,p.y))
	h = lerpf(h,minf(h,0.075),notch)
	return lerpf(OUTSIDE,h,safe)

## The same height field seats the bark, stones and moss. Outside the sculpt
## it sinks below the floor, so no rectangular boundary is exposed.
func surface_height(p: Vector2) -> float:
	if _paths.size() != 3:
		return OUTSIDE
	var best := _nearest(p, _paths[0], true)
	var source := true
	for i in range(1, 3):
		var hit := _nearest(p, _paths[i], false)
		if hit.x < best.x:
			best = hit
			source = false
	var h := _channel_bank(best, p, source)
	h = maxf(h, maxf(_pool_bank(p, LEFT), _pool_bank(p, RIGHT)))
	var root := Vector2(p.x / 0.42, (p.y + 0.73) / 0.62).length()
	var root_h := lerpf(0.42 + 0.10 * (1.0 - smoothstep(-1.2, -0.25, p.y)), OUTSIDE, smoothstep(0.28, 1.0, root))
	h = maxf(h, root_h)
	# A shallow circular seat permits the stone to turn. An interrupted, low
	# bark lip catches it at the foot, away from the channel and the wick.
	var socket_p := p - Vector2(STONE_CENTRE.x, STONE_CENTRE.z)
	var socket := socket_p.length()
	h = lerpf(h, minf(h, 0.30), 1.0 - smoothstep(0.15, 0.38, socket))
	var socket_a := atan2(socket_p.y, socket_p.x)
	var lip_r := 0.405 + 0.018*sin(3.0*socket_a+0.4) + 0.010*cos(5.0*socket_a)
	var lip := 1.0-smoothstep(0.015, 0.075, absf(socket-lip_r))
	lip *= smoothstep(best.z+0.09, best.z+0.22, best.x)
	lip *= smoothstep(0.18, 0.32, p.distance_to(Vector2(WICK_BASIN.x, WICK_BASIN.z)))
	h += 0.024*lip
	# Cut a shallow natural ledge for each handle. Keep the inner water
	# retaining ridge intact and fade the cut into the outer bank.
	var hinge_q := Vector2((absf(p.x)-0.665)/0.17, (p.y+1.761)/0.22)
	var hinge_ledge := (1.0-smoothstep(0.40, 1.0, hinge_q.length()))
	hinge_ledge *= smoothstep(best.z+0.075, best.z+0.135, best.x)
	h = lerpf(h, minf(h, 0.29), hinge_ledge)
	var outside_water := smoothstep(best.z + 0.035, best.z + 0.16, best.x)
	h += 0.0035 * sin(p.y * 9.0 + 1.5 * sin(p.x * 5.0)) * outside_water * smoothstep(0.0, 0.10, h)
	var edge := (1.0 - smoothstep(2.02, 2.15, absf(p.x))) * smoothstep(-7.4, -7.23, p.y)
	edge *= 1.0 - smoothstep(-0.25, 0.0, p.y)
	return lerpf(OUTSIDE, h, edge)

func _material(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat

func _mesh(mesh: Mesh, mat: Material, label: String, shadows := true) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = mesh
	item.material_override = mat
	if not shadows:
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)
	return item

const GROUND_X := 72
const GROUND_Z := 120

static func _grid_point(i: float, j: float) -> Vector2:
	return Vector2(lerpf(-2.15, 2.15, i/GROUND_X), lerpf(-7.4, 0.0, j/GROUND_Z))

## Refine only the wet contours. The channel centreline has a linear Z axis,
## so this inexpensive estimate also catches the curved sides at the fork.
static func _shore_detail(p: Vector2) -> bool:
	if p.y > -1.0 or p.y < -7.2:
		return false
	if p.y >= -1.85 and absf(p.x) < 0.48:
		return true
	if p.y >= -5.3 and p.y <= -1.55:
		var t: float
		if p.y >= -3.60:
			t = 0.56*clampf((-1.72-p.y)/1.88, 0.0, 1.0)
		else:
			t = 0.56+0.44*clampf((-3.60-p.y)/1.52, 0.0, 1.0)
		var c := channel_point(RIGHT, t)
		var c2 := channel_point(RIGHT, minf(1.0, t+0.001))
		var slope := (c2.x-c.x)/maxf(0.000001, absf(c2.z-c.z))
		var d := absf(absf(p.x)-c.x)/sqrt(1.0+slope*slope)
		var w := half_width(t)
		if d >= maxf(0.0, w-0.115) and d <= w+0.14:
			return true
	if p.y <= -4.48:
		for side: int in [LEFT, RIGHT]:
			var q := (p-Vector2(_side(side)*POOL_X, POOL_Z))/POOL_RADIUS
			var r := q.length()
			if r > 0.67 and r < 1.07:
				return true
	return false

static func _ground_tint(p: Vector2, h: float) -> Color:
	var moss := (1.0-smoothstep(0.16, 0.44, h))*0.34
	moss += 0.30*smoothstep(0.10, 0.30, h)*(0.5+0.5*sin(p.y*4.7+p.x*6.1))
	var wet := smoothstep(0.10, 0.27, h)*(1.0-smoothstep(0.34, 0.52, h))
	return Color(clampf(moss, 0.0, 1.0), wet, 0.0, 1.0)

## The soil material fades in only after the skirt rises clear of the old
## bank. The blue vertex channel identifies this surface, and alpha carries
## the blend. The shader stays opaque and the original bank keeps its material.
static func _soil_material_weight(soil: float, old: float, h: float) -> float:
	return smoothstep(0.018, 0.090, soil-old)*smoothstep(0.005, 0.065, h)

## The soil field is buried below this line. Do not retain its hidden faces
## beside the beetles' approach, where interpolating a steep original bank can
## otherwise put a buried triangle above the surface used by helper_floor().
const SOIL_MESH_MIN_Z := -6.30

func _ground_vertex(s, p: Vector2) -> int:
	var h := surface_height(p)
	return s.vertex(Vector3(p.x, h, p.y), p, _ground_tint(p,h))

## A thin, continuous soil surface joins the steep old bank to the turf. Its
## inner and outer edges are buried in the existing surface. Keeping this
## separate preserves the original sampled bed and every public height query.
func _soil_mesh() -> ArrayMesh:
	const RINGS := 18
	const SIDES := 96
	var s := SCULPT.Surface.new()
	for side: int in [LEFT, RIGHT]:
		var c := Vector2(_side(side)*POOL_X, POOL_Z)
		var first := s.count
		var previous := PackedVector2Array()
		for i in RINGS+1:
			var r := lerpf(1.0, 1.46, float(i)/float(RINGS))
			var row := PackedVector2Array()
			for j in SIDES:
				var a := TAU*float(j)/float(SIDES)
				var p := c+Vector2(cos(a),sin(a))*POOL_RADIUS*_pool_wobble(a,side)*r
				row.append(p)
				var old := surface_height(p)
				var soil := _pool_soil(p,side)
				var blend := smoothstep(-0.010, 0.060, soil-old)
				var h := lerpf(old-0.040, soil, blend)
				var tint := _ground_tint(p,h)
				tint.b = 1.0
				tint.a = _soil_material_weight(soil,old,h)
				s.vertex(Vector3(p.x,h,p.y), p, tint)
			if i > 0:
				for j in SIDES:
					var prev := first+(i-1)*SIDES
					var next := (j+1)%SIDES
					var high_z := maxf(maxf(previous[j].y,previous[next].y),maxf(row[j].y,row[next].y))
					if high_z < SOIL_MESH_MIN_Z:
						continue
					s.quad(prev+j, prev+next, prev+SIDES+next, prev+SIDES+j)
			previous = row
	s.tool.generate_normals()
	return s.tool.commit()

## Shared edge vertices stitch the fine shore to the coarser dry ground.
## No overlapping surfaces or T-junctions are needed at the transition.
func _ground_mesh() -> ArrayMesh:
	const NX := GROUND_X
	const NZ := GROUND_Z
	var s := SCULPT.Surface.new()
	var refine := PackedByteArray()
	refine.resize(NX*NZ)
	for i in NX:
		for j in NZ:
			refine[i*NZ+j] = 1 if _shore_detail(_grid_point(i+0.5, j+0.5)) else 0
	for i in NX+1:
		for j in NZ+1:
			_ground_vertex(s, _grid_point(i, j))
	var xedge := PackedInt32Array()
	xedge.resize(NX*(NZ+1))
	xedge.fill(-1)
	var zedge := PackedInt32Array()
	zedge.resize((NX+1)*NZ)
	zedge.fill(-1)
	for i in NX:
		for j in NZ+1:
			if (j > 0 and refine[i*NZ+j-1] != 0) or (j < NZ and refine[i*NZ+j] != 0):
				xedge[i*(NZ+1)+j] = _ground_vertex(s, _grid_point(i+0.5, j))
	for i in NX+1:
		for j in NZ:
			if (i > 0 and refine[(i-1)*NZ+j] != 0) or (i < NX and refine[i*NZ+j] != 0):
				zedge[i*NZ+j] = _ground_vertex(s, _grid_point(i, j+0.5))
	for i in NX:
		for j in NZ:
			var a := i*(NZ+1)+j
			var left := zedge[i*NZ+j]
			var right := zedge[(i+1)*NZ+j]
			var low := xedge[i*(NZ+1)+j]
			var high := xedge[i*(NZ+1)+j+1]
			if left < 0 and right < 0 and low < 0 and high < 0:
				s.tri(a, a+1, a+NZ+1)
				s.tri(a+1, a+NZ+2, a+NZ+1)
				continue
			var rim: Array[int] = [a]
			if left >= 0:
				rim.append(left)
			rim.append(a+1)
			if high >= 0:
				rim.append(high)
			rim.append(a+NZ+2)
			if right >= 0:
				rim.append(right)
			rim.append(a+NZ+1)
			if low >= 0:
				rim.append(low)
			var centre := _ground_vertex(s, _grid_point(i+0.5, j+0.5))
			for k in rim.size():
				s.tri(centre, rim[k], rim[(k+1)%rim.size()])
	s.tool.generate_normals()
	return s.tool.commit()

## The mesh overlaps its banks by 5 cm. UV.x is progress and UV.y is the
## signed cross-channel coordinate. Rolled edges turn below the bank. The
## source and both branches meet on the same flat cross-section at the fork.
func _ribbon_mesh(line: PackedVector3Array, source: bool) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in line.size():
		var t := float(i) / float(line.size() - 1)
		var tangent := line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]
		var cross := Vector3(-tangent.z, 0.0, tangent.x).normalized()
		if not source:
			cross = Vector3.RIGHT.lerp(cross, smoothstep(0.0, 0.14, t)).normalized()
		var width := half_width(t)+0.055
		var roll := smoothstep(0.0, 0.12, t)
		if source:
			width = lerpf(lerpf(0.26, 0.125, smoothstep(0.0, 1.0, t))+0.055, 0.28, smoothstep(0.64, 1.0, t))
			width *= lerpf(0.015, 1.0, smoothstep(0.0, 0.16, t))
			roll *= 1.0-smoothstep(0.84, 1.0, t)
		else:
			width = lerpf(0.15, width, smoothstep(0.0, 0.18, t))
		var dome := (1.0-smoothstep(0.84, 1.0, t)) if source else smoothstep(0.0, 0.12, t)
		for j in 9:
			var u := float(j-1)/3.0-1.0
			var edge := j == 0 or j == 8
			if edge:
				u = -0.94 if j == 0 else 0.94
			var p := line[i] + cross * width * u
			p.y += dome*0.002*(1.0-u*u)
			p.y -= roll*(0.014 if edge else 0.004*smoothstep(0.76, 1.0, absf(u)))
			s.set_uv(Vector2(t, (-1.07 if j == 0 else 1.07) if edge else u))
			s.add_vertex(p)
	for i in line.size() - 1:
		for j in 8:
			var a := i*9+j
			for id: int in [a, a+1, a+9, a+1, a+10, a+9]:
				s.add_index(id)
	s.generate_normals()
	return s.commit()

func _pool_mesh(side: int) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centre := Vector2(_side(side) * POOL_X, POOL_Z)
	const RINGS := 8
	const SIDES := 48
	for i in RINGS + 1:
		var r := maxf(0.0001, float(i) / RINGS)
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			# Stop inside the raised crest. A larger flat disk can reappear
			# outside the falling bank as a thin, disconnected water stripe.
			var p := centre + Vector2(cos(a), sin(a)) * POOL_RADIUS * r * POOL_WATER_EDGE * _pool_wobble(a, side)
			s.set_uv(Vector2(r, a / TAU))
			s.add_vertex(Vector3(p.x, 0.0, p.y))
	for i in RINGS:
		for j in SIDES:
			var a := i * SIDES + j
			var b := i * SIDES + (j + 1) % SIDES
			for id: int in [a, b, a + SIDES, b, b + SIDES, a + SIDES]:
				s.add_index(id)
	s.generate_normals()
	return s.commit()

## A water-worn wedge with a soft dorsal ridge and a flatter seated underside.
## Its local +Z tip points upstream and its origin remains the rotation pivot.
func _stone_mesh() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROWS := 18
	const SIDES := 28
	for i in ROWS + 1:
		var t := (float(i)+0.5)/float(ROWS+1)
		var u := -cos(PI*t)
		var body := maxf(0.0, 1.0-u*u)
		var width := 0.302*pow(body, 0.62)*(1.0-0.40*u)
		var height := 0.239*pow(body, 0.68)
		var centre_x := 0.014*body*sin(2.0*u+0.35)
		var centre_y := 0.010*u+0.009*body*sin(2.0*u+0.4)
		for j in SIDES+1:
			var a := TAU*float(j)/SIDES
			var ripple := 1.0+0.025*sin(3.0*a+4.0*u)+0.014*cos(5.0*a-2.0*u)
			var sn := sin(a)
			var x := centre_x+cos(a)*width*ripple
			var y := centre_y
			if sn >= 0.0:
				y += height*pow(sn, 0.84)*ripple+0.023*pow(sn, 8.0)*body
			else:
				y -= height*pow(-sn, 0.78)*0.81*ripple
			s.set_uv(Vector2(float(j)/SIDES, t))
			s.add_vertex(Vector3(x, y, 0.405*u))
	for i in ROWS:
		for j in SIDES:
			var a := i*(SIDES+1)+j
			var b := a+1
			for id: int in [a, b, a+SIDES+1, b, b+SIDES+1, a+SIDES+1]:
				s.add_index(id)
	var first_tip := (ROWS+1)*(SIDES+1)
	s.set_uv(Vector2(0.5, 0.0))
	s.add_vertex(Vector3(0.0, -0.010, -0.405))
	s.set_uv(Vector2(0.5, 1.0))
	s.add_vertex(Vector3(0.0, 0.010, 0.405))
	for j in SIDES:
		s.add_index(first_tip)
		s.add_index(j+1)
		s.add_index(j)
		var last := ROWS*(SIDES+1)
		s.add_index(first_tip+1)
		s.add_index(last+j)
		s.add_index(last+j+1)
	s.generate_normals()
	return s.commit()

## Low moss follows the actual bank at every vertex. Its margin sinks into
## the bark and uses the same masks and shader as the surrounding surface.
func _moss_patch(s, p: Vector2, along: Vector2, width: float, length: float, height: float, phase: float) -> void:
	var across := Vector2(-along.y, along.x)
	var previous := -1
	for i in 6:
		var r := 0.001+0.999*float(i)/5.0
		var start: int = s.moss.count
		for j in 14:
			var a := TAU*float(j)/14.0
			var lobe := 1.0+0.14*sin(3.0*a+phase)+0.07*cos(5.0*a-phase)
			var q := p+(along*cos(a)*length+across*sin(a)*width)*r*lobe
			var h := surface_height(q)-0.013 + height*pow(maxf(0.0, 1.0-r*r), 0.72)
			var edge := smoothstep(0.62, 1.0, r)
			var mask := Color(lerpf(0.82, 0.31, edge), lerpf(0.06, 0.36, edge), 0.0, 1.0)
			s.moss.vertex(Vector3(q.x, h, q.y), q, mask)
		if previous >= 0:
			for j in 14:
				var n := (j+1)%14
				s.moss.quad(previous+j, start+j, start+n, previous+n)
		previous = start

func _dress_clear(p: Vector2) -> bool:
	return p.distance_to(Vector2(WICK_BASIN.x, WICK_BASIN.z)) > 0.35 and \
		p.distance_to(Vector2(0.0, STONE_CENTRE.z)) > 0.38 and \
		p.distance_to(Vector2(0.55, -1.84)) > 0.25 and p.distance_to(Vector2(-0.55, -1.84)) > 0.25 and \
		p.distance_to(Vector2(1.92, -5.93)) > 0.24 and p.distance_to(Vector2(1.92, -6.27)) > 0.24 and \
		p.distance_to(Vector2(-1.92, -5.93)) > 0.24 and p.distance_to(Vector2(-1.92, -6.27)) > 0.24

## Moss and stones collect in uneven groups on the dry outer bank. The open
## water, turntable, wick basin and landing pegs remain clear.
func _dress() -> void:
	var s := SCULPT.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 458239
	var moss := Color("879b43").srgb_to_linear()
	var gold := Color("b5b957").srgb_to_linear()
	for side: int in [LEFT, RIGHT]:
		for t: float in [0.19, 0.34, 0.51, 0.68, 0.88]:
			var c := channel_point(side, t)
			var a := channel_point(side, maxf(0.0, t-0.001))
			var b := channel_point(side, minf(1.0, t+0.001))
			var tangent := Vector2(b.x-a.x, b.z-a.z).normalized()
			var outward := Vector2(-tangent.y, tangent.x)*float(side)
			for j in 2:
				var p := Vector2(c.x, c.z)+outward*(half_width(t)+0.15+0.055*j)+tangent*(0.15*j-0.045)
				if not _dress_clear(p) or surface_height(p) < 0.035:
					continue
				_moss_patch(s, p, tangent, 0.060+0.012*j, 0.15+0.055*j, 0.038+0.014*j, p.y)
				for k in 3:
					var q := p+tangent*(float(k)-1.0)*0.055
					var r := absf(float(k)-1.0)*0.055/(0.15+0.055*j)
					var h := surface_height(q)-0.013+(0.038+0.014*j)*pow(1.0-r*r, 0.72)
					var at := Vector3(q.x, h-0.003, q.y)
					s.tuft(at, 0.016+0.004*k, p.y+2.4*k, moss.lerp(gold, 0.16*k))
			var stone_p := Vector2(c.x, c.z)+outward*(half_width(t)+0.19)-tangent*0.19
			if _dress_clear(stone_p) and surface_height(stone_p) > 0.035:
				var at := Vector3(stone_p.x, surface_height(stone_p)-0.028, stone_p.y)
				s.pebble(at, Vector3(0.047, 0.037, 0.077)*rng.randf_range(0.85, 1.25), stone_p.y)
		for a: float in [-1.05, -0.32, 0.43, 1.11]:
			var p := Vector2(float(side)*(POOL_X+cos(a)*POOL_RADIUS.x*1.02), POOL_Z+sin(a)*POOL_RADIUS.y*1.02)
			if not _dress_clear(p) or surface_height(p) < 0.035:
				continue
			var tangent := Vector2(-sin(a)*float(side), cos(a)).normalized()
			_moss_patch(s, p, tangent, 0.075, 0.18, 0.045, a*4.0)
			for j in 3:
				var q := p+tangent*(float(j)-1.0)*0.055
				var r := absf(float(j)-1.0)*0.055/0.18
				var h := surface_height(q)-0.013+0.045*pow(1.0-r*r, 0.72)
				s.tuft(Vector3(q.x, h-0.003, q.y), 0.018+0.003*j, a+2.4*j,
					moss.lerp(gold, 0.16*j))
	# A few moss islands sit on the stone's fixed socket, not on the stone.
	for a: float in [0.30, 1.18, 2.44, 4.36, 5.54]:
		var p := Vector2(cos(a), sin(a))*0.43+Vector2(0.0, STONE_CENTRE.z)
		if _dress_clear(p) and surface_height(p) > 0.15:
			_moss_patch(s, p, Vector2(-sin(a), cos(a)), 0.045, 0.092, 0.032, a)
	var stone_mat := StandardMaterial3D.new()
	stone_mat.vertex_color_use_as_albedo = true
	stone_mat.roughness = 0.84
	stone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if s.stone.count:
		_mesh(s.stone.finish(stone_mat), stone_mat, "RimPebbles")
	if s.moss.count:
		_mesh(s.moss.finish(_bark_mat), _bark_mat, "RimMoss", false)
	if s.herbs.count:
		_mesh(s.herbs.finish(stone_mat), stone_mat, "MossShoots", false)

func setup() -> void:
	if _built:
		return
	_built = true
	_paths = [_path(0), _path(LEFT), _path(RIGHT)]
	_bark_mat = _material(BARK)
	_stone_mat = _material(STONE)
	_mesh(_ground_mesh(), _bark_mat, "HollowBark")
	_mesh(_soil_mesh(), _bark_mat, "PoolSoil", false)
	_stone = _mesh(_stone_mesh(), _stone_mat, "TurningStone")
	_stone.position = STONE_CENTRE
	var source_mat := _material(WATER)
	source_mat.set_shader_parameter(&"kind", 0)
	source_mat.set_shader_parameter(&"adjust_level", false)
	_source = _mesh(_ribbon_mesh(_paths[0], true), source_mat, "RainInlet", false)
	_water_mats.append(source_mat)
	for i in 2:
		var mat := _material(WATER)
		mat.set_shader_parameter(&"kind", 0)
		mat.set_shader_parameter(&"adjust_level", true)
		_channels.append(_mesh(_ribbon_mesh(_paths[i + 1], false), mat, "WestRill" if i == 0 else "EastRill", false))
		_water_mats.append(mat)
		var pool_mat := _material(WATER)
		pool_mat.set_shader_parameter(&"kind", 1)
		pool_mat.set_shader_parameter(&"adjust_level", false)
		_pools.append(_mesh(_pool_mesh(LEFT if i == 0 else RIGHT), pool_mat, "FrogPool" if i == 0 else "NurseryPool", false))
		_pool_mats.append(pool_mat)
	_dress()
	set_season(_season)
	present(0.0, 0.0, 0.0, 0.0, 0.0)

func shoreline(texture: Texture2D) -> void:
	if _bark_mat != null:
		_bark_mat.set_shader_parameter(&"grounding",texture)
	for mat: ShaderMaterial in _water_mats+_pool_mats:
		mat.set_shader_parameter(&"grounding",texture)

## Light belongs to the same day as the rest of the Hollow. No stored
## weather or effect on the volume of water supplied by the player.
func sky(minute: int,day: Node) -> void:
	if not _built:
		return
	var hour := float(posmod(minute,1440))/60.
	# Match the host's woodland horizon (morning/lamplight.gd).
	var height := sin((hour-5.80)*PI/12.65)
	var sun := smoothstep(-.15,.47,height)
	var low := smoothstep(-.42,-.03,height)*(1.0-smoothstep(.04,.54,height))
	var breeze := .36
	if is_instance_valid(day) and day.has_method("weather"):
		var sky_now: Dictionary = day.weather()
		if sky_now.get("sky_exposed",true):
			breeze = _unit(float(sky_now.get("breeze",breeze)))
			var shaft := (1.-.53*_unit(float(sky_now.get("cloud",.0))))*(1.-.77*_unit(float(sky_now.get("drizzle",.0))))
			sun *= shaft
			low *= shaft
	# Switching between indoor and outdoor light can happen inside a
	# single minute. Cache the resolved values, never the clock alone.
	var light := Vector3(sun,breeze,low)
	if _sun_at.is_equal_approx(light):
		return
	_bark_mat.set_shader_parameter(&"sunshine",sun)
	for mat: ShaderMaterial in _water_mats+_pool_mats:
		mat.set_shader_parameter(&"sunshine",sun)
		mat.set_shader_parameter(&"air",breeze)
		mat.set_shader_parameter(&"low_sun",low)
	_sun_at = light

func set_season(i: int) -> void:
	_season = clampi(i, 0, 3)
	if _bark_mat == null:
		return
	_bark_mat.set_shader_parameter(&"season", _season)
	_stone_mat.set_shader_parameter(&"season", _season)
	for mat: ShaderMaterial in _water_mats + _pool_mats:
		mat.set_shader_parameter(&"season", _season)

## All inputs are independent. Flow and level are normalized 0..1. Positive
## angle rotates +Y and points the stone's -Z axis toward the left bank.
func present(angle: float, left_flow: float, right_flow: float, left_level: float, right_level: float) -> void:
	_angle = clampf(angle, -MAX_ANGLE, MAX_ANGLE) if is_finite(angle) else 0.0
	if not _built:
		return
	_stone.rotation.y = _angle
	var flows := [_unit(left_flow), _unit(right_flow)]
	var levels := [_unit(left_level), _unit(right_level)]
	var total := maxf(float(flows[0]), float(flows[1]))
	var tide := Vector2(lerpf(LEVEL_LOW,LEVEL_HIGH,levels[0]),lerpf(LEVEL_LOW,LEVEL_HIGH,levels[1]))
	if not _tide.is_equal_approx(tide):
		_bark_mat.set_shader_parameter(&"tide",tide)
		_tide = tide
	_water_mats[0].set_shader_parameter(&"flow", total)
	_source.visible = total > 0.001
	for i in 2:
		var water_y := water_mark(LEFT if i == 0 else RIGHT, float(levels[i])).y
		_water_mats[i + 1].set_shader_parameter(&"flow", flows[i])
		_water_mats[i + 1].set_shader_parameter(&"level_y", water_y)
		_channels[i].visible = float(flows[i]) > 0.001
		_pools[i].position.y = water_y
		_pool_mats[i].set_shader_parameter(&"level_y",water_y)
		_pool_mats[i].set_shader_parameter(&"flow", flows[i])

## Frame at the centre of the movable stone. Its local +Z points upstream.
func stone_pose() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _angle), STONE_CENTRE)

func stone_grip(side: int) -> Vector3:
	return stone_pose() * Vector3(_side(side) * 0.27, 0.085, 0.0)

## Let the leading edge reach the fork before the water starts moving
## through the branches. A parked camera can watch all the way to the pool.
func ripple(index: int, centre: Vector3, age: float) -> void:
	var mat := _pool_mats[index]
	mat.set_shader_parameter(&"waves",age)
	mat.set_shader_parameter(&"ring_source",Vector2(centre.x,centre.z))

func travel(age: float, steady := false) -> void:
	for i in 3:
		var start := .0 if i == 0 else .26
		var duration := .26 if i == 0 else 1.04
		var tip := clampf((age-start)/duration,-.1,1.18)
		var tail := clampf((age-start-1.17)/duration,-.1,1.18)
		_water_mats[i].set_shader_parameter(&"front",1.18 if steady else tip)
		_water_mats[i].set_shader_parameter(&"tail",-.10 if steady else tail)

func shadow_at(slot: int, post: Vector3) -> void:
	_pool_mats[slot].set_shader_parameter(&"pier", Vector2(post.x,post.z))

func boat_shadow(pose := Transform3D(Basis.IDENTITY,Vector3(10,0,10))) -> void:
	var p := pose.origin
	var back := pose.basis.z
	var mark := Vector3(p.x,p.z,atan2(back.x,back.z))
	var cabin := pose.affine_inverse()
	for i in 2:
		_pool_mats[i].set_shader_parameter(&"skiff",mark)
		_pool_mats[i].set_shader_parameter(&"skiff_local",cabin*_pools[i].transform)
		_water_mats[i+1].set_shader_parameter(&"skiff_local",cabin)
		_water_mats[i+1].set_shader_parameter(&"skiff",mark)

func trickle_only() -> void:
	_source.hide()
