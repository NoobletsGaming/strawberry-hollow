extends "res://tests/sandboxed_test.gd"
## Checks the shared foot mesh, the contact plane and the three morph fields.
## Run with the usual isolated test profile. No rendered frame is needed.

const TARSUS := preload("res://features/hollow/immersion/orchard/tarsi.gd")
var _checks := 0
var _failures := 0


func _expect(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		if _failures < 8:
			printerr("FAIL: ", label)


func _vectors(raw: Variant, count: int) -> PackedVector3Array:
	var result := PackedVector3Array()
	if typeof(raw) == TYPE_PACKED_FLOAT32_ARRAY:
		var data: PackedFloat32Array = raw
		if data.size() != count*3:
			return result
		for i in count:
			result.append(Vector3(data[3*i], data[3*i+1], data[3*i+2]))
	elif typeof(raw) == TYPE_PACKED_BYTE_ARRAY:
		var data: PackedByteArray = raw
		if data.size() != count*12:
			return result
		for i in count:
			result.append(Vector3(data.decode_float(12*i), data.decode_float(12*i+4),
				data.decode_float(12*i+8)))
	return result


func _check_morph(points: PackedVector3Array, normals: PackedVector3Array,
		air: PackedVector3Array, sip: PackedVector3Array, air_n: PackedVector3Array,
		sip_n: PackedVector3Array, indices: PackedInt32Array) -> void:
	var finite := true
	var backwards := 0
	for a: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		for s: float in [0.0, 0.5, 1.0]:
			var w := s*(1.0-a)
			var p := PackedVector3Array()
			var n := PackedVector3Array()
			for i in points.size():
				var v := points[i] + air[i]*a + sip[i]*w
				var d := normals[i]*(1.0-a-w) + air_n[i]*a + sip_n[i]*w
				finite = finite and v.is_finite() and d.is_finite() and d.length() > 0.65
				p.append(v)
				n.append(d)
			for i in range(0, indices.size(), 3):
				var x := indices[i]
				var y := indices[i+1]
				var z := indices[i+2]
				var face := (p[y]-p[x]).cross(p[z]-p[x])
				# Godot uses clockwise front faces. Tiny degenerate faces at a
				# joint do not carry a meaningful orientation.
				if face.length_squared() > 1.0e-19:
					if face.normalized().dot(n[x]+n[y]+n[z]) > 0.04:
						backwards += 1
	_expect(finite, "All blended positions and normal fields are finite")
	_expect(backwards == 0, "The morphs retain clockwise outward faces")


func _initialize() -> void:
	var first := TARSUS.new()
	var second := TARSUS.new()
	root.add_child(first)
	root.add_child(second)
	first.pose(PI*0.5, 1.0, 0.7)
	first.setup()
	first.setup()
	second.setup()
	var surface := first.get_child(0) as MeshInstance3D
	var other := second.get_child(0) as MeshInstance3D
	_expect(first.get_child_count() == 1 and second.get_child_count() == 1,
		"One draw per rig and idempotent setup")
	_expect(surface.mesh == other.mesh and surface.material_override == other.material_override,
		"Immutable mesh and material are shared across rigs")
	_expect(first._motion.x == 1.0 and second._motion == Vector4.ZERO,
		"Independent instance gestures")
	first.pose(NAN, INF, -1.0)
	_expect(first._motion.is_finite() and first._motion == Vector4.ZERO,
		"Invalid and out-of-range inputs are bounded")

	var arrays := surface.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var count := points.size()
	var air := _vectors(arrays[Mesh.ARRAY_CUSTOM0], count)
	var sip := _vectors(arrays[Mesh.ARRAY_CUSTOM1], count)
	var air_n := _vectors(arrays[Mesh.ARRAY_CUSTOM2], count)
	var sip_n := _vectors(arrays[Mesh.ARRAY_CUSTOM3], count)
	_expect(floori(float(indices.size())/3.) < 1600 and surface.mesh.get_surface_count() == 1,
		"All six legs fit the one-surface triangle budget")
	var valid := count > 0 and air.size() == count and sip.size() == count \
		and air_n.size() == count and sip_n.size() == count
	_expect(valid, "All four custom channels are present")
	if valid:
		_check_morph(points, normals, air, sip, air_n, sip_n, indices)
	var low := INF
	for p in points:
		low = minf(low, p.y)
	_expect(low >= TARSUS.SOLE_Y - 0.00025 and low <= TARSUS.SOLE_Y + 0.00001,
		"Planted claws meet the flower without visibly penetrating it")
	for side: float in [-1.0, 1.0]:
		for leg in 3:
			var rest := TARSUS._leg_path(side, leg, 0)
			var flight := TARSUS._leg_path(side, leg, 1)
			var sip_path := TARSUS._leg_path(side, leg, 2)
			_expect(rest[0] == flight[0] and rest[0] == sip_path[0] and rest[-1] == sip_path[-1],
				"Roots stay attached and sipping leaves the pads planted")
			for hand: float in [-1.0, 1.0]:
				var planted := TARSUS._claw_path(side, leg, 0, hand)[-1]
				var tucked := TARSUS._claw_path(side, leg, 1, hand)[-1]
				var tip := TARSUS._claw_path(side, leg, 2, hand)[-1]
				var radius := Vector2(planted.x, planted.z).length()
				var found := false
				for p in points:
					if p.distance_squared_to(planted) < 1.0e-12:
						found = true
						break
				_expect(found and absf(radius - TARSUS.RADIUS) < 0.00001 \
					and absf(planted.y - TARSUS.SOLE_Y) < 0.00001
					and tip == planted and tucked.y > -0.06,
					"Each claw touches the contact ring and lifts in flight")

	print("HOVERFLY TARSUS ", _checks, " checks, ", _failures,
		" failures, ", floori(float(indices.size())/3.), " triangles")
	first.free()
	second.free()
	quit(1 if _failures else 0)
