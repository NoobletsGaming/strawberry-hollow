extends Node3D
## A three-leaf clover, rooted in the moss. The mesh and the two attachment
## queries share the same surface and the same gentle, root-centred sway.

const SURFACE := preload("res://features/hollow/immersion/lantern/leafbed.gdshader")
const HUB := Vector3(-0.005, 0.455, 0.055)
const ROWS := 18
const COLS := 14
const STEM_DARK := Color("516f2c")
const STEM_LIGHT := Color("89a842")
const LEAF_DARK := Color("407022")
const LEAF_MID := Color("678f2e")
const LEAF_LIGHT := Color("a9c244")
const UNDER := Color("557a26")
const VEIN := Color("a2b653")
# Tangent plane at the centre of the low heart's resting area. The broad
# interior relaxes towards this plane while the lip keeps its full turn.
const LANDING_POINT := Vector3(-0.01163046, 0.46276741, -0.13444169)
const LANDING_SLOPE := Vector2(0.02639268, 0.05935812)

# Axis, length, half-width, rise, arch, fold, roll and tip curl. The lower
# forward heart is broad enough to carry the visitor along its rear midrib.
const LEAVES := [
	[Vector3(-0.035, 0, -1), 0.39, 0.165, -0.020, 0.025, 0.020, 0.004, 0.015],
	[Vector3(-0.98, 0, 0.20), 0.442, 0.181, 0.145, 0.035, 0.037, -0.019, 0.017],
	[Vector3(0.98, 0, 0.20), 0.433, 0.185, 0.192, 0.041, 0.038, 0.016, -0.012],
]

static var _shared: ArrayMesh
static var _rest_basis := Basis.IDENTITY
static var _rest_point := Vector3.ZERO
static var _contacts := PackedVector3Array()
var _wet := -.1
var _light := -.1
var _daylight := -.1
var _leaves: MeshInstance3D
var _material: ShaderMaterial
var _sway := Transform3D.IDENTITY

## One immutable mesh may be shared, while wetness and the visitor's light
## remain local to each tuft. No world nodes or clocks are retained.
class CloverBlades:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var veins := PackedVector2Array()
	var indices := PackedInt32Array()

	func vertex(p: Vector3, n: Vector3, c: Color, at: Vector2 = Vector2(-1,0)) -> void:
		points.append(p)
		normals.append(n.normalized())
		colours.append(c)
		veins.append(at)

	func triangle(a: int, b: int, c: int) -> void:
		var cross := (points[b] - points[a]).cross(points[c] - points[a])
		if cross.dot(normals[a] + normals[b] + normals[c]) > 0.0:
			indices.append_array(PackedInt32Array([a, c, b]))
		else:
			indices.append_array(PackedInt32Array([a, b, c]))

	func grid(first: int, rows: int, columns: int) -> void:
		for row in rows:
			for col in columns:
				var a := first + row*(columns + 1) + col
				var b := a + columns + 1
				triangle(a, b, a + 1)
				triangle(a + 1, b, b + 1)

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_TEX_UV] = veins
		arrays[Mesh.ARRAY_INDEX] = indices
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return result

func setup() -> void:
	if _leaves != null:
		return
	if _shared == null:
		_shared = _build()
		_prepare_contacts()
	_material = ShaderMaterial.new()
	_material.shader = SURFACE
	_leaves = MeshInstance3D.new()
	_leaves.name = "Clover"
	_leaves.mesh = _shared
	_leaves.material_override = _material
	_leaves.transform = _sway
	add_child(_leaves)

## The visitor is expressed in this node's coordinates. Invalid values simply
## turn off the local spill. The plant bends about its buried stem base.
func pose(seconds: float, breeze: float, wet: float, visitor: Vector3 = Vector3.INF, glow: float = 0.0) -> void:
	sway(seconds, breeze)
	light_at(wet, visitor, glow)


func sway(seconds: float, breeze: float) -> void:
	setup()
	var t := fposmod(seconds, 200.0*PI) if is_finite(seconds) else 0.0
	var wind := clampf(breeze, 0.0, 1.0) if is_finite(breeze) else 0.0
	var tilt := Vector3(sin(t*1.35 + 0.35)*0.023, 0.0, cos(t*1.04 + 0.8)*0.018)*wind
	_sway = Transform3D(Basis.from_euler(tilt), Vector3.ZERO)
	_leaves.transform = _sway


func light_at(wet:float, visitor:Vector3, glow:float, sky:float=1.) -> void:
	var daylight := clampf(sky,0.,1.) if is_finite(sky) else 0.
	if absf(daylight-_daylight)>.003:
		_daylight=daylight
		_material.set_shader_parameter(&"sunshine",daylight)
	var water := clampf(wet, 0.0, 1.0) if is_finite(wet) else 0.0
	var light := clampf(glow, 0.0, 1.0) if is_finite(glow) and visitor.is_finite() else 0.0
	if not is_equal_approx(water, _wet):
		_wet = water
		_material.set_shader_parameter(&"wet", water)
	if light > 0.0:
		_material.set_shader_parameter(&"visitor", _sway.inverse()*visitor)
	if not is_equal_approx(light, _light):
		_light = light
		_material.set_shader_parameter(&"glow", light)


# Only the tilt changes after modelling. Compute the underside and rest
# tangents once for the three identical blades.
func _prepare_contacts() -> void:
	if not _contacts.is_empty():return
	var n := _normal(0, 0.49, 0.0)
	var forward := Vector3.FORWARD.slide(n).normalized()
	_rest_basis = Basis(forward.cross(n).normalized(), n, -forward)
	_rest_point = _top(0, 0.49, 0.0)
	_contacts = PackedVector3Array([_under(0, .985, .7),_under(1, .985,-.68),_under(2,.985,.68)])

## A visitor faces local -Z. Its feet sit on the upper face of the low heart.
func footmark() -> Transform3D:
	_prepare_contacts()
	return _sway * Transform3D(_rest_basis, _rest_point + _rest_basis.y*0.0035)

## A rigid, unscaled frame for a resting visitor. Y is the leaf normal, -Z is
## forward turned by yaw about that normal. Apply the insect's size separately.
## The tiny lift allows for the raised midrib, and follows the leaf's sway.
func perch(yaw: float, size: float = 1.0) -> Transform3D:
	var angle := fposmod(yaw, TAU) if is_finite(yaw) else 0.0
	var scale_hint := clampf(size, 0.0, 1.0) if is_finite(size) else 1.0
	_prepare_contacts()
	var frame := _rest_basis * Basis(Vector3.UP, angle)
	var at := _rest_point + _rest_basis.y*(0.00185*scale_hint)
	return _sway * Transform3D(frame, at)

## These are contact points on the underside, not detached droplet centres.
func drops() -> PackedVector3Array:
	_prepare_contacts()
	return _sway * _contacts

func _axis(i: int) -> Vector3:
	var axis: Vector3 = LEAVES[i][0]
	return axis.normalized()

func _side(i: int) -> Vector3:
	var axis := _axis(i)
	return Vector3(-axis.z, 0.0, axis.x)

## t follows the midrib and u runs from one lip to the other. The last row
## dips at its centre to form the notch between the two rounded heart lobes.
func _top(i: int, t: float, u: float) -> Vector3:
	var s := clampf(t, 0.0, 1.0)
	var spec: Array = LEAVES[i]
	var width := maxf(0.018, pow(maxf(0.0, sin(PI*pow(s, 0.78)*0.82)), 0.65))
	var tip := pow(s, 5.0)
	var notch := 0.14*tip*exp(-u*u*7.0) + 0.055*tip*pow(absf(u), 4.0)
	var p := HUB + _axis(i)*(float(spec[1])*(s - notch))
	p += _side(i)*(u*float(spec[2])*width)
	var bell := sin(PI*s)
	p.y += float(spec[3])*s + float(spec[4])*bell
	p.y += (float(spec[5])*(u*u - 0.35) + float(spec[6])*u)*bell
	p.y -= float(spec[7])*pow(s, 5.0)
	if i == 0:
		# The low heart lies flatter under a resting visitor. Without this gentle
		# relaxation, its curved interior puts opposite soles on different levels
		# as the visitor turns. The stem, outer lobes and curled edge stay intact.
		var plane := LANDING_POINT.y + LANDING_SLOPE.x*(p.x - LANDING_POINT.x) \
			+ LANDING_SLOPE.y*(p.z - LANDING_POINT.z)
		var settle := 0.97*smoothstep(0.04, 0.13, s)*(1.0 - smoothstep(0.85, 0.97, s)) \
			* (1.0 - smoothstep(0.86, 0.995, absf(u)))
		p.y = lerpf(p.y, plane, settle)
	return p

func _normal(i: int, t: float, u: float) -> Vector3:
	var across := _top(i, t, u + 0.001) - _top(i, t, u - 0.001)
	var along := _top(i, minf(1.0, t + 0.001), u) - _top(i, maxf(0.0, t - 0.001), u)
	return across.cross(along).normalized()

func _thickness(t: float, u: float) -> float:
	return (0.019 + 0.013*sin(PI*clampf(t, 0.0, 1.0)))*(1.0 - 0.25*minf(1.0, u*u))

func _under(i: int, t: float, u: float) -> Vector3:
	return _top(i, t, u) - _normal(i, t, u)*_thickness(t, u)

func _leaf_colour(i: int, t: float, u: float, underside: bool) -> Color:
	if underside:
		return UNDER.lerp(LEAF_LIGHT, 0.12 + 0.17*t + 0.09*absf(u))
	var c := LEAF_MID.lerp(LEAF_LIGHT, 0.13 + 0.32*t + 0.17*pow(absf(u), 3.0))
	return c.lerp(LEAF_DARK, 0.16*(1.0 - t) + 0.08*(1.0 - absf(u)) + 0.025*float(i))

func _build() -> ArrayMesh:
	var form := CloverBlades.new()
	_stem(form)
	for i in 3:
		_leaf(form, i)
		_vein(form, i, 0.04, 0.91, 0.0, 12, 0.030)
		for branch in 6:
			var start := 0.18 + 0.18*floori(float(branch)/2.0)
			var side := -1.0 if branch % 2 == 0 else 1.0
			_vein(form, i, start, minf(0.94, start + 0.31), side*0.87, 5, 0.014)
	return form.mesh()

func _stem(form: CloverBlades) -> void:
	var first := form.points.size()
	const RINGS := 12
	const SIDES := 9
	for row in RINGS + 1:
		var t := float(row)/RINGS
		var p := _stem_at(t)
		var tangent := (_stem_at(minf(1.0, t + 0.001)) - _stem_at(maxf(0.0, t - 0.001))).normalized()
		var u := tangent.cross(Vector3.BACK).normalized()
		var v := tangent.cross(u).normalized()
		var radius := lerpf(0.028, 0.013, t)
		for col in SIDES + 1:
			var a := TAU*float(col)/SIDES
			var n := u*cos(a) + v*sin(a)
			var c := STEM_DARK.lerp(STEM_LIGHT, 0.36 + 0.30*t + 0.14*cos(a*3.0))
			form.vertex(p + n*radius, n, c)
	form.grid(first, RINGS, SIDES)

func _stem_at(t: float) -> Vector3:
	var s := 1.0 - t
	return Vector3(-0.23, -0.055, 0.14)*s*s*s + Vector3(-0.23, 0.17, 0.16)*3.0*s*s*t \
		+ Vector3(-0.12, 0.44, 0.10)*3.0*s*t*t + HUB*t*t*t

func _leaf(form: CloverBlades, i: int) -> void:
	for underside in 2:
		var first := form.points.size()
		for row in ROWS + 1:
			var t := float(row)/ROWS
			for col in COLS + 1:
				var u := 2.0*float(col)/COLS - 1.0
				var n := _normal(i, t, u)
				var p := _top(i, t, u)
				if underside == 1:
					p -= n*_thickness(t, u)
					n = -n
				form.vertex(p, n, _leaf_colour(i, t, u, underside == 1), Vector2(t,u))
		form.grid(first, ROWS, COLS)
	# A three-segment round lip joins the two faces around the entire heart.
	var edge := PackedVector2Array()
	for row in ROWS:
		edge.append(Vector2(float(row)/ROWS, -1.0))
	for col in COLS:
		edge.append(Vector2(1.0, 2.0*float(col)/COLS - 1.0))
	for row in ROWS:
		edge.append(Vector2(1.0 - float(row)/ROWS, 1.0))
	for col in COLS:
		edge.append(Vector2(0.0, 1.0 - 2.0*float(col)/COLS))
	var first := form.points.size()
	for j in edge.size() + 1:
		var at := j % edge.size()
		var uv := edge[at]
		var prev := edge[posmod(at - 1, edge.size())]
		var next := edge[(at + 1) % edge.size()]
		var n := _normal(i, uv.x, uv.y)
		var tangent := (_top(i, next.x, next.y) - _top(i, prev.x, prev.y)).normalized()
		var out := n.cross(tangent).normalized()
		var top := _top(i, uv.x, uv.y)
		var bottom := _under(i, uv.x, uv.y)
		var thick := _thickness(uv.x, uv.y)
		for ring in 4:
			var f := float(ring)/3.0
			var p := top.lerp(bottom, f) + out*(thick*0.46*sin(PI*f))
			var axis := (n*cos(PI*f) + out*sin(PI*f)).normalized()
			var c := _leaf_colour(i, uv.x, uv.y, false).lerp(UNDER, f*0.75)
			form.vertex(p, axis, c, uv)
	form.grid(first, edge.size(), 3)

## Narrow raised veins taper into the surface. They follow the actual folded
## leaf, including the curve of each lobe, rather than crossing above it.
func _vein(form: CloverBlades, i: int, start: float, finish: float, side: float, steps: int, width: float) -> void:
	var first := form.points.size()
	for row in steps + 1:
		var f := float(row)/steps
		var t := lerpf(start, finish, f)
		var u := side*pow(f, 0.83)
		var taper := maxf(0.08, 1.0 - f)*width
		for col in 3:
			var cross := float(col - 1)
			var v := u + cross*taper
			var n := _normal(i, t, v)
			var p := _top(i, t, v) + n*(0.00035 + (1.0 - absf(cross))*0.0018*(1.0 - f))
			var axis := (n + _side(i)*cross*0.26).normalized()
			var c := _leaf_colour(i, t, v, false).lerp(VEIN, (1.0 - absf(cross)*0.45)*0.48)
			form.vertex(p, axis, c, Vector2(t,v))
	form.grid(first, steps, 2)
