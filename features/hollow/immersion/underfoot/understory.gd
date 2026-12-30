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
void vertex() {
	vec3 root = vec3(UV.x, UV2.x, UV.y);
	skin = max(0.0, -UV2.y);
	float growth = mix(1.0, mix(0.88, 1.10, progress), abs(UV2.y));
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
	ROUGHNESS = mix(0.87, 0.51, skin);
	SPECULAR = mix(0.20, 0.34, skin);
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
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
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
		_tube(g, path, radii, Color("657339"), Color("b2aa58"), root, 1.0)
		_oval(g, path[-1], Vector3(0.010, 0.010, 0.010), Basis.IDENTITY,
			Color("b4aa5c"), root, 1.0, 0.70, 6, 3)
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
const BANDS := 12
const AROUND := 20


func _summer(g: Geometry) -> void:
	for site in FRUIT.size():
		var spot: Vector3 = FRUIT[site][0]
		var offset: Vector2 = FRUIT[site][1]
		var root := _root(spot.x+offset.x, spot.z+offset.y)
		var cap := _surface(spot.x, spot.z)+Vector3.UP*spot.y
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		for j in range(11):
			var t := float(j)/10.
			path.append(root.bezier_interpolate(root+Vector3.UP*(cap.y-root.y),
					cap+Vector3.UP*.172, cap-Vector3.UP*.003, t))
			radii.append(lerpf(.013, .0065, t))
		_tube(g, path, radii, Color("586e2b"), Color("99a748"), root, 1.)
		_berry(g,cap,root,site)
		for leaf in 5:
			var a := 1.79*site + TAU*leaf/5.
			_sepal(g,cap,root,a,leaf)


func _sepal(g: Geometry, cap: Vector3, root: Vector3, a: float, index: int) -> void:
	var first := g.vertices.size()
	var axis := Vector3(cos(a), .0, sin(a))
	var side := Vector3(-axis.z, .0, axis.x)
	var reach := .064+.007*sin(3.7*index+a)
	var curl := .013+.006*cos(1.87*index-a)
	for i in 7:
		var t := float(i)/6.
		var width := .002+.018*pow(maxf(0.,sin(PI*t)),.80)*(1.-.22*t)
		var down := .018+.015*sin(1.9*a)
		var centre := cap+axis*(reach*t)+Vector3.UP*(.017*sin(PI*t)-down*t*t+curl*t*t*t*t-.004)
		var slope := (.017*PI*cos(PI*t)-2.*down*t+4.*curl*t*t*t)/reach
		for j in 5:
			var u := float(j)*.5-1.
			var at := centre+side*(width*u)+Vector3.UP*(.24*width*u*u)
			var normal := (Vector3.UP-side*(.48*u)-axis*slope).normalized()
			var pigment := Color("62812e").lerp(Color("a4b549"),.13+.43*t+.24*absf(u))
			if j==2:
				pigment=pigment.lerp(Color("bbc755"),.27)
			g.vertex(at,normal,pigment,root,.70,1.)
	for i in 6:
		for j in 4:
			var k := first+i*5+j
			g.quad(k,k+5,k+6,k+1)


func _berry(g: Geometry, cap: Vector3, root: Vector3, site: int) -> void:
	var first := g.vertices.size()
	for row in BANDS+1:
		var phi := PI*(float(row)/BANDS-.5)
		var h := sin(phi)
		var r := cos(phi)*(.81+.31*h)
		var y := .087*(h-1.)+.008*(1.-pow(maxf(h,0.),6.))
		var dy := (.087-.048*pow(maxf(h,0.),5.))*cos(phi)
		var dr := .081*(-h*(.81+.31*h)+.31*cos(phi)*cos(phi))
		for col in AROUND:
			var a := TAU*float(col)/AROUND+.81*site
			var spoke := Vector3(cos(a),0.,sin(a))
			var p := cap+Vector3.UP*y+spoke*(.081*r)
			var n := (spoke*dy-Vector3.UP*dr).normalized()
			var c := Color("ad2c29").lerp(Color("ef5636"),.53+.44*h+.03*sin(3.*a))
			c = c.lerp(Color("9c4022"), .56*smoothstep(.62,1.,h))
			# Negative growth marks the skin for ripening. Its magnitude is
			# still one, so every piece moves with the stem in the wind.
			g.vertex(p,n,c,root,.70,-1.)
	for row in BANDS:
		for col in AROUND:
			var k := first + row*AROUND + col
			var q := first + row*AROUND + (col+1)%AROUND
			if row>0:
				g.indices.append_array(PackedInt32Array([k,q,q+AROUND]))
			if row<BANDS-1:
				g.indices.append_array(PackedInt32Array([k,q+AROUND,k+AROUND]))
	# Seat each golden pip in a real vertex on the curved shoulder.
	for stripe in 4:
		var row := 3+2*stripe
		var count := mini(3+stripe,5)
		for j in count:
			var col := posmod(roundi(float(j)*AROUND/count)+stripe*2,AROUND)
			var k := first+row*AROUND+col
			var n := g.normals[k]
			var across := Vector3(n.z,0.,-n.x).normalized()
			var up := across.cross(n).normalized()
			var axes := Basis(across,n,up)
			var colour := Color("e8a746").lerp(Color("ffe093"),.21+.19*sin(col+site))
			g.colors[k] = Color(.32,.026,.012,.70)
			_oval(g,g.vertices[k]-n*.0006,Vector3(.0038,.0032,.0066),
					axes,colour,root,1.,.70,6,3)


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
