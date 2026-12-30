extends MeshInstance3D
## The still water in a small acorn cup. Local Y is up and the water's centre
## is at the origin. The caller supplies the age of a real contact and owns
## placement and visibility. There is no clock, light or separate effect node.

const FINISH := preload("res://features/hollow/immersion/winter/mirror.gdshader")
const RADIUS := 0.131
const EDGE := 0.110
const RISE := 0.0037
const CONTACT_LIMIT := 0.010
const RING_TIME := 1.28
const WAVE_SPEED := 0.099
const SIDES := 40
const RINGS := [0.022, 0.045, 0.068, 0.091, 0.108, 0.116, 0.122, 0.1265, 0.129, RADIUS]

static var _shared_mesh: ArrayMesh
static var _shared_finish: ShaderMaterial
var _contact := Vector4(0.0, 0.0, -1.0, 0.0)


## The raised outer few millimetres meet the inside of the cup wall.
static func surface_height(radius: float) -> float:
	var t := clampf((radius - EDGE) / (RADIUS - EDGE), 0.0, 1.0)
	return RISE * pow(t, 2.4)


static func surface_normal(p: Vector2) -> Vector3:
	var radius := p.length()
	if radius <= EDGE:
		return Vector3.UP
	var t := clampf((radius - EDGE) / (RADIUS - EDGE), 0.0, 1.0)
	var slope := RISE * 2.4 * pow(t, 1.4) / (RADIUS - EDGE)
	var radial := p / radius
	return Vector3(-radial.x * slope, 1.0, -radial.y * slope).normalized()


## Mirror the broad timing envelope in the finish for contact tests.
static func ring_strength(age: float) -> float:
	if not is_finite(age) or age < 0.0 or age >= RING_TIME:
		return 0.0
	return smoothstep(0.0, 0.055, age) * (1.0 - smoothstep(0.22, RING_TIME, age))


static func ring_radius(age: float) -> float:
	return 0.001 + WAVE_SPEED * clampf(age, 0.0, RING_TIME) if is_finite(age) else 0.001


static func _make_surface() -> ArrayMesh:
	var points := PackedVector3Array([Vector3.ZERO])
	var normals := PackedVector3Array([Vector3.UP])
	var indices := PackedInt32Array()
	for radius: float in RINGS:
		for j in SIDES:
			var angle := TAU * float(j) / float(SIDES)
			var p := Vector2(cos(angle), sin(angle)) * radius
			points.append(Vector3(p.x, surface_height(radius), p.y))
			normals.append(surface_normal(p))
	# Clockwise from above. The centre is shared, so there are no zero-area
	# triangles at the contact point.
	for j in SIDES:
		indices.append_array(PackedInt32Array([0, 1 + j, 1 + (j + 1) % SIDES]))
	for ring in RINGS.size() - 1:
		var inner := 1 + ring * SIDES
		var outer := inner + SIDES
		for j in SIDES:
			var k := (j + 1) % SIDES
			indices.append_array(PackedInt32Array([inner + j, outer + j, inner + k,
				inner + k, outer + j, outer + k]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


func setup() -> void:
	if mesh:
		return
	if not _shared_mesh:
		_shared_mesh = _make_surface()
		_shared_finish = ShaderMaterial.new()
		_shared_finish.shader = FINISH
	mesh = _shared_mesh
	material_override = _shared_finish
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_instance_shader_parameter(&"water_touch", _contact)


## `at` is the local XZ position. Negative age means no contact. The small
## limit keeps the one permitted touch close to the centre of the cup.
func touch(elapsed: float, at: Vector2, chill: float) -> void:
	var age := elapsed if is_finite(elapsed) and elapsed >= 0.0 and elapsed < RING_TIME else -1.0
	var point := at.limit_length(CONTACT_LIMIT) if at.is_finite() else Vector2.ZERO
	var cold := clampf(chill, 0.0, 1.0) if is_finite(chill) else 0.0
	var next := Vector4(point.x, point.y, age, cold)
	if next == _contact:
		return
	_contact = next
	if mesh:
		set_instance_shader_parameter(&"water_touch", _contact)
