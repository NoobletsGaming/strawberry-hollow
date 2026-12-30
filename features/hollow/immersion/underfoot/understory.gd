extends Node3D
## Small seasonal traces on the front of the moss bank. The parent places this
## node at BANK.MARK. Roots are sampled from the bank's actual triangles.

const BANK := preload("res://features/hollow/immersion/rise.gd")

const SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float seconds = 0.0;
uniform float wind = 0.0;
uniform float hour = 12.0;
uniform float progress = 0.0;
uniform float season_index = 0.0;
varying float skin;
varying float pip;
varying vec3 pulp_at;
varying vec3 well;
void vertex() {
	pulp_at = VERTEX;
	well = vec3(CUSTOM0.xy * 2. - 1., CUSTOM0.z);
	vec3 root = vec3(UV.x, UV2.x, UV.y);
	skin = UV2.y < -0.5 && UV2.y > -1.5 ? 1.0 : 0.0;
	pip = UV2.y < -1.5 ? 1.0 : 0.0;
	float growth = mix(1.0, mix(0.88, 1.10, progress), min(1.0, abs(UV2.y)));
	VERTEX = root + (VERTEX - root) * growth;
	float sway = sin(seconds * 1.18 + root.x * 2.8 + root.z * 1.4 + hour * 0.12);
	VERTEX.x += COLOR.a * wind * 0.022 * sway;
	VERTEX.z += COLOR.a * wind * 0.012 * cos(seconds * 0.91 + root.x);
}
void fragment() {
	vec3 tint = vec3(1.0);
	if (season_index < 0.5) {
		tint = mix(vec3(0.95, 0.97, 0.89), vec3(1.04, 1.03, 0.92), progress);
	} else if (season_index < 1.5) {
		tint = mix(vec3(0.94, 0.96, 0.90), vec3(1.08, 1.00, 0.93), progress);
	} else if (season_index < 2.5) {
		tint = mix(vec3(1.02, 1.01, 0.98), vec3(0.88, 0.80, 0.72), progress);
	} else {
		tint = mix(vec3(0.94, 0.96, 0.98), vec3(1.07, 1.08, 1.10), progress);
	}
	// Summer blush advances on the same dates as the garden.
	float blush = smoothstep(0.0, 0.47, progress + 0.14*sin(3.9*UV.x));
	vec3 pale = vec3(0.78, 0.41, 0.13) * (0.53 + 0.56*COLOR.r);
	ALBEDO = mix(COLOR.rgb, pale, skin*(1.0-blush)*0.81) * tint;
	// Broad, quiet changes in ripeness follow the fruit through its growth
	// and sway. No screen-space texture is needed for the warm blush.
	if (skin > 0.5) {
		float blush_patch = 0.5
			+ 0.26*sin(dot(pulp_at, vec3(31.0, 18.0, -24.0)))
			+ 0.24*cos(dot(pulp_at, vec3(66.0, -47.0, 39.0)));
		vec3 warmth = mix(vec3(0.77, 0.71, 0.66), vec3(1.13, 1.01, 0.94), blush_patch);
		ALBEDO *= mix(vec3(1.0), warmth, 0.72);
		// Light catches the curved wall of each tiny cup. Its outer
		// triangles use exactly the same tint as the neighbouring skin.
		if (well.z > .0) {
			float reach = length(well.xy);
			float edge = smoothstep(.22,.69,reach) * (1.-smoothstep(.70,.97,reach));
			float roll = edge * (.60-.50*well.y);
			ALBEDO += vec3(.115,.061,.023)*roll*mix(.57,1.,blush);
		}
	}
	ROUGHNESS = mix(mix(0.87, 0.405, skin), 0.42, pip);
	SPECULAR = mix(mix(0.20, 0.38, skin), 0.32, pip);
	BACKLIGHT = COLOR.rgb * vec3(0.20, 0.06, 0.02) * skin;
}
"""

class Geometry:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var roots := PackedVector2Array()
	var settings := PackedVector2Array()
	var indices := PackedInt32Array()
	var wells := PackedInt32Array()

	func vertex(p: Vector3, n: Vector3, c: Color, root: Vector3, flex: float, growth: float) -> int:
		var i := vertices.size()
		vertices.append(p)
		normals.append(n)
		colors.append(Color(c.r, c.g, c.b, clampf(flex, 0.0, 1.0)).srgb_to_linear())
		roots.append(Vector2(root.x, root.z))
		settings.append(Vector2(root.y, growth))
		return i

	func quad(a: int, b: int, c: int, d: int) -> void:
		indices.append_array(PackedInt32Array([a, b, c, a, c, d]))

	func finish() -> ArrayMesh:
		var data: Array = []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = vertices
		data[Mesh.ARRAY_NORMAL] = normals
		data[Mesh.ARRAY_COLOR] = colors
		data[Mesh.ARRAY_TEX_UV] = roots
		data[Mesh.ARRAY_TEX_UV2] = settings
		data[Mesh.ARRAY_INDEX] = indices
		var flags := 0
		if not wells.is_empty():
			# One packed attribute only on the summer batch. The eight rim
			# points immediately precede their centre in _dent.
			var mapping := PackedByteArray()
			mapping.resize(vertices.size()*4)
			for centre in wells:
				for j in 9:
					var offset := (centre-8+j)*4
					var a := -3.*PI/4.+TAU*float(j)/8.
					mapping[offset] = 128 if j==8 else roundi(127.5+127.5*cos(a))
					mapping[offset+1] = 128 if j==8 else roundi(127.5+127.5*sin(a))
					mapping[offset+2] = 255 if j==8 else 0
			data[Mesh.ARRAY_CUSTOM0] = mapping
			flags = Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data, [], {}, flags)
		return result

var _meshes: Array[MeshInstance3D] = []
var _material: ShaderMaterial
var _season := 0
var _day := 0
# Meshes and shader code are immutable after construction. Each layer keeps
# its own material for season, time and wind.
static var _season_meshes: Array[ArrayMesh] = []
static var _shader: Shader


func setup() -> void:
	if not _meshes.is_empty():
		return
	if not _shader:
		_shader = Shader.new()
		_shader.code = SHADER
	_material = ShaderMaterial.new()
	_material.shader = _shader
	if _season_meshes.is_empty():
		var built: Array[ArrayMesh] = []
		for i in range(4):
			var g := Geometry.new()
			match i:
				0: _spring(g)
				1: _summer(g)
				2: _autumn(g)
				3: _winter(g)
			built.append(g.finish())
		_season_meshes = built
	for i in range(4):
		var mesh := MeshInstance3D.new()
		mesh.name = ["Fiddleheads", "WildPips", "FallenLeaves", "FrostSeeds"][i]
		mesh.mesh = _season_meshes[i]
		mesh.material_override = _material
		mesh.extra_cull_margin = 0.08
		add_child(mesh)
		_meshes.append(mesh)
	_apply_season()


func season(index: int, day_in_season: int) -> void:
	_season = posmod(index, 4)
	_day = clampi(day_in_season, 0, 20)
	_apply_season()


func _apply_season() -> void:
	for i in range(_meshes.size()):
		_meshes[i].visible = i == _season
	if _material:
		_material.set_shader_parameter("progress", float(_day) / 20.0)
		_material.set_shader_parameter("season_index", float(_season))


func advance(seconds: float, wind: float, hour: float) -> void:
	if not _material:
		return
	_material.set_shader_parameter("seconds", seconds if is_finite(seconds) else 0.0)
	_material.set_shader_parameter("wind", clampf(wind, 0.0, 1.0) if is_finite(wind) else 0.0)
	_material.set_shader_parameter("hour", clampf(hour, 0.0, 24.0) if is_finite(hour) else 12.0)


## Interpolate the same two triangles and diagonal used by rise.gd.
func _surface(x: float, z: float) -> Vector3:
	return BANK.sample_surface(x, z)


func _root(x: float, z: float) -> Vector3:
	return _surface(x, z) - Vector3.UP * 0.012


func _tube(g: Geometry, path: PackedVector3Array, radii: PackedFloat32Array, base: Color, tip: Color, root: Vector3, growth: float, sides: int = 6, flex_scale: float = 0.70) -> void:
	var first := g.vertices.size()
	for i in range(path.size()):
		var t := float(i) / float(path.size() - 1)
		var axis := (path[mini(i + 1, path.size() - 1)] - path[maxi(0, i - 1)]).normalized()
		var u := axis.cross(Vector3.BACK).normalized()
		if u.length_squared() < 0.1:
			u = axis.cross(Vector3.RIGHT).normalized()
		var v := u.cross(axis).normalized()
		for j in range(sides):
			var a := TAU * float(j) / sides
			var n := u * cos(a) + v * sin(a)
			g.vertex(path[i] + n * radii[i], n, base.lerp(tip, t), root, t * flex_scale, growth)
	for i in range(path.size() - 1):
		for j in range(sides):
			var a := first + i * sides + j
			var b := first + i * sides + (j + 1) % sides
			g.quad(a, b, b + sides, a + sides)


func _leaf(g: Geometry, root: Vector3, start: Vector3, axis: Vector3, length: float, width: float, lift: float, color: Color, growth: float, flex: float, base_flex: float = 0.0) -> void:
	var side := Vector3(-axis.z, 0.0, axis.x)
	const LENGTH := 6
	const WIDTH := 4
	for upper in [true, false]:
		var first := g.vertices.size()
		for i in range(LENGTH + 1):
			var t := float(i) / LENGTH
			var shape := pow(maxf(0.0, sin(PI * t)), 0.70)
			for j in range(WIDTH + 1):
				var u := 2.0 * float(j) / WIDTH - 1.0
				var p := start + axis * (length * t) + side * (width * shape * u)
				p.y += lift * t + 0.025 * sin(PI * t) + 0.012 * shape * (1.0 - u * u)
				if not upper:
					p.y -= 0.009 * shape * (1.0 - u * u)
				var n := (Vector3.UP - side * u * 0.38 - axis * 0.10).normalized()
				if not upper:
					n = -n
				var c := color.lerp(Color("c0a75b"), 0.10 * absf(u)) if upper else color.darkened(0.16)
				g.vertex(p, n, c, root, lerpf(base_flex, flex, t), growth)
		for i in range(LENGTH):
			for j in range(WIDTH):
				var a := first + i * (WIDTH + 1) + j
				var b := a + WIDTH + 1
				if upper:
					g.quad(a, b, b + 1, a + 1)
				else:
					g.quad(a, a + 1, b + 1, b)


func _oval(g: Geometry, center: Vector3, radii: Vector3, basis: Basis, color: Color, root: Vector3, growth: float, flex: float, sides: int = 8, rings: int = 5) -> void:
	var first := g.vertices.size()
	for i in range(rings + 1):
		var phi := -PI * 0.5 + PI * float(i) / rings
		for j in range(sides):
			var a := TAU * float(j) / sides
			var d := Vector3(cos(phi) * cos(a), sin(phi), cos(phi) * sin(a))
			var p := center + basis * (d * radii)
			var n := basis * Vector3(d.x / radii.x, d.y / radii.y, d.z / radii.z).normalized()
			g.vertex(p, n, color, root, flex, growth)
	for i in range(rings):
		for j in range(sides):
			var a := first + i * sides + j
			var b := first + i * sides + (j + 1) % sides
			g.quad(a, b, b + sides, a + sides)


# Fiddleheads unfold in little tiers. Each pair shares its attachment
# point and wind weight with a ring of the curved shoot.
func _pinna(g: Geometry, root: Vector3, start: Vector3, reach: Vector3, axis: Vector3, width: float,
		flex: float, warmth: float) -> void:
	var base := g.vertices.size()
	var along := reach.normalized()
	var across := axis.cross(along).normalized()
	var face := along.cross(across).normalized()
	const SCALE := [.07,.67,1.,.62,.08]
	const RINGS := [.0,.29,.65,.91,1.]
	var honey := Color("9fb347").lerp(Color("c2bc60"), warmth)
	for k in 5:
		var t: float = RINGS[k]
		var w: float = width*SCALE[k]
		var roll := t*t*width*.55
		var p := start + reach*t + face*roll
		var tangent := (reach + face*(width*1.1*t)).normalized()
		var pad := tangent.cross(across).normalized()
		for j in 3:
			var u := float(j)-1.
			var point := p+across*u*w - pad*(u*u*w*.42)
			var normal := (pad+across*u*.57).normalized()
			var pigment := Color("566a29").lerp(honey, t).darkened(absf(u)*.12)
			g.vertex(point,normal,pigment,root,flex+.06*t*t,1.)
	for k in 4:
		for j in 2:
			var a:=base+k*3+j
			g.quad(a,a+1,a+4,a+3)


func _wake_fern(g: Geometry, path: PackedVector3Array, root: Vector3, axis: Vector3, plant: int) -> void:
	var toward := Vector3(0.,.64,-.71).normalized()
	for i in range(1,5):
		var flex := float(i)*.70/float(path.size()-1)
		var t := float(i)*.25
		for side: float in [-1.,1.]:
			var slant := .43 + .16*sin(float(plant+i)*.85+side*.64)
			var spread := (axis*side).rotated(Vector3.UP,side*(.39-.1*t))
			var send := (spread + Vector3.UP*slant).normalized()
			var opening := .118-.067*t+.008*sin(1.4*plant+side)
			var width := .027-.010*t
			_pinna(g,root,path[i],send*opening,toward,width,flex,t)


func _spring(g: Geometry) -> void:
	var sites := PackedVector3Array([
		Vector3(-1.69, -0.92, 0.36), Vector3(-1.40, -1.12, 0.27),
		Vector3(-0.58, -0.76, 0.31), Vector3(-0.31, -1.03, 0.39),
		Vector3(0.82, -1.08, 0.37), Vector3(1.16, -0.79, 0.28)
	])
	for i in range(sites.size()):
		var site := sites[i]
		var root := _root(site.x, site.y)
		var angle := -0.45 + float(i % 3) * 0.47 + (PI if i % 2 else 0.0)
		var axis := Vector3(cos(angle), 0.0, sin(angle))
		var radius := 0.090 + float(i % 3) * 0.009
		var center := root + axis * 0.045 + Vector3.UP * site.z
		var start := center - Vector3.UP * radius
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		for j in range(6):
			var t := float(j) / 5.0
			path.append(root.bezier_interpolate(root + Vector3.UP * site.z * 0.58,
				start - axis * 0.065, start, t))
			radii.append(lerpf(0.020, 0.014, t))
		for j in range(1, 20):
			var t := float(j) / 19.0
			var a := -PI * 0.5 + TAU * 1.13 * t
			var r := lerpf(radius, 0.009, t)
			path.append(center + axis * (r * cos(a)) + Vector3.UP * (r * sin(a)))
			radii.append(lerpf(0.014, 0.006, t))
		_tube(g, path, radii, Color("596f2f"), Color("c2b859"), root, 1.0)
		_wake_fern(g,path,root,axis,i)
		_oval(g, path[-1], Vector3(0.010, 0.010, 0.010), Basis.IDENTITY,
			Color("c5b966"), root, 1.0, 0.70, 6, 3)
		for side in [-1.0, 1.0]:
			var dir := axis.rotated(Vector3.UP, float(side) * 0.91)
			_leaf(g, root, root + Vector3.UP * 0.025, dir, 0.13, 0.032, 0.082,
				Color("829149"), 1.0, 0.44)


# Each strawberry hangs from its cap. The root, stem tip, sepals and pips
# share the same anchor and wind displacement, even on the first small fruit.
# Columns are cap X/Z, height above the soil, then the offset to the buried root.
const FRUIT := [
	[Vector3(-1.52, .276, -.94), Vector2(-.195, .08)],
	[Vector3(-1.25, .313, -1.122), Vector2(-.166, -.093)],
	[Vector3(.414, .307, -.839), Vector2(.19, .048)],
	[Vector3(1.12, .275, -.94), Vector2(-.175, .083)],
]
const BANDS := 14
const AROUND := 18
const DIMPLE_DEPTH := 0.0044
const PIPS_PER_BERRY := 24
const STEM_SIDES := 6
const STEM_STEPS := 14


func _stem_controls(site: int, root: Vector3, cap: Vector3) -> PackedVector3Array:
	# The second stalk arches behind its own fruit. Its original straight rise
	# passes in front of the neighbouring berry from the path's viewing side.
	var first := root + Vector3.UP * ((cap.y - root.y) * 0.90)
	var second := cap + Vector3.UP * 0.135
	if site == 1:
		first = cap + Vector3(0.12, -0.035, 0.22)
		second = cap + Vector3(0.08, 0.10, 0.14)
	return PackedVector3Array([root, first, second, cap - Vector3.UP * 0.003])


func _summer(g: Geometry) -> void:
	for site in FRUIT.size():
		var spot: Vector3 = FRUIT[site][0]
		var offset: Vector2 = FRUIT[site][1]
		var root := _root(spot.x+offset.x, spot.z+offset.y)
		var cap := _surface(spot.x, spot.z)+Vector3.UP*spot.y
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		var controls := _stem_controls(site, root, cap)
		for j in range(STEM_STEPS + 1):
			var t := float(j)/float(STEM_STEPS)
			path.append(controls[0].bezier_interpolate(controls[1], controls[2], controls[3], t))
			radii.append(lerpf(.013, .0065, t))
		_tube(g, path, radii, Color("586e2b"), Color("99a748"), root, 1., STEM_SIDES)
		_berry(g,cap,root,site)
		for leaf in 5:
			var a := 1.79*site + TAU*leaf/5.
			_sepal(g,cap,root,a,leaf,site)


## The upper shoulder of the berry, sampled in the cap's horizontal plane.
## This lets each sepal lie against the fruit rather than cut through it.
func _crown_y(site: int, offset: Vector2) -> float:
	var radius := offset.length()
	if radius < 0.00001:
		return 0.0
	var col := (atan2(offset.y, offset.x) - 0.81*site)*float(AROUND)/TAU
	# The search varies only latitude. Keep the exact angular terms used by
	# _berry_point outside the loop, including its small sideways lean.
	var angle := TAU*col/float(AROUND) + 0.81*site
	var ca := cos(angle)
	var sa := sin(angle)
	var ripple := _berry_ripple(angle, site)
	var zlean := 0.003*sin(1.7*site)
	var low := float(BANDS)*0.5
	var high := float(BANDS)
	for iteration in 12:
		var mid := (low + high)*0.5
		var phi := PI*(mid/float(BANDS) - 0.5)
		var h := sin(phi)
		var c := cos(phi)
		var r := 0.083*c*(0.89 + 0.25*h)
		r *= 1.0 + c*ripple
		var lean := (1.0 - h)*(1.0 - h)*0.25
		var p := Vector2(r*ca + 0.004*lean, r*sa + zlean*lean)
		if p.length() > radius:
			low = mid
		else:
			high = mid
	return _berry_point(Vector3.ZERO, site, col, (low + high)*0.5).y

func _sepal_point(cap: Vector3, site: int, a: float, index: int, t: float, u: float) -> Vector3:
	var axis := Vector2(cos(a), sin(a))
	var side := Vector2(-axis.y, axis.x)
	var reach := 0.059 + 0.007*sin(2.1*index + a) + 0.0015*sin(3.0*a - index)
	var arch := sin(PI*t)
	# A broad shoulder rolls around the berry; the last third turns its
	# margins up. The asymmetrical fold keeps the five leaves from reading
	# as a flat star while the tips still rest against the skin.
	var width := 0.001 + 0.0248*pow(maxf(0.,sin(PI*pow(t,.89))),.57)*(1. - .24*t)
	var bend := (0.004*sin(2.3*a + index)*t*t + 0.0015*arch*sin(a - index))
	var offset := axis*(reach*(t - 0.028*pow(t, 5.0))) + side*(width*u + bend)
	var lift := -0.0036*pow(1.0 - t, 4.0) + (0.0061 + 0.0015*sin(a))*arch + 0.0012*pow(t, 4.0)
	var roll := -0.263 + 0.603*smoothstep(0.54,0.96,t)
	lift += width*arch*(roll*u*u + 0.13*u*sin(1.7*a + index + 2.0*t))
	return cap + Vector3(offset.x, _crown_y(site, offset) + lift, offset.y)

func _sepal(g: Geometry, cap: Vector3, root: Vector3, a: float, index: int, site: int) -> void:
	var first := g.vertices.size()
	var points := PackedVector3Array()
	# Broad, overlapping shoulders narrow into tips that rest on the skin.
	for i in 8:
		for j in 3:
			points.append(_sepal_point(cap, site, a, index, float(i)/7.0, float(j) - 1.0))
	for i in 8:
		for j in 3:
			var along := points[mini(i + 1, 7)*3 + j] - points[maxi(i - 1, 0)*3 + j]
			var across := points[i*3 + mini(j + 1, 2)] - points[i*3 + maxi(j - 1, 0)]
			var normal := across.cross(along).normalized()
			if normal.y < 0.0:
				normal = -normal
			var t := float(i)/7.0
			# Round the cut edge in its own across direction. The turn follows
			# the side of each leaf and opens again on the way to the point.
			var tip := sin(PI*t)
			var lip := across.slide(normal).normalized()*float(j - 1)
			normal=(normal+lip*tip*.41).normalized()
			var vein := .035*sin(a*3.1 - t)
			var pigment := Color("465f21").lerp(Color("b2b844"),.12+.42*t+.08*tip+vein)
			if j == 1:
				pigment = pigment.lerp(Color("c4b859"),.16+.14*tip)
			else:
				pigment = pigment.lerp(Color("d8b953"),.17*smoothstep(.49,.84,t))
			g.vertex(points[i*3 + j], normal, pigment, root, 0.70, 1.0)
	for i in 7:
		for j in 2:
			var k := first + i*3 + j
			g.quad(k, k + 3, k + 4, k + 1)


## Continuous berry surface, with fuller lower cheeks and a softly uneven
## shoulder. Column and row may be fractional for the seed-bed patches.
func _berry_point(cap: Vector3, site: int, col: float, row: float) -> Vector3:
	var phi := PI * (row / float(BANDS) - 0.5)
	var h := sin(phi)
	var a := TAU * col / float(AROUND) + 0.81 * site
	var r := 0.083 * cos(phi) * (0.89 + 0.25 * h)
	r *= 1.0 + cos(phi) * (0.014 * cos(3.0*a + site) + 0.008 * cos(5.0*a - site))
	var y := 0.087 * (h - 1.0) + 0.008 * (1.0 - pow(maxf(h, 0.0), 6.0))
	var lean := (1.0 - h) * (1.0 - h) * 0.25
	return cap + Vector3(r*cos(a) + 0.004*lean, y, r*sin(a) + 0.003*sin(1.7*site)*lean)


# The same radius modulation as _berry_point, shared by the crown search
# and the finite-difference normal samples.
func _berry_ripple(angle: float, site: int) -> float:
	return 0.014*cos(3.0*angle + site) + 0.008*cos(5.0*angle - site)


func _berry_frame_point(cap: Vector3, h: float, c: float, ca: float, sa: float,
		ripple: float, zlean: float) -> Vector3:
	var r := 0.083*c*(0.89 + 0.25*h)
	r *= 1.0 + c*ripple
	var y := 0.087*(h - 1.0) + 0.008*(1.0 - pow(maxf(h, 0.0), 6.0))
	var lean := (1.0 - h)*(1.0 - h)*0.25
	return cap + Vector3(r*ca + 0.004*lean, y, r*sa + zlean*lean)


func _berry_normal(cap: Vector3, site: int, col: float, row: float) -> Vector3:
	if row < 0.001:
		return Vector3.DOWN
	if row > float(BANDS) - 0.001:
		return Vector3.UP
	# Keep the original 0.001 finite difference and Vector3 rounding. The
	# latitude pair shares an angle; the angular pair shares a latitude.
	var angle := TAU*col/float(AROUND) + 0.81*site
	var ca := cos(angle)
	var sa := sin(angle)
	var ripple := _berry_ripple(angle, site)
	var zlean := 0.003*sin(1.7*site)
	var phi_hi := PI*(minf(float(BANDS), row + 0.001)/float(BANDS) - 0.5)
	var phi_lo := PI*(maxf(0.0, row - 0.001)/float(BANDS) - 0.5)
	var along := _berry_frame_point(cap, sin(phi_hi), cos(phi_hi), ca, sa, ripple, zlean) \
		- _berry_frame_point(cap, sin(phi_lo), cos(phi_lo), ca, sa, ripple, zlean)
	var phi := PI*(row/float(BANDS) - 0.5)
	var h := sin(phi)
	var c := cos(phi)
	var angle_hi := TAU*(col + 0.001)/float(AROUND) + 0.81*site
	var angle_lo := TAU*(col - 0.001)/float(AROUND) + 0.81*site
	var around := _berry_frame_point(cap, h, c, cos(angle_hi), sin(angle_hi), _berry_ripple(angle_hi, site), zlean) \
		- _berry_frame_point(cap, h, c, cos(angle_lo), sin(angle_lo), _berry_ripple(angle_lo, site), zlean)
	return along.cross(around).normalized()

func _berry_color(site: int, col: float, row: float) -> Color:
	var h := sin(PI * (row / float(BANDS) - 0.5))
	var a := TAU * col / float(AROUND) + 0.81 * site
	var blush := clampf(0.48 + 0.34*h + 0.060*sin(2.0*a + site) + 0.025*cos(5.0*a - site), 0.0, 1.0)
	# Red flesh deepens immediately under the cap. The lean and the
	# blush move with the same growth anchor as the seeds.
	var c := Color("931f17").lerp(Color("de4624"),blush)
	var shade := smoothstep(.48,.92,h)
	return c.lerp(Color("711d18"),shade*(.37+.11*cos(5.*(a-1.79*site))))


## Stagger the achenes around the body, leaving open skin between them.
## Each key is a skin cell and its value is the seed's position inside it.
func _pip_cells(site: int) -> Dictionary:
	var cells := {}
	# Keep most seeds on the visible body, away from the calyx-covered crown.
	var rows := [2, 4, 6, 8, 10]
	var counts := [2, 4, 6, 6, 6]
	for stripe in rows.size():
		for j in int(counts[stripe]):
			var col := posmod(roundi(float(j)*AROUND/float(counts[stripe]) + 2.47*stripe + 0.89*site), AROUND)
			var uv := Vector2(0.5 + 0.12*sin(2.1*j + 1.7*stripe + site),
				0.5 + 0.12*cos(1.3*j - 2.1*stripe + site))
			cells[Vector2i(col, rows[stripe])] = uv
	return cells


func _berry(g: Geometry, cap: Vector3, root: Vector3, site: int) -> void:
	var first := g.vertices.size()
	var cells := _pip_cells(site)
	for row in BANDS + 1:
		for col in AROUND:
			var p := _berry_point(cap, site, col, row)
			var n := _berry_normal(cap, site, col, row)
			# -1 marks skin, -2 marks achenes. Both share the stem's growth and wind.
			g.vertex(p, n, _berry_color(site, col, row), root, 0.70, -1.0)
	for row in BANDS:
		for col in AROUND:
			var k := first + row*AROUND + col
			var q := first + row*AROUND + (col + 1)%AROUND
			var key := Vector2i(col, row)
			if cells.has(key):
				_dent(g, cap, root, site, col, row, cells[key], [k, q, q + AROUND, k + AROUND])
			else:
				if row > 0:
					g.indices.append_array(PackedInt32Array([k, q, q + AROUND]))
				if row < BANDS - 1:
					g.indices.append_array(PackedInt32Array([k, q + AROUND, k + AROUND]))


func _dent(g: Geometry, cap: Vector3, root: Vector3, site: int, col: int, row: int,
		uv: Vector2, corners: Array) -> void:
	# An eight-sided, gently sloping cup is stitched to the four original
	# cell corners. Shared outer edges stay exactly on the neighbouring skin.
	var center := _berry_point(cap, site, col + uv.x, row + uv.y)
	var normal := _berry_normal(cap, site, col + uv.x, row + uv.y)
	var ring := PackedInt32Array()
	for j in 8:
		var a := -3.0*PI/4.0 + TAU*float(j)/8.0
		# The cup follows the long axis of the achene. Both radii remain
		# inside its cell, including the maximum stagger of the seed.
		var t := uv + Vector2(cos(a)*.353,sin(a)*.345)
		var p := _berry_point(cap, site, col + t.x, row + t.y)
		var n := _berry_normal(cap, site, col + t.x, row + t.y)
		var radial := (p - center).slide(n).normalized()
		p -= n * (DIMPLE_DEPTH * 0.19)
		n = (n - radial*.045).normalized()
		var rim := _berry_color(site,col+t.x,row+t.y)
		ring.append(g.vertex(p,n,rim,root,.70,-1.))
	var inset := center - normal*DIMPLE_DEPTH
	var dark := _berry_color(site, col + uv.x, row + uv.y).lerp(Color("701413"),.74)
	var bottom := g.vertex(inset, normal, dark, root, 0.70, -1.0)
	g.wells.append(bottom)
	for j in 4:
		var a: int = corners[j]
		var b: int = corners[(j + 1)%4]
		var start := ring[2*j]
		var mid := ring[2*j + 1]
		var end := ring[(2*j + 2)%8]
		g.indices.append_array(PackedInt32Array([a, b, mid, a, mid, start, b, end, mid,
			start, mid, bottom, mid, end, bottom]))
	_pip(g, inset + normal*0.00055, normal, root, site, col, row)


func _pip(g: Geometry, center: Vector3, normal: Vector3, root: Vector3, site: int, col: int, row: int) -> void:
	var up := Vector3.UP.slide(normal).normalized()
	var side := up.cross(normal).normalized()
	up = (up + side*(0.17*sin(1.9*col + row + site))).normalized()
	side = up.cross(normal).normalized()
	var variation := sin(float(2*col + 3*row + site))
	var length := 0.00595 + 0.00025*variation
	var width := 0.00303 + .00016*variation
	var thickness := .00223 + .00009*variation
	var colour := Color("c49a52").lerp(Color("ebc87d"), 0.44 + 0.20*variation)
	# Two oval sections round the long profile. A forward ridge and two
	# tucked side points per section retain the original eight vertices.
	var bottom := g.vertex(center - up*length, -up, colour.darkened(0.10), root, 0.70, -2.0)
	var first := g.vertices.size()
	for t: float in [-.49,.37]:
		var shape := sqrt(1.0 - t*t)*(1.+.14*t)
		for section: Vector2 in [Vector2(0.0, 1.0), Vector2(0.8660254, -0.5), Vector2(-0.8660254, -0.5)]:
			var u := section.x*shape
			var v := section.y*shape
			var p := center + up*(length*t) + side*(width*u) + normal*(thickness*v)
			var n := (up*(t/length) + side*(u/width) + normal*(v/thickness)).normalized()
			g.vertex(p, n, colour, root, 0.70, -2.0)
	var top := g.vertex(center + up*length, up, colour, root, 0.70, -2.0)
	for j in 3:
		var k := (j + 1)%3
		var lo := first + j
		var next_lo := first + k
		var hi := first + 3 + j
		var next_hi := first + 3 + k
		g.indices.append_array(PackedInt32Array([bottom, lo, next_lo,
			lo, next_hi, next_lo, lo, hi, next_hi, hi, top, next_hi]))

func _autumn(g: Geometry) -> void:
	var sites := PackedVector3Array([
		Vector3(-1.73, -0.88, 0.21), Vector3(-1.35, -1.13, 0.25),
		Vector3(-1.06, -0.70, 0.18), Vector3(-0.50, -1.05, 0.24),
		Vector3(-0.12, -0.79, 0.19), Vector3(0.38, -1.13, 0.22),
		Vector3(0.76, -0.75, 0.20), Vector3(1.24, -1.05, 0.25), Vector3(1.61, -0.75, 0.19)
	])
	var palette := [Color("b77536"), Color("aa6435"), Color("b89143"), Color("9b5833")]
	for i in range(sites.size()):
		var site := sites[i]
		var root := _root(site.x, site.y)
		var a := float(i) * 2.399 + 0.38
		var axis := Vector3(cos(a), 0.0, sin(a))
		var reach := Vector3(clampf(root.x + axis.x * site.z, -1.89, 1.85) - root.x, 0.0,
			clampf(root.z + axis.z * site.z, -1.25, -0.44) - root.z)
		_fallen(g, root, reach.normalized(), reach.length(), 0.056 + 0.009 * float(i % 3), palette[i % 4])


func _fallen(g: Geometry, root: Vector3, axis: Vector3, length: float, width: float, color: Color) -> void:
	var side := Vector3(-axis.z, 0.0, axis.x)
	var mid := PackedVector3Array()
	var radii := PackedFloat32Array()
	var first := g.vertices.size()
	for i in range(7):
		var t := float(i) / 6.0
		var shape := pow(maxf(0.0, sin(PI * t)), 0.72)
		for j in range(5):
			var u := float(j) * 0.5 - 1.0
			var xz := root + axis * (length * t) + side * (width * shape * u)
			var p := _surface(xz.x, xz.z)
			p.y += 0.005 + 0.014 * shape * (1.0 - u * u) + 0.035 * t * t * t
			var n := (Vector3.UP - side * (u * 0.27) - axis * 0.08).normalized()
			g.vertex(p, n, color.lerp(Color("c5a45c"), 0.19 * absf(u)), root, 0.0, 0.0)
			if j == 2 and i > 0:
				mid.append(p + Vector3.UP * 0.002)
				radii.append(lerpf(0.006, 0.0015, t))
	for i in range(6):
		for j in range(4):
			var a := first + i * 5 + j
			g.quad(a, a + 5, a + 6, a + 1)
	_tube(g, mid, radii, Color("80562e"), Color("c0a45d"), root, 0.0, 5, 0.0)


func _winter(g: Geometry) -> void:
	var sites := PackedVector3Array([
		Vector3(-1.69, -0.90, 0.29), Vector3(-1.39, -1.13, 0.23),
		Vector3(-0.50, -0.81, 0.27), Vector3(-0.16, -1.07, 0.34),
		Vector3(0.80, -1.09, 0.31), Vector3(1.25, -0.79, 0.24)
	])
	for i in range(sites.size()):
		var site := sites[i]
		var root := _root(site.x, site.y)
		var a := float(i) * 1.7 + 0.45
		var dir := Vector3(cos(a), 0.0, sin(a))
		var tip := root + dir * 0.066 + Vector3.UP * site.z
		var path := PackedVector3Array()
		var rs := PackedFloat32Array()
		for j in range(6):
			var t := float(j) / 5.0
			path.append(root.bezier_interpolate(root + Vector3.UP * site.z * 0.45,
				tip - dir * 0.045, tip, t))
			rs.append(lerpf(0.014, 0.008, t))
		_tube(g, path, rs, Color("7c7544"), Color("b4ab7d"), root, 0.35)
		var basis := Basis(Quaternion(Vector3.UP, (Vector3.UP + dir * 0.34).normalized()))
		_oval(g, tip + Vector3.UP * 0.038, Vector3(0.030, 0.062, 0.029), basis,
			Color("93855a"), root, 0.35, 0.70, 8, 5)
		_oval(g, tip + Vector3.UP * 0.072, Vector3(0.024, 0.026, 0.023), basis,
			Color("c2c3a3"), root, 0.35, 0.70, 8, 4)
		for leaf in [-1.0, 1.0]:
			_leaf(g, root, root + Vector3.UP * 0.027, dir.rotated(Vector3.UP, float(leaf) * 0.85),
				0.12, 0.025, 0.06, Color("918650"), 0.35, 0.40)
