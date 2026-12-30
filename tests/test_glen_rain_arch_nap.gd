extends "res://tests/sandboxed_test.gd"
## The optional nap must sit on the actual root mesh and leave the race open.

const ARCH := preload("res://features/hollow/glen/rain/root_arch.gd")
const NAP := preload("res://features/hollow/glen/rain/arch_nap.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + detail)

func _source_faces(source: MeshInstance3D) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for s in source.mesh.get_surface_count():
		var data := source.mesh.surface_get_arrays(s)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var kinds: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
		var indices := PackedInt32Array()
		if data[Mesh.ARRAY_INDEX] != null:
			indices = data[Mesh.ARRAY_INDEX]
		var count := indices.size() if not indices.is_empty() else points.size()
		for j in range(0, count-2, 3):
			var a := indices[j] if not indices.is_empty() else j
			var b := indices[j+1] if not indices.is_empty() else j+1
			var c := indices[j+2] if not indices.is_empty() else j+2
			if absf(kinds[a].x-2.15) > 0.01 or absf(kinds[b].x-2.15) > 0.01 \
				or absf(kinds[c].x-2.15) > 0.01:
				continue
			faces.append(source.transform*points[a])
			faces.append(source.transform*points[b])
			faces.append(source.transform*points[c])
	return faces

func _on_face(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> bool:
	var u := b-a
	var v := c-a
	var w := p-a
	var n := u.cross(v)
	if n.length_squared() < 0.000000000001:
		return false
	if absf(w.dot(n.normalized())) > 0.0001:
		return false
	var uu := u.dot(u)
	var uv := u.dot(v)
	var vv := v.dot(v)
	var wu := w.dot(u)
	var wv := w.dot(v)
	var det := uu*vv-uv*uv
	if det < 0.000000000000000001:
		return false
	var s := (vv*wu-uv*wv)/det
	var t := (uu*wv-uv*wu)/det
	return s >= -0.0002 and t >= -0.0002 and s+t <= 1.0002

func _run() -> void:
	var arch := ARCH.new()
	root.add_child(arch)
	arch.setup()
	arch.grow()
	var nap: NAP = arch.get_node("NewMoss")
	arch.grow()
	_check(arch.get_child_count()==3,"Two roots and one shared coat after a second call")
	var count := nap.get_child_count()
	nap.setup(arch)
	_check(count == 2 and nap.get_child_count() == count, "Two idempotent nap batches")
	_check(nap.find_children("*", "CollisionObject3D", true, false).is_empty(), "No collision")
	_check(not nap.is_processing() and not nap.is_physics_processing(), "No frame script")
	_check(nap._seats.size() > 150, "The root crowns have enough exposed moss")
	var source: Array[PackedVector3Array] = [
		_source_faces(arch.get_node("WestRoot") as MeshInstance3D),
		_source_faces(arch.get_node("EastRoot") as MeshInstance3D)]
	for i in nap._seats.size():
		var p: Vector3 = nap._seats[i]
		var side: int = 0 if nap._seat_sides[i] < 0 else 1
		var faces := source[side]
		var found := false
		for j in range(0, faces.size(), 3):
			if _on_face(p, faces[j], faces[j+1], faces[j+2]):
				found = true
				break
		_check(found and p.y >= 0.605, "Every shoot is seated on an exposed moss triangle")
	var triangles := 0
	for child: Node in nap.get_children():
		var item := child as MeshInstance3D
		if item == null or item.mesh == null:
			continue
		for s in item.mesh.get_surface_count():
			var data := item.mesh.surface_get_arrays(s)
			var indices := PackedInt32Array()
			if data[Mesh.ARRAY_INDEX] != null:
				indices = data[Mesh.ARRAY_INDEX]
			triangles += int(float(indices.size() if not indices.is_empty() else data[Mesh.ARRAY_VERTEX].size())/3.0)
			for p: Vector3 in data[Mesh.ARRAY_VERTEX]:
				_check(p.is_finite() and p.y > 0.59, "Growth remains above the underpass")
				_check(not (absf(p.x) < 0.26 and absf(p.z+3.73) < 0.26 and p.y < 0.57),
					"The acorn cup remains clear")
	_check(triangles > 0 and triangles < 7500, "Two batches stay below 7,500 triangles")
	arch.set_sky(0.2, 0.4, 0.7)
	arch.set_season(2)
	_check(arch._last_light.is_equal_approx(Vector3(.2,.4,.7)), "Common light reaches the arch")
	var west := nap.get_node_or_null("WestNap") as MeshInstance3D
	if west != null:
		var paint := west.material_override as ShaderMaterial
		_check(paint != null and int(paint.get_shader_parameter(&"season")) == 2, "Season reaches the shader")
		_check(paint != null and (paint.get_shader_parameter(&"sky_light") as Vector3).distance_to(Vector3(0.2,0.4,0.7)) < 0.0001,
			"Sky reaches the shader")
	arch.set_arch_visible(-1, false)
	_check(west != null and not west.visible, "West cutaway also hides the nap")
	arch.set_arch_visible(-1, true)
	arch.free()
	print("Arch nap: ", checks, " checks, ", failures, " failures, ", triangles, " triangles")
	quit(1 if failures else 0)
