class_name ParkourLine
extends ParkourLineCapability

## Unified ZipLine & SlothCrawl (RopeLine) station ported 1:1 from BP_ParkourLine:
## 12-segment dynamically sagging rope (tent+parabola blend), Unreal spring rebound,
## forgiving grab envelope, and hanging handlebar pulley for ZipLine.

const SEGMENTS := 12
const PALETTE := preload("res://features/stations/station_palette.gd")
const HandleVisual := preload("res://features/stations/core/chibi_swing_handle_visual.gd")

var _seg_meshes: Array[MeshInstance3D] = []
var _pulley: Node3D = null
var _zip_handle: Node3D = null


func _ready() -> void:
	super._ready()
	_build_visuals()
	_update_rope_visual()


func _build_visuals() -> void:
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = PALETTE.SUPPORT
	post_mat.roughness = 0.72

	for end_pt in [Vector3.ZERO, end_offset]:
		var cap := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.10
		sph.height = 0.20
		cap.mesh = sph
		cap.position = end_pt
		cap.material_override = post_mat
		add_child(cap)

	var rope_mat := StandardMaterial3D.new()
	rope_mat.albedo_color = PALETTE.MINT if is_zip_line else PALETTE.PEACH
	rope_mat.roughness = 0.80

	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.032
	cyl.bottom_radius = 0.032
	cyl.height = 1.0
	for i in SEGMENTS:
		var m := MeshInstance3D.new()
		m.name = "RopeSeg_%02d" % i
		m.mesh = cyl
		m.material_override = rope_mat
		add_child(m)
		_seg_meshes.append(m)

	if is_zip_line:
		_pulley = Node3D.new()
		_pulley.name = "ZipPulley"
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = PALETTE.PEACH
		pmat.roughness = 0.65

		# The wheel stays on the line ahead of the rider. The shared handle
		# keeps the hands near their original height while clearing the head.
		var wheel := MeshInstance3D.new()
		wheel.name = "PulleyWheel"
		var wcyl := CylinderMesh.new()
		wcyl.top_radius = 0.08
		wcyl.bottom_radius = 0.08
		wcyl.height = 0.10
		wheel.mesh = wcyl
		wheel.rotation.z = PI * 0.5
		wheel.material_override = pmat
		var line_heading := Vector3(end_offset.x, 0.0, end_offset.z).normalized()
		var pulley_basis := Basis.looking_at(line_heading, Vector3.UP)
		wheel.position = pulley_basis.inverse() * end_offset.normalized() * 0.35
		_pulley.add_child(wheel)

		_zip_handle = Node3D.new()
		_zip_handle.name = "Handle"
		# Tilt the yoke about its grip axis so the knot and strap clear the
		# rider's head. Keep both grip centers at the authored hand height.
		var handle_basis := Basis(Vector3.RIGHT, deg_to_rad(-65.0))
		var grip_center := Vector3(0.0, -ParkourRopeSwingCapability.GRIP_DROP,
			ParkourRopeSwingCapability.GRIP_BACKSET)
		var grip_midpoint := Vector3(0.0, -0.75, -0.14)
		_zip_handle.transform = Transform3D(handle_basis, grip_midpoint - handle_basis * grip_center)
		_pulley.add_child(_zip_handle)
		var strap := MeshInstance3D.new()
		strap.name = "PulleyStrap"
		var scyl := CylinderMesh.new()
		scyl.top_radius = 0.02
		scyl.bottom_radius = 0.02
		var strap_vector := wheel.position - _zip_handle.position
		scyl.height = strap_vector.length()
		strap.mesh = scyl
		strap.position = _zip_handle.position.lerp(wheel.position, 0.5)
		strap.quaternion = Quaternion(Vector3.UP, strap_vector.normalized())
		strap.material_override = post_mat
		_pulley.add_child(strap)

		var grip_mat := StandardMaterial3D.new()
		grip_mat.albedo_color = PALETTE.CORAL
		grip_mat.roughness = 0.72
		HandleVisual.build(_zip_handle, grip_mat)
		add_child(_pulley)


func get_pulley_handle_world_pos() -> Vector3:
	if _pulley != null:
		# Preserve the original pulley reference point for existing callers.
		return _pulley.to_global(Vector3(0.0, -0.76, 0.0))
	return get_rope_world_pos_at_t(_rider_t) - Vector3(0.0, 0.76, 0.0)


func get_pulley_node() -> Node3D:
	return _pulley


func get_pulley_hand_grip_local(side: int) -> Vector3:
	var lateral := (-0.5 if side == 0 else 0.5) * ParkourRopeSwingCapability.GRIP_SPACING
	var grip := Vector3(lateral, -ParkourRopeSwingCapability.GRIP_DROP,
		ParkourRopeSwingCapability.GRIP_BACKSET)
	if _zip_handle == null:
		return grip + Vector3.UP * 0.02
	return _zip_handle.transform * grip + Vector3.UP * 0.02


func _update_pulley_visual() -> void:
	if _pulley == null:
		return
	var pt := _rider_t if _has_rider else 0.0
	_pulley.position = get_rope_local_pos_at_u(pt)
	var dir := Vector3(end_offset.x, 0.0, end_offset.z).normalized()
	if dir.length_squared() > 0.01:
		_pulley.basis = Basis.looking_at(dir, Vector3.UP)


func _update_rope_visual() -> void:
	for i in SEGMENTS:
		var u0 := float(i) / float(SEGMENTS)
		var u1 := float(i + 1) / float(SEGMENTS)
		var p0 := get_rope_local_pos_at_u(u0)
		var p1 := get_rope_local_pos_at_u(u1)
		var seg_vec := p1 - p0
		var seg_len := seg_vec.length()
		var m := _seg_meshes[i]
		m.position = (p0 + p1) * 0.5
		if seg_len > 1e-4:
			var up_dir := seg_vec / seg_len
			var ref := Vector3.RIGHT if absf(up_dir.x) < 0.9 else Vector3.FORWARD
			var x_ax := up_dir.cross(ref).normalized()
			var z_ax := x_ax.cross(up_dir).normalized()
			m.basis = Basis(x_ax, up_dir, z_ax)
			m.scale = Vector3(1.0, seg_len + 0.025, 1.0)
	_update_pulley_visual()


func _update_capability_visuals() -> void:
	if is_zip_line:
		_update_pulley_visual()
	else:
		_update_rope_visual()
