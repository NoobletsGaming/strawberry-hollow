extends Node3D
## A small bone needle and a curved flax end. Coordinates passed to pose() are
## in the skeleton's space, so the thread stays with the held fabric.

const LENGTH := .117
const SIDES := 5
const STEPS := 12

var _needle: Node3D
var _strand := ImmediateMesh.new()
var _view: MeshInstance3D
var _flax := StandardMaterial3D.new()


func setup() -> void:
	if _needle != null:
		return
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("f1d0aa")
	metal.metallic = 0.63
	metal.roughness = 0.33
	_needle = Node3D.new()
	add_child(_needle)
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.00042
	shaft.bottom_radius = 0.0021
	shaft.height = LENGTH
	shaft.radial_segments = 7
	shaft.rings = 1
	var pin := MeshInstance3D.new()
	pin.mesh = shaft
	pin.material_override = metal
	pin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_needle.add_child(pin)
	var eye := TorusMesh.new()
	eye.outer_radius = 0.0053
	eye.inner_radius = 0.0022
	eye.rings = 10
	eye.ring_segments = 5
	var loop := MeshInstance3D.new()
	loop.mesh = eye
	loop.material_override = metal
	loop.rotation.x = PI * 0.5
	loop.position.y = -LENGTH * 0.5
	loop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_needle.add_child(loop)
	_flax.albedo_color = Color("ffbd58")
	_flax.roughness = 0.79
	_flax.cull_mode = BaseMaterial3D.CULL_DISABLED
	_view = MeshInstance3D.new()
	_view.mesh = _strand
	_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_view)
	hide()


func pose(rig_frame: Transform3D, tip: Vector3, axis: Vector3, seam: Vector3, amount: float, pull: float) -> void:
	if _needle == null:
		return
	visible = amount > 0.01
	if not visible:
		return
	global_transform = rig_frame
	var direction := axis.normalized()
	_needle.transform = Transform3D(Basis(Quaternion(Vector3.UP, -direction)), tip + direction * LENGTH * 0.5)
	var start := tip + direction * LENGTH
	var bow := Vector3(.042, -.07, .075) * (.80 + pull)
	var control_a := start + direction * 0.012 + bow
	var control_b := seam + bow
	_strand.clear_surfaces()
	_strand.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _flax)
	var previous := PackedVector3Array()
	var previous_normals := PackedVector3Array()
	for i in STEPS + 1:
		var t := float(i) / STEPS
		var p := start.bezier_interpolate(control_a, control_b, seam, t)
		var tangent := (start.bezier_interpolate(control_a, control_b, seam, minf(1.0, t + 0.01))
			- start.bezier_interpolate(control_a, control_b, seam, maxf(0.0, t - 0.01))).normalized()
		var side := tangent.cross(Vector3.UP).normalized()
		if side.length_squared() < 0.1:
			side = tangent.cross(Vector3.RIGHT).normalized()
		var across := tangent.cross(side).normalized()
		var ring := PackedVector3Array()
		var normals := PackedVector3Array()
		for j in SIDES:
			var angle := TAU * float(j) / SIDES
			var n := side * cos(angle) + across * sin(angle)
			ring.append(p + n * .0021 * amount)
			normals.append(n)
		if i > 0:
			for j in SIDES:
				var k := (j + 1) % SIDES
				_vertex(previous[j], previous_normals[j])
				_vertex(ring[j], normals[j])
				_vertex(previous[k], previous_normals[k])
				_vertex(previous[k], previous_normals[k])
				_vertex(ring[j], normals[j])
				_vertex(ring[k], normals[k])
		previous = ring
		previous_normals = normals
	_strand.surface_end()


func _vertex(p: Vector3, n: Vector3) -> void:
	_strand.surface_set_normal(n)
	_strand.surface_add_vertex(p)
