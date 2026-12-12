@tool
class_name BalanceRope
extends Node3D

const ROPE_DARK := Color(0.32, 0.16, 0.075)
const ROPE_LIGHT := Color(0.85, 0.61, 0.37)
const ROPE_SIDES := 12
const COLLISION_WIDTH := 0.10
const COLLISION_DEPTH := 0.085

@export var post_paths: Array[NodePath] = []

var geometry := BalanceRopePath.new()
var _anchors := PackedVector3Array()
var _heights := PackedFloat32Array()
var _support_materials: Array[Material] = []
var _generated: Node3D


func _enter_tree() -> void:
	add_to_group(&"balance_rope_routes")


func _ready() -> void:
	set_process(Engine.is_editor_hint())
	_refresh()


func _process(_delta: float) -> void:
	_refresh()


func posts() -> Array[BalanceRopePost]:
	var result: Array[BalanceRopePost] = []
	for path in post_paths:
		var post := get_node_or_null(path) as BalanceRopePost
		if post == null:
			return []
		result.append(post)
	return result


func set_posts(ordered_posts: Array[BalanceRopePost]) -> void:
	var paths: Array[NodePath] = []
	for post in ordered_posts:
		paths.append(get_path_to(post))
	post_paths = paths
	if is_node_ready():
		_refresh()


func feet_at(distance: float) -> Vector3:
	return to_global(geometry.at(distance))


func axis_at(distance: float) -> Vector3:
	var axis := global_basis * geometry.tangent_at(distance)
	axis.y = 0.0
	return axis.normalized()


func foot_surface(at: Vector3) -> Transform3D:
	var axis := geometry.tangent_at(at.x)
	var lateral := at.z * BalanceRopePath.ROPE_RADIUS
	var radius := BalanceRopePath.ROPE_RADIUS
	var height := sqrt(maxf(0.0, radius * radius - lateral * lateral))
	var basis_at := Basis.looking_at(axis)
	basis_at = Basis(axis, atan2(lateral, height)) * basis_at
	var center := geometry.at(at.x) + axis.cross(Vector3.UP).normalized() * lateral
	center.y += at.y + height - radius
	return global_transform * Transform3D(basis_at, center)


func land_on_top(player: ParkourController, impact_velocity: float, was_on_floor: bool) -> bool:
	if not is_instance_valid(player):
		return false
	var read_view := player.get_read_view()
	if not read_view.is_available() or read_view.get_movement_mode() != "Locomotion" \
			or (not was_on_floor and impact_velocity > 1.5):
		return false
	var local_feet := to_local(read_view.get_world_position())
	var progress := geometry.nearest_distance(local_feet)
	var offset := local_feet - geometry.at(progress)
	var horizontal := Vector2(offset.x, offset.z).length()
	if absf(offset.y) > 0.10 or horizontal > player.config.capsule_radius + 0.055:
		return false
	return player.try_enter_balance_rope(self, progress)


func _refresh() -> void:
	var anchors := PackedVector3Array()
	var heights := PackedFloat32Array()
	var support_materials: Array[Material] = []
	for post in posts():
		anchors.append(to_local(post.attachment()))
		heights.append(post.grip_height())
		support_materials.append(post.body_material)
	if anchors == _anchors and heights == _heights and support_materials == _support_materials:
		return
	_anchors = anchors
	_heights = heights
	_support_materials = support_materials
	geometry.build(anchors, heights)
	if is_instance_valid(_generated):
		remove_child(_generated)
		_generated.queue_free()
		_generated = null
	if geometry.points.size() < 2:
		return
	_generated = Node3D.new()
	_generated.name = "RopeGeometry"
	add_child(_generated, false, Node.INTERNAL_MODE_BACK)
	var mesh := MeshInstance3D.new()
	mesh.mesh = make_rope_mesh(geometry)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.92
	mesh.material_override = material
	_generated.add_child(mesh)
	_add_rope_collision()
	_add_supports()


static func make_rope_mesh(path: BalanceRopePath) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := ceili(path.length / 0.028)
	for i in range(rings + 1):
		var distance := path.length * float(i) / rings
		var center := path.at(distance) - Vector3.UP * BalanceRopePath.ROPE_RADIUS
		var frame := Basis.looking_at(path.tangent_at(distance))
		for side in ROPE_SIDES:
			var angle := TAU * side / ROPE_SIDES
			var normal := frame.x * sin(angle) + frame.y * cos(angle)
			var braid := smoothstep(-0.65, 0.65, sin(distance * 38.0 + angle * 3.0))
			surface.set_normal(normal)
			surface.set_color(ROPE_DARK.lerp(ROPE_LIGHT, braid))
			surface.add_vertex(center + normal * BalanceRopePath.ROPE_RADIUS)
	for i in rings:
		for side in ROPE_SIDES:
			var start := i * ROPE_SIDES + side
			var adjacent := i * ROPE_SIDES + (side + 1) % ROPE_SIDES
			for index in [start, start + ROPE_SIDES, adjacent, adjacent, start + ROPE_SIDES, adjacent + ROPE_SIDES]:
				surface.add_index(index)
	return surface.commit()


func _add_rope_collision() -> void:
	var body := StaticBody3D.new()
	body.collision_mask = 0
	body.set_meta(&"parkour_top_station", self)
	_generated.add_child(body)
	var pieces := ceili(geometry.length / 0.16)
	for i in pieces:
		var a := geometry.at(geometry.length * float(i) / pieces)
		var b := geometry.at(geometry.length * float(i + 1) / pieces)
		var offset := b - a
		var basis_at := Basis.looking_at(offset)
		var shape := BoxShape3D.new()
		shape.size = Vector3(COLLISION_WIDTH, COLLISION_DEPTH, offset.length() + 0.015)
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.transform = Transform3D(basis_at, a.lerp(b, 0.5) - basis_at.y * (COLLISION_DEPTH * 0.5 + 0.008))
		body.add_child(collision)


func _add_supports() -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.030
	cylinder.bottom_radius = 0.043
	cylinder.height = 1.0
	cylinder.radial_segments = 10
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.30, 0.23, 0.39)
	material.roughness = 0.8
	for index in _anchors.size():
		var anchor := _anchors[index]
		var contact := geometry.at(geometry.nearest_distance(anchor))
		contact.y -= BalanceRopePath.ROPE_RADIUS
		var center := anchor - Vector3.UP * BalanceRopePath.ROPE_RADIUS
		var offset := contact - center
		if offset.length_squared() < 0.0001:
			continue
		var brace := MeshInstance3D.new()
		brace.mesh = cylinder
		var override := _support_materials[index]
		brace.material_override = override if override != null else material
		brace.position = center.lerp(contact, 0.5)
		brace.basis = Basis(Quaternion(Vector3.UP, offset.normalized())).scaled_local(Vector3(1, offset.length(), 1))
		_generated.add_child(brace)
