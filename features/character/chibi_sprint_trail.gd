extends MeshInstance3D
## Local sprint presentation. The mesh is built once in travel space.

const SEGMENTS := 18
const SIDES := 8
const FADE_SECONDS := 0.18

var strength := 0.0
var _direction := Vector3.FORWARD
var _material: StandardMaterial3D


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.vertex_color_use_as_albedo = true
	_material.cull_mode = BaseMaterial3D.CULL_BACK
	material_override = _material
	mesh = _make_sprint_trail_mesh()
	visible = false


func update_trail(origin: Vector3, travel: Vector3, emitting: bool, delta: float) -> void:
	strength = 1.0 if emitting else move_toward(strength, 0.0, delta / FADE_SECONDS)
	if strength <= 0.0:
		visible = false
		return
	if travel.length_squared() > 0.01:
		_direction = travel.normalized()
	global_transform = Transform3D(Basis.looking_at(_direction, Vector3.UP), origin)
	var color := Color.WHITE
	color.a = strength
	_material.albedo_color = color
	visible = true


func clear_trail() -> void:
	strength = 0.0
	visible = false


func _make_sprint_trail_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for side: float in [-1.0, 1.0]:
		for accent: bool in [false, true]:
			var start_index := vertices.size()
			for segment in range(SEGMENTS + 1):
				var t := float(segment) / SEGMENTS
				# A narrow root opens into a curved stroke and tapers to a point.
				var swell := pow(maxf(sin(PI * t), 0.0), 0.7)
				var x: float = side * lerpf(0.22 if accent else 0.16, 0.48 if accent else 0.39, t)
				var y: float = (0.60 if accent else 0.45) + sin(PI * t) * 0.04 + t * 0.05
				var z: float = lerpf(0.10 if accent else 0.01, 0.67 if accent else 0.86, t)
				var center := Vector3(x, y, z)
				var radius := (0.016 if accent else 0.04) * maxf(swell, 0.001)
				for ring in range(SIDES):
					var angle := TAU * float(ring) / SIDES
					vertices.append(center + Vector3(cos(angle) * radius, sin(angle) * radius, 0.0))
					var highlight := pow(maxf(sin(angle), 0.0), 2.0)
					var tint := Color(0.04, 0.48, 0.66, 0.48).lerp(Color(0.78, 0.98, 1.0, 0.56), highlight)
					tint.a *= minf(swell * 2.0, 1.0) * (1.0 - t * 0.75)
					colors.append(tint)
					if segment < SEGMENTS:
						var a := start_index + segment * SIDES + ring
						var b := start_index + segment * SIDES + (ring + 1) % SIDES
						indices.append_array(PackedInt32Array([
							a, a + SIDES, b, b, a + SIDES, b + SIDES
						]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
