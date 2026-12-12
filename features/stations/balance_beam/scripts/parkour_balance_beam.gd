@tool
class_name ParkourBalanceBeam
extends Node3D

## Narrow balance beam (runs along local -Z from 0 to beam_length).

const PALETTE := preload("res://features/stations/station_palette.gd")
const TOP_HEIGHT_TOLERANCE := 0.10

@export_range(1.0, 32.0, 0.25, "or_less", "or_greater") var beam_length: float = 8.0:
	set(value):
		beam_length = value
		_update_editor_preview()

@export_range(0.05, 1.0, 0.01, "or_less", "or_greater") var beam_radius: float = 0.14:
	set(value):
		beam_radius = value
		_update_editor_preview()

@export var show_default_mesh := true:
	set(value):
		show_default_mesh = value
		_update_editor_preview()

func _ready() -> void:
	if Engine.is_editor_hint():
		_update_editor_preview()
		return
	_build_beam()


func _update_editor_preview() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return

	var preview := get_node_or_null("EditorPreview") as MeshInstance3D
	if not show_default_mesh:
		if preview != null:
			preview.visible = false
		return

	if preview == null:
		preview = _create_default_mesh()
		preview.name = "EditorPreview"
		add_child(preview)
	preview.visible = true
	_configure_default_mesh(preview)


func foot_surface(at: Vector3) -> Transform3D:
	var lateral := at.z * beam_radius
	var height := sqrt(maxf(0.0, beam_radius * beam_radius - lateral * lateral))
	var local := Transform3D(Basis(Vector3.BACK, atan2(-lateral, height)), Vector3(lateral, height + at.y, -at.x))
	return get_global_transform_interpolated() * local


func _build_beam() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.set_meta(&"parkour_top_station", self)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(beam_radius * 2.0, beam_radius * 2.0, beam_length)
	col.shape = box
	col.position = Vector3(0.0, 0.0, -beam_length * 0.5)
	body.add_child(col)

	if show_default_mesh:
		body.add_child(_create_default_mesh())
	add_child(body)


func _create_default_mesh() -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	_configure_default_mesh(mesh)
	return mesh


func _configure_default_mesh(mesh: MeshInstance3D) -> void:
	var cylinder := mesh.mesh as CylinderMesh
	if cylinder == null:
		cylinder = CylinderMesh.new()
		mesh.mesh = cylinder
	cylinder.top_radius = beam_radius
	cylinder.bottom_radius = beam_radius
	cylinder.height = beam_length
	mesh.position = Vector3(0.0, 0.0, -beam_length * 0.5)
	mesh.rotation.x = PI * 0.5
	var material := mesh.material_override as StandardMaterial3D
	if material == null:
		material = StandardMaterial3D.new()
		mesh.material_override = material
	material.albedo_color = PALETTE.LAVENDER
	material.roughness = 0.72


func land_on_top(player: ParkourController, impact_velocity: float, was_on_floor: bool) -> bool:
	if not is_instance_valid(player):
		return false
	var read_view := player.get_read_view()
	if not read_view.is_available() or read_view.get_movement_mode() != "Locomotion":
		return false
	if not was_on_floor and impact_velocity > 1.5:
		return false
	var local_feet := to_local(read_view.get_world_position())
	var radius := player.config.capsule_radius
	if absf(local_feet.y - beam_radius) > TOP_HEIGHT_TOLERANCE:
		return false
	if absf(local_feet.x) > beam_radius + radius + 0.025:
		return false
	if local_feet.z > radius + 0.025 or local_feet.z < -beam_length - radius - 0.025:
		return false
	# A floor-supported walk-on is valid too; the controller reports this only
	# when the beam itself supplied the current floor contact.
	return player.try_enter_balance_beam(self)
