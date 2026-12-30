extends Node3D
## Two small pockets of damp soil on the dry flanks of the shaped banks.
## All positions use the runnels' local space. Flowers and state belong to the host.

const LAND := preload("res://features/hollow/glen/rain/landings.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const SHAPE := preload("res://features/hollow/glen/rain/shape.gd")
const CREST_T := [0.5367, 0.5506]
const OFFSET := 0.28
const HALF_ACROSS := 0.092
const HALF_ALONG := 0.132
const RISE := 0.089
const GLINT_SECONDS := 2.5
const GLINT_COUNT := 4
const SOIL_DARK := Color("65462d")
const SOIL := Color("987047")
const SOIL_LIGHT := Color("b28b54")
const MOSS_DARK := Color("526832")
const MOSS := Color("798b38")
const MOSS_TIP := Color("a9ac50")
const SEASON := [Color(1,1,1), Color(1.05,0.99,0.86),
	Color(1.15,0.87,0.68), Color(0.81,0.90,0.92)]

## One indexed, smoothly shaded surface per nest or wet trace.
class Batch:
	var tool := SurfaceTool.new()
	var count := 0

	func _init() -> void:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(0)

	func point(p: Vector3, tint: Color) -> int:
		tool.set_color(tint.srgb_to_linear())
		tool.add_vertex(p)
		count += 1
		return count - 1

	func tri(a: int, b: int, c: int) -> void:
		tool.add_index(a)
		tool.add_index(b)
		tool.add_index(c)

	func quad(a: int, b: int, c: int, d: int) -> void:
		tri(a, b, c)
		tri(a, c, d)

	func finish() -> ArrayMesh:
		tool.generate_normals()
		return tool.commit()

var _rill: Node3D
var _landings: Node3D
var _stones: Array = []
var _nests: Array[MeshInstance3D] = []
var _wets: Array[MeshInstance3D] = []
var _glints: Array[MultiMeshInstance3D] = []
var _tracks: Array[PackedVector3Array] = []
var _lengths: Array[PackedFloat32Array] = []
var _soil_mat: StandardMaterial3D
var _damp_mat: StandardMaterial3D
var _wet_mat: StandardMaterial3D
var _season := -1

static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

static func _vec(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)

static func _lane(i: int) -> int:
	return -1 if i == 0 else 1

## The crest and cross-section come directly from the existing shaped bank.
static func centre(side: int) -> Vector2:
	var i := clampi(side, 0, 1)
	var lane := _lane(i)
	return _xz(LAND._shape_curve(lane, CREST_T[i])) - _xz(LAND._shape_cross(lane, CREST_T[i])) * OFFSET

static func _axes(i: int) -> Array[Vector2]:
	var cross := _xz(LAND._shape_cross(_lane(i), CREST_T[i]))
	return [cross, Vector2(-cross.y, cross.x)]

static func _scallop(a: float, i: int) -> float:
	return 1.0 + 0.070*sin(3.0*a + float(i)*1.7) + 0.038*cos(5.0*a - 0.6)

func _ground(p: Vector2) -> float:
	var floor_y := MAP.turf_height(SHAPE.PLACE + p) - SHAPE.ORIGIN.y
	return maxf(floor_y, float(_rill.call("surface_height", p)))

## One profile seats the soil, its moss and the wet trace. Its slope reaches
## zero at the rim, so the mound rolls into the ground without a raised edge.
static func _soil_relief(r: float) -> float:
	return RISE * pow(maxf(0.0, 1.0-r*r), 1.35) - 0.006*smoothstep(0.76, 1.0, r)

## Height of the visible soil surface, including its rounded central mound.
func _soil_top(i: int, p: Vector2) -> float:
	var axes := _axes(i)
	var d := p - centre(i)
	var uv := Vector2(d.dot(axes[0])/HALF_ACROSS, d.dot(axes[1])/HALF_ALONG)
	var r := uv.length() / _scallop(atan2(uv.y, uv.x), i)
	return _ground(p) + maxf(0.0, _soil_relief(r))

## Existing shore stones supply their actual bounds through sites.
func _fits(p: Vector2, radius: float) -> bool:
	for item: Variant in _stones:
		if not item is Dictionary or not item.has("at") or not item.has("size"):
			continue
		var at: Vector3 = item.at
		var size: Vector3 = item.size
		if p.distance_to(_xz(at)) < maxf(size.x, size.z)*1.08 + radius:
			return false
	return true

func _soil(b: Batch, i: int) -> void:
	var c := centre(i)
	var axes := _axes(i)
	var middle := b.point(_vec(c, _ground(c) + _soil_relief(0.0)), SOIL_DARK.lerp(SOIL, 0.62))
	var last := -1
	const N := 22
	for ring in 6:
		var r := float(ring+1)/6.0
		var start := b.count
		for j in N:
			var a := TAU*float(j)/float(N)
			var p := c + (axes[0]*cos(a)*HALF_ACROSS + axes[1]*sin(a)*HALF_ALONG)*r*_scallop(a, i)
			var y := _ground(p) + _soil_relief(r)
			var tint := SOIL_DARK.lerp(SOIL, 0.32 + 0.42*(1.0-r))
			tint = tint.lerp(SOIL_LIGHT, 0.08*(1.0-r)*(0.5+0.5*sin(a*3.0)))
			b.point(_vec(p, y), tint)
		for j in N:
			var k := (j+1)%N
			if last < 0:
				b.tri(middle, start+k, start+j)
			else:
				b.quad(last+j, last+k, start+k, start+j)
		last = start

## Soft, irregular moss pillows around the soil, leaving the wet entry clear.
func _moss_pad(b: Batch, i: int, p: Vector2, rad: float, phase: float) -> void:
	var h := rad*0.57
	var mid := b.point(_vec(p, _soil_top(i, p) + h), MOSS.lerp(MOSS_TIP, 0.25))
	var last := -1
	const N := 12
	for ring in 4:
		var r := float(ring+1)/4.0
		var start := b.count
		for j in N:
			var a := TAU*float(j)/float(N)
			var w := 1.0 + 0.10*sin(3.0*a+phase) + 0.05*cos(5.0*a-phase)
			var q := p + Vector2(cos(a), sin(a))*rad*r*w
			var dome := pow(maxf(0.0, 1.0-r*r), 0.72)
			var y := _soil_top(i, q) + h*dome - 0.004*smoothstep(0.70, 1.0, r)
			b.point(_vec(q, y), MOSS_DARK.lerp(MOSS, 0.38+0.54*dome).lerp(MOSS_TIP, 0.17*dome))
		for j in N:
			var k := (j+1)%N
			if last < 0:
				b.tri(mid, start+k, start+j)
			else:
				b.quad(last+j, last+k, start+k, start+j)
		last = start
	# Three folded, curved leaves rise from each pillow.
	for j in 3:
		var a := phase + float(j)*2.39996
		var d := Vector2(cos(a), sin(a))
		var side := Vector2(-d.y, d.x)
		var root := _vec(p + d*0.002, _soil_top(i, p) + h - 0.003)
		var prev := -1
		for row in 4:
			var t := float(row)/3.0
			var q := _xz(root) + d*(0.012*t*t - 0.003*pow(t, 8.0))
			var y := root.y + (0.015+0.003*sin(a))*sin(t*PI*0.58)
			var w := 0.0026 * maxf(0.035, sin(PI*(0.10+0.89*t)))
			var start := b.count
			for col in 3:
				var u := float(col-1)
				b.point(_vec(q+side*w*u, y-absf(u)*w*0.35), MOSS_DARK.lerp(MOSS_TIP, 0.33+0.59*t))
			if prev >= 0:
				for col in 2:
					b.quad(prev+col, prev+col+1, start+col+1, start+col)
			prev = start

## Fine, partly buried grains make the open soil visible between the moss.
func _grain(b: Batch, i: int, p: Vector2, radius: float, tint: Color) -> void:
	var top := b.point(_vec(p, _soil_top(i, p)+radius*0.35), tint)
	var prev := -1
	const N := 8
	for ring in 2:
		var r := 0.55 if ring == 0 else 1.0
		var first := b.count
		for j in N:
			var a := TAU*float(j)/float(N)
			var q := p + Vector2(cos(a), sin(a)*0.69)*radius*r*(1.0+0.08*sin(3.0*a))
			var h := _soil_top(i, q) + (radius*0.18 if ring == 0 else -0.0015)
			b.point(_vec(q, h), tint.lerp(SOIL_DARK, 0.26*r))
		for j in N:
			var k := (j+1)%N
			if prev < 0:
				b.tri(top, first+k, first+j)
			else:
				b.quad(prev+j, prev+k, first+k, first+j)
		prev = first

func _nest_mesh(i: int) -> ArrayMesh:
	var b := Batch.new()
	_soil(b, i)
	var axes := _axes(i)
	# The opening faces the shaped lip, so the wet line can enter the nest.
	for j in 7:
		var a := 0.79 + float(j)*0.78 + 0.12*sin(float(j)*2.7+float(i))
		var p := centre(i) + axes[0]*(cos(a)*HALF_ACROSS*0.77) + axes[1]*(sin(a)*HALF_ALONG*0.77)
		var r := 0.020 + 0.008*(0.5+0.5*sin(float(j)*2.1+float(i)))
		if _fits(p, r + 0.008):
			_moss_pad(b, i, p, r, a)
	for j in 8:
		var a := float(j)*2.39996 + float(i)*0.8
		var r := 0.28 + 0.48*sqrt((float(j)+0.5)/8.0)
		var p := centre(i) + axes[0]*(cos(a)*HALF_ACROSS*r) + axes[1]*(sin(a)*HALF_ALONG*r)
		var size := 0.003 + 0.002*(0.5+0.5*sin(a*1.8))
		_grain(b, i, p, size, SOIL_LIGHT if j%3 != 0 else SOIL_DARK)
	return b.finish()

## Use the same triangles as the landing when they are available. The fallback
## also supports a landing from the previous revision during integration.
func _top(side: int, t: float, u: float) -> Vector3:
	if is_instance_valid(_landings) and _landings.has_method("shape_sample"):
		return _landings.call("shape_sample", side, t, u)
	var p := LAND._shape_top(side, t, u)
	p.y += 0.006*sin(t*19.0+u*4.0)*sin(PI*t)*(1.0-u*u)
	return p

## Find the exposed point where the rolled shoulder enters the ground.
func _edge_u(side: int, t: float) -> float:
	var lo := 0.18
	var hi := 1.0
	for k in 12:
		var mid := (lo+hi)*0.5
		var p := _top(side, t, -mid)
		if p.y > _ground(_xz(p))+0.0005:
			lo = mid
		else:
			hi = mid
	return (lo+hi)*0.5

func _wet_row(b: Batch, left: Vector3, mid: Vector3, right: Vector3, edge: Color, tint: Color) -> void:
	var start := b.count
	b.point(left, edge)
	b.point(mid, tint)
	b.point(right, edge)
	if start >= 3:
		for j in 2:
			b.quad(start-3+j, start-3+j+1, start+j+1, start+j)

func _wet_mesh(i: int) -> ArrayMesh:
	var b := Batch.new()
	var track := PackedVector3Array()
	var lane := _lane(i)
	var end_t := float(CREST_T[i]) + 0.075
	var lip := Color("ba9463") if i == 0 else Color("87963d")
	var damp := Color("79633c") if i == 0 else Color("61773c")
	var rolled := is_instance_valid(_landings) and _landings.has_method("shape_sample")
	for row in 15:
		var f := float(row)/14.0
		var t := lerpf(CREST_T[i]-0.055, end_t, f)
		var u := lerpf(-0.18, -0.72 if rolled else -1.0, smoothstep(0.0, 1.0, f))
		var w := (0.012 + 0.002*sin(f*PI*3.0)) * lerpf(0.08, 1.0, smoothstep(0.0, 0.20, f))
		var l := _top(lane, t-w, u) + Vector3.UP*0.0035
		var m := _top(lane, t, u) + Vector3.UP*0.004
		var r := _top(lane, t+w, u) + Vector3.UP*0.0035
		_wet_row(b, l, m, r, lip.darkened(0.16*absf(u)), damp)
		track.append(m)
	# Follow the rolled triangles down to the ground. Each side of the trace
	# gets its own contact point, so it cannot bridge over the curved shoulder.
	var exits: Array[float] = []
	if rolled:
		for dt: float in [-0.012, 0.0, 0.012]:
			exits.append(_edge_u(lane, end_t+dt))
	for row in range(1, 10):
		var f := float(row)/9.0
		var edge: Array[Vector3] = []
		for j in 3:
			var t := end_t + float(j-1)*0.012
			var p: Vector3
			if rolled:
				p = _top(lane, t, lerpf(-0.72, -exits[j], f)) + Vector3.UP*0.004
			else:
				p = _top(lane, t, -1.0) - LAND._shape_cross(lane, t)*0.0035
				p.y = lerpf(p.y + 0.0035, _ground(_xz(p)) + 0.0035, f)
			edge.append(p)
		_wet_row(b, edge[0], edge[1], edge[2], lip.darkened(lerpf(0.16, 0.30, f)), damp)
		track.append(edge[1])
	var start := _xz(track[-1])
	var c := centre(i)
	var direction := (c-start).normalized()
	var side := Vector2(-direction.y, direction.x)
	# The last drop sinks into the foot of the mound. Running it along
	# the dome to the seed would make the moving highlights climb uphill.
	var soil_edge := 0.0
	var soil_inside := 1.0
	for k in 10:
		var mid := (soil_edge+soil_inside)*.5
		var sample := start.lerp(c,mid)
		if _soil_top(i,sample)>_ground(sample)+.0005:
			soil_inside = mid
		else:
			soil_edge = mid
	var finish := start.lerp(c,soil_edge)
	for row in range(1, 17):
		var f := float(row)/16.0
		var p := start.lerp(finish, f) + side*(minf(.008, start.distance_to(finish)*.12)*sin(PI*f)*sin(PI*f*1.5))
		var w := (0.009 + 0.003*sin(PI*f)) * lerpf(1.0, 0.10, smoothstep(0.82, 1.0, f))
		var l := p-side*w
		var r := p+side*w
		var lv := _vec(l, _soil_top(i, l)+0.0035)
		var mv := _vec(p, _soil_top(i, p)+0.004)
		var rv := _vec(r, _soil_top(i, r)+0.0035)
		var edge := Color("748341").lerp(SOIL_DARK.lerp(SOIL, 0.48), smoothstep(0.3, 0.9, f))
		_wet_row(b, lv, mv, rv, edge, damp)
		track.append(mv)
	_tracks.append(track)
	var lengths := PackedFloat32Array([0.0])
	for j in range(1, track.size()):
		lengths.append(lengths[-1] + track[j].distance_to(track[j-1]))
	_lengths.append(lengths)
	return b.finish()

func _add_mesh(mesh: Mesh, material: Material, label: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

## Mount after the rill and landings have been built. Stone entries are the
## dictionaries in shore_stones.sites. Repeated calls do nothing.
func setup(rill: Node3D, landings: Node3D, stones: Array) -> void:
	if not _nests.is_empty() or not is_instance_valid(rill) or not is_instance_valid(landings):
		return
	if not rill.has_method("surface_height") or not landings.has_method("landing_pose"):
		return
	_rill = rill
	_landings = landings
	_stones = stones
	_soil_mat = StandardMaterial3D.new()
	_soil_mat.vertex_color_use_as_albedo = true
	_soil_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_soil_mat.roughness = 0.92
	_damp_mat = _soil_mat.duplicate() as StandardMaterial3D
	_damp_mat.roughness = .64
	_wet_mat = StandardMaterial3D.new()
	_wet_mat.vertex_color_use_as_albedo = true
	_wet_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wet_mat.roughness = 0.24
	_wet_mat.metallic_specular = 0.55
	var bead := SphereMesh.new()
	bead.radius = 1.0
	bead.height = 2.0
	bead.radial_segments = 8
	bead.rings = 3
	var bead_mat := StandardMaterial3D.new()
	bead_mat.albedo_color = Color("c4d395")
	bead_mat.roughness = 0.19
	bead_mat.metallic_specular = 0.65
	bead.material = bead_mat
	for i in 2:
		_nests.append(_add_mesh(_nest_mesh(i), _soil_mat, "DampNest%d" % i))
		_wets.append(_add_mesh(_wet_mesh(i), _wet_mat, "WetTrace%d" % i))
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = bead
		multi.instance_count = GLINT_COUNT
		var glint := MultiMeshInstance3D.new()
		glint.name = "MovingDrops%d" % i
		glint.multimesh = multi
		glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(glint)
		_glints.append(glint)
		_nests[i].hide()
		_wets[i].hide()
		glint.hide()
	set_season(0)

## The flower's root sits on the middle of the finished soil mound.
func anchor(side: int) -> Vector3:
	if not is_instance_valid(_rill):
		return Vector3.INF
	var i := clampi(side, 0, 1)
	var p := centre(i)
	return _vec(p, _ground(p)+RISE)

## A point near the shaped tip, facing the inlet and its pool.
func aim_point(side: int) -> Vector3:
	return LAND.shape_tip(_lane(clampi(side, 0, 1)), 1.0)

func set_season(season: int) -> void:
	var index := clampi(season, 0, 3)
	if index == _season or _soil_mat == null:
		return
	_season = index
	_soil_mat.albedo_color = SEASON[index]
	_damp_mat.albedo_color = SEASON[index]*Color(.79,.81,.83)
	_wet_mat.albedo_color = SEASON[index]

func _sample(i: int, fraction: float) -> Vector3:
	var track := _tracks[i]
	var lengths := _lengths[i]
	var d := clampf(fraction, 0.0, 1.0) * lengths[-1]
	for j in range(1, lengths.size()):
		if d <= lengths[j]:
			var t := (d-lengths[j-1])/maxf(0.00001, lengths[j]-lengths[j-1])
			return track[j-1].lerp(track[j], t)
	return track[-1]

## Call for each side. Age is time since that side's overflow, or -1 when idle.
## The dark wet trace persists while water is present. Only the glints move.
func present(side: int, shaped: bool, water: bool, age: float, season: int) -> void:
	if _nests.size() != 2:
		return
	var i := clampi(side, 0, 1)
	set_season(season)
	_nests[i].visible = shaped
	var earth := _damp_mat if water else _soil_mat
	if _nests[i].material_override!=earth:
		_nests[i].material_override = earth
	_wets[i].visible = shaped and water
	var active := shaped and water and is_finite(age) and age >= 0.0 and age < GLINT_SECONDS
	_glints[i].visible = active
	if not active:
		return
	var fade := smoothstep(0.0, 0.13, age) * (1.0-smoothstep(2.12, GLINT_SECONDS, age))
	for j in GLINT_COUNT:
		var f := fposmod(age*0.76 + float(j)/float(GLINT_COUNT) + float(i)*0.07, 1.0)
		var p := _sample(i, f)
		var direction := _sample(i, minf(1.0, f+0.008)) - _sample(i, maxf(0.0, f-0.008))
		if direction.length_squared() < 0.00000001:
			direction = Vector3.BACK
		var basis := Basis(Quaternion(Vector3.BACK, direction.normalized()))
		basis = basis.scaled_local(Vector3(0.0045, 0.003, 0.013) * maxf(0.001, fade))
		_glints[i].multimesh.set_instance_transform(j, Transform3D(basis, p))
