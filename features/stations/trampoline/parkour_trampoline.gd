class_name ParkourTrampoline
extends ParkourTrampolineCapability

## Spring trampoline pad with SuperBounce grace window and squish animation.

const PALETTE := preload("res://features/stations/station_palette.gd")

@export_group("Appearance")
@export var frame_material: Material
@export var pad_material: Material

var _pad_mesh: MeshInstance3D
var _squish_timer: float = 0.0
var _compression_depth: float = 0.0

const PAD_RADIUS := 0.98
const PAD_TOP := 0.32
const LANDING_HEIGHT_TOLERANCE := 0.08
const FRAME_SEGMENTS := 64
const FRAME_INNER_BOTTOM := 1.055
const FRAME_INNER_TOP := 1.11

static var _frame_mesh: ArrayMesh


func creates_support_collision_at_runtime() -> bool:
	return true


func _ready() -> void:
	_build_trampoline()
	super._ready()


func _build_trampoline() -> void:
	var frame := StaticBody3D.new()
	frame.collision_layer = 1
	var fcol := CollisionShape3D.new()
	var fcyl := CylinderShape3D.new()
	fcyl.radius = 1.15
	fcyl.height = 0.28
	fcol.shape = fcyl
	fcol.position = Vector3(0.0, 0.14, 0.0)
	frame.add_child(fcol)

	var ring := MeshInstance3D.new()
	if _frame_mesh == null:
		_frame_mesh = _make_frame_mesh()
	ring.mesh = _frame_mesh
	var rmat: Material = frame_material
	if rmat == null:
		var default_frame := StandardMaterial3D.new()
		default_frame.albedo_color = PALETTE.PORCELAIN
		default_frame.roughness = 0.78
		rmat = default_frame
	ring.material_override = rmat
	frame.add_child(ring)
	add_child(frame)

	# Separate collision body marks only the spring surface as a bounce target.
	var pad_body := StaticBody3D.new()
	pad_body.name = "TrampolinePadTop"
	pad_body.collision_layer = 1
	var pad_collision := CollisionShape3D.new()
	var pad_shape := CylinderShape3D.new()
	pad_shape.radius = PAD_RADIUS
	pad_shape.height = 0.10
	pad_collision.shape = pad_shape
	pad_collision.position = Vector3(0.0, 0.27, 0.0)
	pad_body.add_child(pad_collision)
	add_child(pad_body)
	attachment_offset = Vector3.UP * PAD_TOP
	usable_radius = PAD_RADIUS + 0.025
	height_tolerance = LANDING_HEIGHT_TOLERANCE
	support_body = pad_body
	support_shape = pad_collision
	bind_support_body(pad_body)

	_pad_mesh = MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = PAD_RADIUS
	pm.bottom_radius = PAD_RADIUS
	pm.height = 0.10
	_pad_mesh.mesh = pm
	_pad_mesh.position = Vector3(0.0, 0.27, 0.0)
	var top_material: Material = pad_material
	if top_material == null:
		var default_pad := StandardMaterial3D.new()
		default_pad.albedo_color = PALETTE.MINT
		default_pad.roughness = 0.73
		top_material = default_pad
	_pad_mesh.material_override = top_material
	add_child(_pad_mesh)


## The sloped inner wall leaves room for the expanded pad at full compression
## and during the brief rebound squish. The closed bottom covers the gap below it.
static func _make_frame_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_frame_strip(surface, 1.24, 0.0, 1.18, 0.24, Vector2(1.0, 0.25))
	_add_frame_strip(surface, 1.18, 0.24, FRAME_INNER_TOP, 0.24, Vector2(0.0, 1.0))
	_add_frame_strip(surface, FRAME_INNER_TOP, 0.24, FRAME_INNER_BOTTOM, 0.0,
		Vector2(-1.0, (FRAME_INNER_TOP - FRAME_INNER_BOTTOM) / 0.24))
	for i in FRAME_SEGMENTS:
		var a := TAU * float(i) / FRAME_SEGMENTS
		var b := TAU * float((i + 1) % FRAME_SEGMENTS) / FRAME_SEGMENTS
		var dir_a := Vector3(cos(a), 0.0, sin(a))
		var dir_b := Vector3(cos(b), 0.0, sin(b))
		for point in [dir_a * FRAME_INNER_BOTTOM, dir_b * FRAME_INNER_BOTTOM, Vector3.ZERO]:
			surface.set_normal(Vector3.UP)
			surface.set_uv(_frame_planar_uv(point))
			surface.add_vertex(point)
		for point in [dir_b * 1.24, dir_a * 1.24, Vector3.ZERO]:
			surface.set_normal(Vector3.DOWN)
			surface.set_uv(_frame_planar_uv(point))
			surface.add_vertex(point)
	surface.index()
	return surface.commit()


static func _add_frame_strip(surface: SurfaceTool, radius_a: float, height_a: float,
		radius_b: float, height_b: float, radial_normal: Vector2) -> void:
	for i in FRAME_SEGMENTS:
		var a := TAU * float(i) / FRAME_SEGMENTS
		var b := TAU * float((i + 1) % FRAME_SEGMENTS) / FRAME_SEGMENTS
		var dir_a := Vector3(cos(a), 0.0, sin(a))
		var dir_b := Vector3(cos(b), 0.0, sin(b))
		var normal_a := (dir_a * radial_normal.x + Vector3.UP * radial_normal.y).normalized()
		var normal_b := (dir_b * radial_normal.x + Vector3.UP * radial_normal.y).normalized()
		var points := [dir_a * radius_a + Vector3.UP * height_a,
			dir_b * radius_a + Vector3.UP * height_a,
			dir_b * radius_b + Vector3.UP * height_b,
			dir_a * radius_b + Vector3.UP * height_b]
		var normals := [normal_a, normal_b, normal_b, normal_a]
		var u_a := float(i) / FRAME_SEGMENTS
		var u_b := float(i + 1) / FRAME_SEGMENTS
		var uvs := [Vector2(u_a, 1.0 - height_a / 0.24), Vector2(u_b, 1.0 - height_a / 0.24),
			Vector2(u_b, 1.0 - height_b / 0.24), Vector2(u_a, 1.0 - height_b / 0.24)]
		for corner in [0, 1, 2, 0, 2, 3]:
			surface.set_normal(normals[corner])
			surface.set_uv(_frame_planar_uv(points[corner]) if is_equal_approx(height_a, height_b) else uvs[corner])
			surface.add_vertex(points[corner])


static func _frame_planar_uv(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z) / 2.48 + Vector2.ONE * 0.5


func get_compression_depth() -> float:
	return _compression_depth


func get_usable_radius() -> float:
	return usable_radius


func set_compression_depth(depth: float) -> void:
	_compression_depth = clampf(depth, 0.0, 0.26) if is_finite(depth) else 0.0
	if _pad_mesh == null:
		return
	if _compression_depth > 0.0001:
		_pad_mesh.position.y = 0.27 - _compression_depth
		_pad_mesh.scale = Vector3(
			1.0 + _compression_depth * 0.25,
			maxf(0.55, 1.0 - _compression_depth * 1.5),
			1.0 + _compression_depth * 0.25
		)
	elif _squish_timer <= 0.0:
		_pad_mesh.position.y = 0.27
		_pad_mesh.scale = Vector3.ONE


func on_bounce_accepted() -> void:
	_compression_depth = 0.0
	if _pad_mesh != null:
		_pad_mesh.position.y = 0.27
	super.on_bounce_accepted()
	_squish_timer = 0.32


func _process(delta: float) -> void:
	if _pad_mesh == null:
		return
	if _compression_depth > 0.0001:
		_pad_mesh.position.y = 0.27 - _compression_depth
		_pad_mesh.scale = Vector3(
			1.0 + _compression_depth * 0.25,
			maxf(0.55, 1.0 - _compression_depth * 1.5),
			1.0 + _compression_depth * 0.25
		)
		return
	_pad_mesh.position.y = 0.27
	if _squish_timer > 0.0:
		_squish_timer = maxf(0.0, _squish_timer - delta)
		var u := 1.0 - (_squish_timer / 0.32)
		var bounce := sin(u * PI * 3.0) * (1.0 - u) * 0.35
		_pad_mesh.scale = Vector3(1.0 + bounce * 0.35, maxf(0.35, 1.0 - bounce), 1.0 + bounce * 0.35)
	else:
		_pad_mesh.scale = Vector3.ONE
