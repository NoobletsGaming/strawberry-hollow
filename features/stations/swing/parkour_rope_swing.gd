class_name ParkourRopeSwing
extends ParkourRopeSwingCapability

## Chibi's stock rope and handle artwork. The capability supplies the cable
## samples, handle transform and interaction trigger independently of this art.

const PALETTE := preload("res://features/stations/station_palette.gd")
const HandleVisual := preload("res://features/stations/core/chibi_swing_handle_visual.gd")
const ROPE_RADIUS := 0.032
const TUBE_SIDES := 8

var _rope_mesh: ImmediateMesh
var _drawn_points := PackedVector3Array()
var _tube_axes := PackedVector3Array()
var _tube_binormals := PackedVector3Array()
var _ring := PackedVector2Array()


func _ready() -> void:
	super._ready()
	if Engine.is_editor_hint():
		return
	_build_stock_visuals()
	if DisplayServer.get_name() == "headless":
		set_process(false)


func _build_stock_visuals() -> void:
	_rope_mesh = ImmediateMesh.new()
	var rope_mesh := MeshInstance3D.new()
	rope_mesh.name = "Rope"
	rope_mesh.mesh = _rope_mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = PALETTE.PEACH
	mat.roughness = 0.85
	rope_mesh.material_override = mat
	add_child(rope_mesh)
	_drawn_points.resize(Cable.POINT_COUNT)
	_tube_axes.resize(Cable.POINT_COUNT)
	_tube_binormals.resize(Cable.POINT_COUNT)
	for side in TUBE_SIDES:
		var angle := TAU * float(side) / TUBE_SIDES
		_ring.append(Vector2(cos(angle), sin(angle)))
	_ring.append(_ring[0])

	var knot_mat := StandardMaterial3D.new()
	knot_mat.albedo_color = PALETTE.CORAL
	knot_mat.roughness = 0.72
	HandleVisual.build(_handle, knot_mat)


func _process(_delta: float) -> void:
	var fraction := Engine.get_physics_interpolation_fraction()
	var changed := false
	for i in Cable.POINT_COUNT:
		var point := _sample_point(i, fraction)
		if point.distance_squared_to(_drawn_points[i]) > 0.00000001:
			changed = true
	if not changed:
		return
	for i in Cable.POINT_COUNT:
		_drawn_points[i] = _sample_point(i, fraction)
	_draw_tube()


func _draw_tube() -> void:
	var side_axis := Vector3.RIGHT
	for i in Cable.POINT_COUNT:
		var tangent := (_drawn_points[mini(i + 1, Cable.LAST_POINT)] - _drawn_points[maxi(i - 1, 0)]).normalized()
		if tangent.is_zero_approx():
			tangent = Vector3.DOWN
		side_axis = side_axis.slide(tangent)
		if side_axis.length_squared() < 0.000001:
			side_axis = Vector3.FORWARD.slide(tangent)
		side_axis = side_axis.normalized()
		_tube_axes[i] = side_axis
		_tube_binormals[i] = tangent.cross(side_axis)

	_rope_mesh.clear_surfaces()
	_rope_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in Cable.LAST_POINT:
		if i > 0:
			# Repeated vertices join the neighboring rings in one strip.
			_add_tube_vertex(i, _ring[0])
			_add_tube_vertex(i, _ring[0])
		for radial in _ring:
			_add_tube_vertex(i, radial)
			_add_tube_vertex(i + 1, radial)
	_rope_mesh.surface_end()


func _add_tube_vertex(point_index: int, radial: Vector2) -> void:
	var normal := _tube_axes[point_index] * radial.x + _tube_binormals[point_index] * radial.y
	_rope_mesh.surface_set_normal(normal)
	_rope_mesh.surface_add_vertex(_drawn_points[point_index] + normal * ROPE_RADIUS)
