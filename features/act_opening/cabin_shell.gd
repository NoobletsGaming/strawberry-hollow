extends RefCounted
## The exterior hatchback has a solid deck under the windows. The travelling
## scene needs an open passenger well below it, so it uses a private shell.

const S := preload("res://features/act_opening/ride_shapes.gd")
static var _cached: ArrayMesh
static var _bench: ArrayMesh

## Rounded leather skirt tucked under the welt. The footwell is open, so
## the support behind the heels needs to reach the carpet in both shots.
static func _seat_base() -> ArrayMesh:
	if _bench:
		return _bench
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Height, half width, depth from the centre, and facing angle.
	var sections := [
		Vector4(.215, .55, .127, -.15), Vector4(.34, .56, .14, -.12),
		Vector4(.582, .59, .163, -.13), Vector4(.67, .602, .179, -.20),
		Vector4(.682, .607, .184, -.48), Vector4(.687, .611, .188, -.36),
		Vector4(.692, .611, .188, .38), Vector4(.695, .609, .186, .33),
		Vector4(.715, .609, .186, -.12), Vector4(.772, .617, .199, -.12)]
	var tones := ["2e2423", "45342c", "5b3e2e", "654331", "4b3226",
		"896044", "96694a", "583c31", "503326", "342321"]
	const SIDES := 24
	const R := .053
	for i in sections.size():
		var s: Vector4 = sections[i]
		var shade := Color(tones[i])
		for j in SIDES:
			var corner := floori(j / 6.0)
			var a := (corner + float(j % 6) * .2) * PI * .5
			var x := (s.y - R) * (1. if corner in [0, 3] else -1.)
			var z := (s.z - R) * (1. if corner < 2 else -1.)
			st.set_color(shade)
			st.set_normal(Vector3(cos(a), s.w, sin(a)).normalized())
			st.add_vertex(Vector3(x + R*cos(a), s.x, 1.082 + z + R*sin(a)))
			if i == 0: continue
			var left := (i-1)*SIDES+j
			var right := (i-1)*SIDES+(j+1)%SIDES
			for at in [left, right, left+SIDES, right, right+SIDES, left+SIDES]:
				st.add_index(at)
	var leather := StandardMaterial3D.new()
	leather.vertex_color_use_as_albedo = true
	leather.vertex_color_is_srgb = true
	leather.roughness = .87
	leather.metallic_specular = .22
	st.set_material(leather)
	_bench = st.commit()
	return _bench

## The bench's welt, rounded ends and slight compression belong to both the
## moving car and the parked handoff.
static func dress_seat(host: Node3D, soft_contact := false) -> void:
	var base := MeshInstance3D.new()
	base.name = "CushionBase"
	base.mesh = _seat_base()
	host.add_child(base)
	S.rod(host, Vector3(-0.64, 0.785, 0.862), Vector3(0.64, 0.785, 0.862),
		0.009, Color("#a7754b"))
	for x: float in [-0.18, 0.18]:
		S.rod(host, Vector3(x, 0.861, 0.90), Vector3(x, 0.861, 1.31), 0.004, Color("#b98655"))
	if not soft_contact:
		S.oval(host, Vector3(0.47, 0.838, 1.085), Vector3(0.35, 0.052, 0.35), Color("#a36b3d"))
	for x: float in [-0.63, 0.63]:
		S.oval(host, Vector3(x, 0.79, 1.10), Vector3(0.074, 0.12, 0.51), Color("#a7754b"))
	for i in 19:
		var x := -0.60 + float(i) * 0.065
		S.rod(host, Vector3(x, 0.857, 0.898), Vector3(x + 0.028, 0.857, 0.898),
			0.003, Color("#d49c62"))

static func build(source: ArrayMesh) -> ArrayMesh:
	if _cached:
		return _cached
	var shell := ArrayMesh.new()
	for surface in 14:
		var arrays := source.surface_get_arrays(surface)
		if surface in [0, 4]:
			_open_passenger_well(arrays)
		shell.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		shell.surface_set_material(surface, source.surface_get_material(surface))
	_cached = shell
	return _cached

static func _open_passenger_well(arrays: Array) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var p: Vector3 = (vertices[a] + vertices[b] + vertices[c]) / 3.0
		var top: float = (normals[a].y + normals[b].y + normals[c].y) / 3.0
		# Only the upward-facing interior deck is removed. The roof, sills,
		# bonnet, hatch and exterior seams remain part of the original shell.
		var in_well := absf(p.x) < 0.70 and p.z > -1.15 and p.z < 1.34 \
			and p.y > 0.98 and p.y < 1.05 and top > 0.65 \
			and vertices[a].y > 0.97 and vertices[b].y > 0.97 and vertices[c].y > 0.97 \
			and vertices[a].y < 1.06 and vertices[b].y < 1.06 and vertices[c].y < 1.06
		if not in_well:
			kept.append(a)
			kept.append(b)
			kept.append(c)
	arrays[Mesh.ARRAY_INDEX] = kept
