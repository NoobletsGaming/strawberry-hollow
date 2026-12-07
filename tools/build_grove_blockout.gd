extends SceneTree

## Builds and saves res://levels/first_steps/blockout/grove_blockout.tscn with
## persisted Station_A..N markers, Life Oak Blender GLBs + fitted collision,
## climbable BarkClimbCorner at F->G, shelter proxies, and scale gauges.

const OUTPUT_SCENE := "res://levels/first_steps/blockout/grove_blockout.tscn"
const CONTROLLER_SCRIPT := preload("res://levels/first_steps/blockout/grove_blockout_controller.gd")
const LIFE_OAK_DIR := "res://assets/environment/woodland/life_oak/"
const BARK_CLIMB_SCENE := preload("res://levels/first_steps/climb/bark_climb_corner.tscn")

const STATIONS := {
	"Station_A": Vector3(-15.0, 2.0, 48.0),
	"Station_B": Vector3(-12.0, 3.0, 40.0),
	"Station_C": Vector3(-7.0, 3.5, 30.0),
	"Station_D": Vector3(3.0, 0.8, 24.0),
	"Station_E": Vector3(-5.0, 5.0, 13.0),
	"Station_F": Vector3(-20.0, 2.0, 16.0),
	"Station_G": Vector3(-23.0, 8.0, 1.0),
	"Station_H": Vector3(9.0, 0.4, 12.0),
	"Station_I": Vector3(14.0, 1.4, 0.0),
	"Station_J": Vector3(0.0, 2.0, -4.0),
	"Station_K": Vector3(-5.0, 3.0, -12.0),
	"Station_L": Vector3(1.0, 3.0, -17.0),
	"Station_M": Vector3(2.0, 1.5, -37.0),
	"Station_N": Vector3(24.0, 2.2, -12.0),
}

const CLIMB_CORNER_POS := Vector3(-23.0, 4.30, 1.0)
const CLIMB_CORNER_ROT_Y := 0.20

var _root: Node3D


func _initialize() -> void:
	call_deferred("_build")


func _build() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://levels/first_steps/blockout"))

	_root = CONTROLLER_SCRIPT.new() as Node3D
	_root.name = "GroveBlockout"

	var mat_moss_top := _mat(Color(0.35, 0.48, 0.26, 1.0), 0.90)
	var mat_leaf := _mat(Color(0.28, 0.46, 0.24, 1.0), 0.84)
	var mat_gauge_berry := _mat(Color(0.76, 0.16, 0.16, 1.0), 0.55)
	var mat_gauge_seed := _mat(Color(0.72, 0.59, 0.36, 1.0), 0.78)

	# 1. Station stakes
	var stations_node := _add_group("Stations")
	for station_name in STATIONS:
		var marker := Marker3D.new()
		marker.name = station_name
		marker.position = STATIONS[station_name]
		stations_node.add_child(marker)
		marker.owner = _root

	# 2. Scale gauges (hidden in neutral_mode)
	var gauges := _add_group("ScaleGauges")
	_add_sphere(gauges, "EyeBerryGauge", Vector3(-10.4, 3.85, 39.8), 0.38, mat_gauge_berry, false)
	_add_sphere(gauges, "TorsoSeedGauge", Vector3(-9.2, 3.74, 30.8), 0.24, mat_gauge_seed, false)

	# 3. Shelter proxy (A -> B): replaced visually with PLANT01 in CP3.
	var shelter := _add_group("LeafShelterProxy")
	_add_box(shelter, "LeafCanopyRoof", Vector3(-13.8, 6.8, 44.5), Vector3(7.4, 0.35, 9.6), Vector3(-0.08, -0.32, 0.08), mat_leaf, false)
	_add_box(shelter, "LeafCurtainBack", Vector3(-19.8, 4.2, 51.2), Vector3(0.55, 4.4, 7.6), Vector3(0.0, 0.62, 0.12), mat_leaf, true)
	_add_box(shelter, "LeafCurlFlank", Vector3(-14.9, 4.2, 42.6), Vector3(5.6, 4.8, 0.70), Vector3(0.06, -0.26, 0.0), mat_leaf, true)

	# 4. Ancient Oak (TREE01, TREE02, TREE03) at M(2, 1.5, -37)
	var oak := _add_group("OldOak")
	var oak_origin := STATIONS["Station_M"]
	_add_life_oak_part(oak, "AncientTrunk", "ancient_trunk", oak_origin, Vector3.ZERO, true)
	_add_life_oak_part(oak, "CrownLobes", "crown_lobes", oak_origin, Vector3.ZERO, false)
	_add_life_oak_part(oak, "LowTasselLimb", "low_tassel_limb", oak_origin, Vector3.ZERO, false)

	# 5. Walk Root & Elevated Bridge (TREE04, TREE09 at E)
	var walk_root := _add_group("WalkRootBridge")
	var e_xz := Vector3(-5.0, 0.0, 13.0)
	_add_life_oak_part(walk_root, "CrestAndArch", "crest_and_arch", e_xz, Vector3.ZERO, true)
	_add_life_oak_part(walk_root, "BridgeOriginTail", "bridge_origin_tail", e_xz, Vector3.ZERO, false)
	_add_life_oak_part(walk_root, "ShelfCapMossE", "shelf_cap_moss_e", STATIONS["Station_E"], Vector3.ZERO, false)

	# 6. Sheltering Buttress framing K/L (TREE05) + mossy floor cushion at K
	var buttress := _add_group("ShelteringButtress")
	_add_life_oak_part(buttress, "ButtressWest", "buttress_west", Vector3.ZERO, Vector3.ZERO, true)
	_add_life_oak_part(buttress, "ButtressEast", "buttress_east", Vector3.ZERO, Vector3.ZERO, true)
	_add_cylinder(buttress, "MossSeatPadK", Vector3(-5.0, 2.91, -12.0), 2.3, 2.5, 0.18, mat_moss_top, true)

	# 7. Water Root (TREE06: M east flank toward H/I pool edge)
	var water_root := _add_group("WaterRoot")
	_add_life_oak_part(water_root, "WaterRootMesh", "water_root", Vector3.ZERO, Vector3.ZERO, true)

	# 8. West Climb Spur (TREE07 climb assembly at F -> G, approach ramp, safe apron, G->E return ridge, TREE09 at G)
	var west_spur := _add_group("WestClimbSpur")
	var climb_corner := BARK_CLIMB_SCENE.instantiate() as Node3D
	climb_corner.name = "BarkClimbCorner"
	climb_corner.position = CLIMB_CORNER_POS
	climb_corner.rotation.y = CLIMB_CORNER_ROT_Y
	west_spur.add_child(climb_corner)
	climb_corner.owner = _root
	if climb_corner.has_method("ensure_collision_nodes"):
		climb_corner.call("ensure_collision_nodes", _root)
	else:
		push_error("BarkClimbCorner missing ensure_collision_nodes")
	# Approach Ramp F -> Apron, Safe Fall-Catch Apron (kept OUTSIDE climbable_wall group!), Return Ridge G -> E
	_add_life_oak_part(west_spur, "ApproachRampF", "approach_ramp_f", Vector3.ZERO, Vector3.ZERO, true)
	_add_life_oak_part(west_spur, "ClimbApron", "climb_apron", CLIMB_CORNER_POS, Vector3(0.0, CLIMB_CORNER_ROT_Y, 0.0), true)
	_add_life_oak_part(west_spur, "ReturnRidgeGtoE", "return_ridge_g_to_e", Vector3.ZERO, Vector3.ZERO, true)
	_add_life_oak_part(west_spur, "ShelfCapMossG", "shelf_cap_moss_g", STATIONS["Station_G"], Vector3(0.0, CLIMB_CORNER_ROT_Y, 0.0), false)

	# 9. Distant perimeter trunks (TREE10, visual-only silhouette layer)
	var perimeter := _add_group("DistantTrunks")
	var far_specs := [
		["FarTrunkNW", "distant_trunk_a", Vector3(-48.0, 0.0, -34.0), 0.25],
		["FarTrunkW", "distant_trunk_b", Vector3(-52.0, 0.0, 20.0), 1.40],
		["FarTrunkNE", "distant_trunk_a", Vector3(46.0, 0.0, -36.0), -0.90],
		["FarTrunkE", "distant_trunk_b", Vector3(52.0, 0.0, 18.0), 2.15],
		["ConvexScreenN", "distant_trunk_c", Vector3(31.0, 0.0, -25.0), -0.35],
	]
	for spec in far_specs:
		_add_life_oak_part(perimeter, spec[0], spec[1], spec[2], Vector3(0.0, spec[3], 0.0), false)

	var packed := PackedScene.new()
	var pack_err := packed.pack(_root)
	if pack_err != OK:
		push_error("Failed to pack GroveBlockout: %d" % pack_err)
		quit(1)
		return
	var save_err := ResourceSaver.save(packed, OUTPUT_SCENE)
	if save_err != OK:
		push_error("Failed to save %s: %d" % [OUTPUT_SCENE, save_err])
		quit(1)
		return
	print("Saved GroveBlockout scene to ", OUTPUT_SCENE)
	_root.free()
	quit(0)


func _add_life_oak_part(parent: Node3D, node_name: String, slug: String, pos: Vector3, rot: Vector3, with_collision: bool) -> Node3D:
	var holder := Node3D.new()
	holder.name = node_name
	holder.position = pos
	holder.rotation = rot
	parent.add_child(holder)
	holder.owner = _root

	var glb_path := "%s%s.glb" % [LIFE_OAK_DIR, slug]
	var glb_ps := load(glb_path) as PackedScene
	if glb_ps == null:
		push_error("Missing Life Oak GLB: %s" % glb_path)
		return holder
	var visual := glb_ps.instantiate() as Node3D
	visual.name = "Visual"
	holder.add_child(visual)
	visual.owner = _root

	if with_collision:
		var col_path := "%scollision/%s_collision.tres" % [LIFE_OAK_DIR, slug]
		var shape := load(col_path) as Shape3D
		if shape == null:
			push_error("Missing Life Oak collision resource: %s" % col_path)
		else:
			var body := StaticBody3D.new()
			body.name = "Col"
			body.collision_layer = 1
			body.collision_mask = 1
			var cs := CollisionShape3D.new()
			cs.name = "Shape"
			cs.shape = shape
			body.add_child(cs)
			holder.add_child(body)
			body.owner = _root
			cs.owner = _root
	return holder


func _add_group(group_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = group_name
	_root.add_child(n)
	n.owner = _root
	return n


func _mat(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m


func _add_box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, rot: Vector3, mat: Material, with_collision: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos
	mi.rotation = rot
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	mi.owner = _root
	if with_collision:
		var body := StaticBody3D.new()
		body.name = "Col"
		var col := CollisionShape3D.new()
		col.name = "Shape"
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
		mi.add_child(body)
		body.owner = _root
		col.owner = _root


func _add_sphere(parent: Node3D, node_name: String, pos: Vector3, radius: float, mat: Material, with_collision: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 18
	mesh.rings = 10
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	mi.owner = _root
	if with_collision:
		var body := StaticBody3D.new()
		body.name = "Col"
		var col := CollisionShape3D.new()
		col.name = "Shape"
		var shape := SphereShape3D.new()
		shape.radius = radius
		col.shape = shape
		body.add_child(col)
		mi.add_child(body)
		body.owner = _root
		col.owner = _root


func _add_cylinder(parent: Node3D, node_name: String, pos: Vector3, top_r: float, bot_r: float, height: float, mat: Material, with_collision: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bot_r
	mesh.height = height
	mesh.radial_segments = 24
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	mi.owner = _root
	if with_collision:
		var body := StaticBody3D.new()
		body.name = "Col"
		var col := CollisionShape3D.new()
		col.name = "Shape"
		var shape := CylinderShape3D.new()
		shape.radius = bot_r
		shape.height = height
		col.shape = shape
		body.add_child(col)
		mi.add_child(body)
		body.owner = _root
		col.owner = _root
