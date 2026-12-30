extends Node3D
## A three-leaf clover, rooted in the moss. The mesh and the two attachment
## queries share the same surface and the same gentle, root-centred sway.

const SURFACE := preload("res://features/hollow/immersion/lantern/leafbed.gdshader")
const HUB := Vector3(-0.005, 0.455, 0.055)
const ROWS := 17
const COLS := 16
const STEM_DARK := Color("516f2c")
const STEM_LIGHT := Color("89a842")
const LEAF_DARK := Color("407022")
const LEAF_MID := Color("678f2e")
const LEAF_LIGHT := Color("a9c244")
const UNDER := Color("557a26")
# Tangent plane at the centre of the low heart's resting area. The broad
# interior relaxes towards this plane while the lip keeps its full turn.
const LANDING_POINT := Vector3(-0.01163046, 0.46276741, -0.13444169)
const LANDING_SLOPE := Vector2(0.02639268, 0.05935812)
# Grow the first leaflet between its stationary midrib and its rolled
# edge. Even at the end of a turn the firefly stands on the flat part.
const TOE_ROOM := 0.036
const TURN := 0.704

# Axis, length, half-width, rise, bow, fold, roll and curl. The lower
# heart forms a shelf. The other two open towards the canopy, leaving
# space between the leaves beyond their common stalk.
const LEAVES := [
	[Vector3(-0.035, 0, -1), 0.39, 0.165, 0.0, 0.0, 0.0, 0.0, 0.0],
	[Vector3(-0.93, 0, 0.39), 0.442, 0.194, 0.168, 0.039, 0.038, -0.017, 0.013],
	[Vector3(0.93, 0, 0.37), 0.433, 0.196, 0.206, 0.029, 0.035, 0.014, -0.006],
]

static var _shared: ArrayMesh
static var _rest_basis := Basis.IDENTITY
static var _rest_point := Vector3.ZERO
static var _contacts := PackedVector3Array()
var _wet := -.1
var _light := -.1
var _daylight := -.1
var _rime := .0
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


func light_at(wet:float, visitor:Vector3, glow:float, sky:float=1., frost:float=.0) -> void:
	var edge := clampf(frost,.0,1.) if is_finite(frost) else .0
	if absf(edge-_rime)>.002 or (edge==.0 and _rime!=.0):
		_rime=edge
		_material.set_shader_parameter(&"edge_frost",edge)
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

# Hermite shoulder and a swept tip. At either far corner the tangent
# along the outside matches the turn into the lobe. Both petioles stay
# slender at the junction so they do not cut across the next heart.
func _width(i: int, t: float) -> float:
	if t < 0.61:
		var d := t / 0.61
		var slope := 2.28 if i == 0 else 1.62
		return 0.018 + 0.982*d*d*(3.0-2.0*d) + slope*d*(1.0-d)*(1.0-d)
	return 1.0 - 0.18*pow((t-0.61)/0.39, 2.35)


func _top(i: int, t: float, u: float) -> Vector3:
	var s := clampf(t, 0.0, 1.0)
	var spec: Array = LEAVES[i]
	var along := s - smoothstep(0.56, 1.0, s)*(0.106*exp(-8.9*u*u) + 0.145*pow(absf(u), 4.5))
	var lateral := u*_width(i, s)
	var p := HUB + _axis(i)*(float(spec[1])*along) + _side(i)*(lateral*float(spec[2]))
	if i == 0:
		# Keep a landing plane through the first two thirds. The outer
		# blade turns through a real arc, exposing the underside on one
		# side while the far lobe still drains toward the droplet.
		var radius := 0.057 + 0.073*smoothstep(-0.68, 0.64, lateral)
		var shelf := TOE_ROOM*smoothstep(0.495, TURN, along)
		var arc := maxf(0.0, along-TURN)*float(spec[1])
		var angle := arc/radius
		p += _axis(i)*(shelf + radius*sin(angle) - arc)
		var plane := LANDING_POINT.y + LANDING_SLOPE.x*(p.x-LANDING_POINT.x) \
				+ LANDING_SLOPE.y*(p.z-LANDING_POINT.z)
		var lift := smoothstep(0.79, 1.02, absf(lateral))
		var overhang := radius*(1.0-cos(angle))
		p.y = lerpf(HUB.y,plane,smoothstep(0.0,0.13,s)) + 0.013*lift - overhang
	else:
		p.y += float(spec[3])*along + float(spec[4])*sin(PI*along)
		p.y += float(spec[5])*lateral*lateral*(1.18-0.68*along) + float(spec[6])*lateral
		p.y -= float(spec[7])*pow(maxf(0.0, along), 4.0)
		# Two different folds across the rising leaves. Follow the
		# midrib so a point of light can travel the length of the bend.
		# The crown rolls back to the ordinary blade before the last
		# shoulder. Otherwise its lower skin crosses itself at both tips.
		var basin := sin(PI*s)*smoothstep(0.0,0.3,s)*(1.0-smoothstep(0.60,1.0,s))
		p.y -= (0.009 if i==1 else 0.012)*basin*exp(-3.4*lateral*lateral)
		p.y += 0.009*basin*smoothstep(0.65,1.04,absf(lateral))
	return p


func _normal(i: int, t: float, u: float) -> Vector3:
	var across := _top(i, t, u + 0.001) - _top(i, t, u - 0.001)
	var along := _top(i, minf(1.0, t + 0.001), u) - _top(i, maxf(0.0, t - 0.001), u)
	return across.cross(along).normalized()

func _thickness(t: float, u: float) -> float:
	return (0.023 + 0.022*pow(maxf(0.,sin(PI*clampf(t, 0.0, 1.0))),.85))*(1.0 - 0.18*minf(1.0, u*u))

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
		var radius := lerpf(0.028, 0.013, t) - 0.005*smoothstep(0.82, 1.0, t)
		for col in SIDES + 1:
			var a := TAU*float(col)/SIDES
			var n := u*cos(a) + v*sin(a)
			var c := STEM_DARK.lerp(STEM_LIGHT, 0.36 + 0.30*t + 0.14*cos(a*3.0))
			form.vertex(p + n*radius, n, c)
	form.grid(first, RINGS, SIDES)

func _stem_at(t: float) -> Vector3:
	var s := 1.0 - t
	return Vector3(-0.23, -0.055, 0.14)*s*s*s + Vector3(-0.23, 0.17, 0.16)*3.0*s*s*t \
		+ Vector3(-0.12, 0.427, 0.10)*3.0*s*t*t + (HUB + Vector3.DOWN*0.014)*t*t*t

func _leaf(form: CloverBlades, i: int) -> void:
	var start := form.points.size()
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
	# Reuse the true top and bottom vertices, even around the inward fold.
	# Computing a second outline from rounded UVs can leave thin cracks.
	const STRIDE := COLS+1
	const SKIN := STRIDE*(ROWS+1)
	var edge := PackedInt32Array()
	for row in ROWS:
		edge.append(start+row*STRIDE)
	for col in COLS:
		edge.append(start+ROWS*STRIDE+col)
	for row in ROWS:
		edge.append(start+(ROWS-row)*STRIDE+COLS)
	for col in COLS:
		edge.append(start+COLS-col)
	var rim := PackedInt32Array()
	for j in edge.size():
		var at := edge[j]
		var prev := edge[posmod(j-1,edge.size())]
		var next := edge[(j+1)%edge.size()]
		var n := form.normals[at]
		var tangent := (form.points[next]-form.points[prev]).normalized()
		var out := n.cross(tangent).normalized()
		var top := form.points[at]
		var bottom := form.points[at+SKIN]
		var bulge := top.distance_to(bottom)*0.46
		rim.append(at)
		for ring in [1,2]:
			var f := float(ring)/3.0
			var p := top.lerp(bottom, f) + out*(bulge*sin(PI*f))
			var axis := (n*cos(PI*f) + out*sin(PI*f)).normalized()
			var c := form.colours[at].lerp(form.colours[at+SKIN], f)
			rim.append(form.points.size())
			form.vertex(p, axis, c, form.veins[at])
		rim.append(at+SKIN)
	for j in edge.size():
		var a := j*4
		var b := ((j+1)%edge.size())*4
		for s in 3:
			form.triangle(rim[a+s], rim[b+s], rim[a+s+1])
			form.triangle(rim[a+s+1], rim[b+s], rim[b+s+1])
