extends Node3D
## Builds the lightweight practice course and its surrounding woodland.

const TREE_POSITIONS := [
	Vector3(-16.0, 0.0, -13.0), Vector3(16.0, 0.0, -14.0),
	Vector3(-17.0, 0.0, -2.0), Vector3(17.0, 0.0, -3.0),
	Vector3(-16.0, 0.0, 10.0), Vector3(16.0, 0.0, 11.0),
	Vector3(-9.0, 0.0, -17.0), Vector3(10.0, 0.0, -18.0),
]
const FLOWER_BEDS := [
	Vector3(-10.5, 0.0, 1.5), Vector3(9.0, 0.0, 0.5),
	Vector3(11.0, 0.0, -8.5), Vector3(-10.5, 0.0, -11.5),
]
const MEADOW_PATCHES := [
	Vector3(-11.0, 0.02, -4.0), Vector3(11.5, 0.02, 5.0),
	Vector3(11.0, 0.02, -13.0), Vector3(-12.0, 0.02, 11.0),
]

@onready var player: ChibiPlayer = $Player


func _ready() -> void:
	_build_periphery()


func _physics_process(_delta: float) -> void:
	# Falling below the course is a level rule, so the level owns respawning.
	if is_instance_valid(player) and player.chibi.global_position.y < -8.0:
		player.reset_player()


func _build_periphery() -> void:
	var trunk_material := _mat(Color("#9a654b"))
	var leaf_materials := [_mat(Color("#76b77e")), _mat(Color("#92c985")), _mat(Color("#6eae7a"))]
	for index in TREE_POSITIONS.size():
		_add_tree(TREE_POSITIONS[index], trunk_material, leaf_materials[index % leaf_materials.size()])
	_add_backdrop_hills()
	var patch_materials := [_mat(Color("#78985d")), _mat(Color("#87a66a"))]
	for index in MEADOW_PATCHES.size():
		var patch := SphereMesh.new()
		patch.radial_segments = 12
		patch.rings = 6
		_add_mesh("MeadowPatch", patch, patch_materials[index % patch_materials.size()],
			MEADOW_PATCHES[index], Vector3(1.6, 0.06, 0.9))
	var flower_colors := [Color("#ffde8a"), Color("#ffd1d8"), Color("#fff3b5")]
	for bed_index in FLOWER_BEDS.size():
		var center: Vector3 = FLOWER_BEDS[bed_index]
		for bloom_index in 3:
			var offset := Vector3(float(bloom_index - 1) * 0.45, 0.0,
				0.28 if bloom_index == 1 else -0.22)
			_add_flower(center + offset, _mat(flower_colors[
				(bed_index + bloom_index) % flower_colors.size()]))


func _add_tree(at: Vector3, trunk_material: StandardMaterial3D, leaf_material: StandardMaterial3D) -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.21
	trunk.bottom_radius = 0.29
	trunk.height = 1.8
	trunk.radial_segments = 8
	_add_mesh("TreeTrunk", trunk, trunk_material, at + Vector3.UP * 0.9)
	for layer in 3:
		var crown := CylinderMesh.new()
		crown.top_radius = 0.0
		crown.bottom_radius = [1.2, 0.94, 0.66][layer]
		crown.height = [1.65, 1.42, 1.18][layer]
		crown.radial_segments = 8
		var crown_y: float = [1.9, 2.75, 3.5][layer]
		_add_mesh("TreeCrown", crown, leaf_material, at + Vector3.UP * crown_y)


func _add_flower(at: Vector3, material: StandardMaterial3D) -> void:
	var stem_material := _mat(Color("#639567"))
	var stem_mesh := CylinderMesh.new()
	stem_mesh.top_radius = 0.025
	stem_mesh.bottom_radius = 0.04
	stem_mesh.height = 0.36
	_add_mesh("FlowerStem", stem_mesh, stem_material, at + Vector3.UP * 0.18)
	var bloom := SphereMesh.new()
	bloom.radius = 0.15
	bloom.height = 0.3
	_add_mesh("FlowerBloom", bloom, material, at + Vector3.UP * 0.44)


func _add_backdrop_hills() -> void:
	var hillside_materials := [_mat(Color("#88ad8c")), _mat(Color("#9abc99")), _mat(Color("#a4c49d"))]
	var placements := [
		[Vector3(-17.0, -1.0, -22.0), Vector3(10.0, 2.7, 5.0)],
		[Vector3(-3.0, -1.2, -26.0), Vector3(12.0, 3.1, 6.0)],
		[Vector3(13.0, -1.0, -23.0), Vector3(10.0, 2.7, 5.0)],
		[Vector3(21.0, -1.0, -11.0), Vector3(7.0, 2.3, 6.0)],
	]
	for index in placements.size():
		var hill := SphereMesh.new()
		hill.radial_segments = 16
		hill.rings = 8
		_add_mesh("BackdropHill", hill, hillside_materials[index % hillside_materials.size()],
			placements[index][0], placements[index][1])


func _add_mesh(label: String, mesh: Mesh, material: Material, at: Vector3,
		mesh_scale: Vector3 = Vector3.ONE) -> void:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.scale = mesh_scale
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(instance)


func _mat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	return material
