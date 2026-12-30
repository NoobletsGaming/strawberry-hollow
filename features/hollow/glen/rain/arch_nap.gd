extends Node3D
## Optional, rooted micro-growth on the two root crowns. Mount at identity below
## root_arch after its setup. The source mesh, not a second surface formula,
## determines every attachment. There is no collision or per-frame script work.

const PAINT := preload("res://features/hollow/glen/rain/arch_nap.gdshader")
const BANDS := 12
const SHOOTS_PER_BAND := 10

class Face:
	var a: Vector3
	var b: Vector3
	var c: Vector3
	var na: Vector3
	var nb: Vector3
	var nc: Vector3
	var centre: Vector3
	var area: float

class Batch:
	var tool := SurfaceTool.new()
	var count := 0

	func _init() -> void:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	func vertex(p: Vector3, uv: Vector2, bend: float, leaf: float, tint: Color) -> int:
		tool.set_color(tint)
		tool.set_uv(uv)
		tool.set_uv2(Vector2(bend, leaf))
		tool.add_vertex(p)
		count += 1
		return count-1

	func tri(a: int, b: int, c: int) -> void:
		tool.add_index(a)
		tool.add_index(b)
		tool.add_index(c)

	func quad(a: int, b: int, c: int, d: int) -> void:
		tri(a,b,d)
		tri(d,b,c)

	func finish() -> ArrayMesh:
		tool.generate_normals()
		return tool.commit()

var _built := false
var _season := 0
var _sky := Vector3(0.65, 0.5, 0.5)
var _paint: ShaderMaterial
var _meshes: Array[MeshInstance3D] = [null, null]
## Exact source points, kept for the focused seating test.
var _seats := PackedVector3Array()
var _seat_sides := PackedInt32Array()

func _faces(source: MeshInstance3D, side: int) -> Array[Face]:
	var result: Array[Face] = []
	if source.mesh == null:
		return result
	# Source and this node are siblings in the arch's local coordinate system.
	var frame := transform.affine_inverse() * source.transform
	var normal_frame := frame.basis.inverse().transposed()
	var wrap_x := -1.56 if side < 0 else 1.56
	for surface in source.mesh.get_surface_count():
		var arrays := source.mesh.surface_get_arrays(surface)
		if arrays[Mesh.ARRAY_TEX_UV2] == null or arrays[Mesh.ARRAY_NORMAL] == null:
			continue
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var kinds: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var indices := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			indices = arrays[Mesh.ARRAY_INDEX]
		var n := indices.size() if not indices.is_empty() else vertices.size()
		for j in range(0, n-2, 3):
			var ia := indices[j] if not indices.is_empty() else j
			var ib := indices[j+1] if not indices.is_empty() else j+1
			var ic := indices[j+2] if not indices.is_empty() else j+2
			# 2.15 identifies the moss lobes, excluding bark, flowers and ribbon.
			if absf(kinds[ia].x-2.15) > 0.01 or absf(kinds[ib].x-2.15) > 0.01 \
				or absf(kinds[ic].x-2.15) > 0.01:
				continue
			var f := Face.new()
			f.a = frame * vertices[ia]
			f.b = frame * vertices[ib]
			f.c = frame * vertices[ic]
			f.na = (normal_frame * normals[ia]).normalized()
			f.nb = (normal_frame * normals[ib]).normalized()
			f.nc = (normal_frame * normals[ic]).normalized()
			f.centre = (f.a+f.b+f.c)/3.0
			f.area = (f.b-f.a).cross(f.c-f.a).length()*0.5
			var up := (f.na+f.nb+f.nc).normalized().y
			# Keep growth on upper shoulders, clear of the ribbon and underpass.
			if f.area < 0.0000001 or up < 0.20 or minf(f.a.y,minf(f.b.y,f.c.y)) < 0.605 \
				or absf(f.centre.x-wrap_x) < 0.19:
				continue
			result.append(f)
	return result

static func _pick(faces: Array[Face], rng: RandomNumberGenerator) -> Face:
	var total := 0.0
	for f: Face in faces:
		total += f.area
	var target := rng.randf()*total
	for f: Face in faces:
		target -= f.area
		if target <= 0.0:
			return f
	return faces[faces.size()-1]

static func _seat(f: Face, rng: RandomNumberGenerator) -> Array[Vector3]:
	var r := sqrt(rng.randf())
	var t := rng.randf()
	var a := 1.0-r
	var b := r*(1.0-t)
	var c := r*t
	var pair: Array[Vector3] = [f.a*a+f.b*b+f.c*c, (f.na*a+f.nb*b+f.nc*c).normalized()]
	return pair

static func _less_x(a: Face, b: Face) -> bool:
	return a.centre.x < b.centre.x

## One folded leaflet, with its ridge and tip rising out of the stem.
static func _leaf(b: Batch, base: Vector3, direction: Vector3, up: Vector3,
		length: float, width: float, bend: float, tint: Color) -> void:
	var across := up.cross(direction).normalized()
	var mid := base+direction*(length*0.52)
	var i := b.vertex(base, Vector2(0,0), bend, 1.0, tint*0.72)
	b.vertex(mid-across*width, Vector2(-1,0.52), minf(1.0,bend+0.16), 1.0, tint*0.92)
	b.vertex(mid+up*width*0.36, Vector2(0,0.52), minf(1.0,bend+0.16), 1.0, tint*1.04)
	b.vertex(mid+across*width, Vector2(1,0.52), minf(1.0,bend+0.16), 1.0, tint*0.94)
	b.vertex(base+direction*length-up*length*0.09, Vector2(0,1), minf(1.0,bend+0.30), 1.0, tint*1.10)
	b.tri(i,i+1,i+2)
	b.tri(i,i+2,i+3)
	b.tri(i+1,i+4,i+2)
	b.tri(i+2,i+4,i+3)

static func _shoot(b: Batch, at: Vector3, normal: Vector3, rng: RandomNumberGenerator,
		colour: Color) -> void:
	var up := (normal*0.60+Vector3.UP*0.40).normalized()
	var phi := rng.randf_range(0.0,TAU)
	var wind := Vector3(cos(phi)*0.62+0.74, 0.0, sin(phi)*0.62+0.38)
	wind -= up*wind.dot(up)
	if wind.length_squared() < 0.0001:
		wind = up.cross(Vector3.RIGHT)
	wind = wind.normalized()
	var across := up.cross(wind).normalized()
	var h := rng.randf_range(0.013,0.029)
	var reach := rng.randf_range(0.007,0.016)
	var pts: Array[Vector3] = [at-normal*0.0018, at+up*h*0.55+wind*reach*0.12,
		at+up*h+wind*reach*0.52, at+up*h*0.91+wind*reach]
	var radius := rng.randf_range(0.0010,0.0017)
	var previous := -1
	for k in 4:
		var t := float(k)/3.0
		var start := b.count
		var r := radius*lerpf(1.0,0.13,t)
		for j in 3:
			var a := TAU*float(j)/3.0
			b.vertex(pts[k]+(wind*cos(a)+across*sin(a))*r, Vector2(float(j)/3.0,t),
				t*t, 0.0, colour*lerpf(0.58,1.08,t))
		if previous >= 0:
			for j in 3:
				var m := (j+1)%3
				b.quad(previous+j,previous+m,start+m,start+j)
		previous = start
	for j in 2:
		var s := -1.0 if j == 0 else 1.0
		var d := (up*0.52+wind*0.40+across*s*0.72).normalized()
		_leaf(b, pts[j+1], d, up, h*rng.randf_range(0.29,0.43),
			h*rng.randf_range(0.075,0.105), 0.18+float(j)*0.27, colour)

func _make_side(source: MeshInstance3D, side: int) -> ArrayMesh:
	var faces := _faces(source, side)
	if faces.is_empty():
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = 87129 if side < 0 else 51473
	# Divide exposed area into bands. This avoids empty bands over the ribbon
	# and keeps the density steady even where a steep shoulder has more area.
	faces.sort_custom(_less_x)
	var total := 0.0
	for f: Face in faces:
		total += f.area
	var strips: Array = []
	for band in BANDS:
		var empty: Array[Face] = []
		strips.append(empty)
	var passed := 0.0
	for f: Face in faces:
		var bucket := mini(BANDS-1, floori((passed+0.5*f.area)/total*float(BANDS)))
		strips[bucket].append(f)
		passed += f.area
	var batch := Batch.new()
	var green := Color("87983d").srgb_to_linear()
	var gold := Color("c8b45a").srgb_to_linear()
	for band in BANDS:
		var strip: Array[Face] = strips[band]
		if strip.is_empty():
			continue
		var centre: Vector3 = _seat(_pick(strip,rng),rng)[0]
		var nearby: Array[Face] = []
		for f: Face in faces:
			if f.centre.distance_squared_to(centre) < 0.075*0.075:
				nearby.append(f)
		if nearby.is_empty():
			nearby = strip
		var tone := green.lerp(gold,rng.randf_range(0.08,0.66))
		for k in SHOOTS_PER_BAND:
			var pair := _seat(_pick(nearby,rng),rng)
			var at: Vector3 = pair[0]
			var normal: Vector3 = pair[1]
			_seats.append(at)
			_seat_sides.append(side)
			_shoot(batch,at,normal,rng,tone.lerp(gold,rng.randf_range(0.0,0.20)))
	return batch.finish()

func setup(arches: Node3D) -> void:
	if _built or not is_instance_valid(arches):
		return
	if get_parent() != arches:
		push_warning("Arch nap must be mounted at identity under its root arch.")
		return
	var sources: Array[MeshInstance3D] = [arches.get_node_or_null("WestRoot") as MeshInstance3D,
		arches.get_node_or_null("EastRoot") as MeshInstance3D]
	if sources[0] == null or sources[1] == null:
		push_warning("Set up the root arch before the arch nap.")
		return
	_built = true
	_paint = ShaderMaterial.new()
	_paint.shader = PAINT
	_apply_paint()
	for i in 2:
		var mesh := _make_side(sources[i], -1 if i == 0 else 1)
		if mesh == null:
			continue
		var item := MeshInstance3D.new()
		item.name = "WestNap" if i == 0 else "EastNap"
		item.mesh = mesh
		item.material_override = _paint
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		item.extra_cull_margin = 0.004
		add_child(item)
		_meshes[i] = item

func _apply_paint() -> void:
	if _paint == null:
		return
	_paint.set_shader_parameter(&"season",_season)
	_paint.set_shader_parameter(&"sky_light",_sky)

func set_sky(sun: float, glow: float, air: float) -> void:
	_sky = Vector3(clampf(sun,0.0,1.0) if is_finite(sun) else 0.65,
		clampf(glow,0.0,1.0) if is_finite(glow) else 0.5,
		clampf(air,0.0,1.0) if is_finite(air) else 0.5)
	_apply_paint()

func set_season(which: int) -> void:
	_season = clampi(which,0,3)
	_apply_paint()

## Mirror the source's per-arch camera cutaway when it is used.
func set_arch_visible(side: int, enabled: bool) -> void:
	var item := _meshes[0 if side < 0 else 1]
	if is_instance_valid(item):
		item.visible = enabled
