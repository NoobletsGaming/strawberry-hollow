extends SceneTree

## Builds and saves res://levels/first_steps/blockout/grove_blockout.tscn with
## persisted Station_A..N markers, Life Oak Blender GLBs + fitted collision,
## climbable BarkClimbCorner at F->G, CP3 Grove Flora (PLANT01-06, 09-12), and
## Handmade Grove Props (SET01-07) grounded accurately onto GroveTerrain.

const OUTPUT_SCENE := "res://levels/first_steps/blockout/grove_blockout.tscn"
const CONTROLLER_SCRIPT := preload("res://levels/first_steps/blockout/grove_blockout_controller.gd")
const LIFE_OAK_DIR := "res://assets/environment/woodland/life_oak/"
const GROVE_FLORA_DIR := "res://assets/environment/woodland/grove_flora/"
const GROVE_PROPS_DIR := "res://assets/environment/grove_props/"
const GROVE_TERRAIN_SCENE := preload("res://levels/first_steps/terrain/grove_terrain.tscn")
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
	"Station_L": Vector3(1.0, 3.0, -13.4),
	"Station_M": Vector3(2.0, 1.5, -37.0),
	"Station_N": Vector3(24.0, 2.2, -12.0),
}

const CLIMB_CORNER_POS := Vector3(-23.0, 4.30, 1.0)
const CLIMB_CORNER_ROT_Y := 0.20

var _root: Node3D
var _terrain: Terrain3D
var _terrain_cam: Camera3D


func _initialize() -> void:
	call_deferred("_build")


func _build() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://levels/first_steps/blockout"))

	_terrain_cam = Camera3D.new()
	root.add_child(_terrain_cam)
	_terrain_cam.current = true
	_terrain = GROVE_TERRAIN_SCENE.instantiate() as Terrain3D
	_terrain.clipmap_target = _terrain_cam
	root.add_child(_terrain)
	await process_frame
	await process_frame

	_root = CONTROLLER_SCRIPT.new() as Node3D
	_root.name = "GroveBlockout"

	# 1. Station stakes
	var stations_node := _add_group("Stations")
	for station_name in STATIONS:
		var marker := Marker3D.new()
		marker.name = station_name
		marker.position = STATIONS[station_name]
		stations_node.add_child(marker)
		marker.owner = _root

	# 2. Ancient Oak (TREE01, TREE02, TREE03) at M(2, 1.5, -37)
	var oak := _add_group("OldOak")
	var oak_origin := STATIONS["Station_M"]
	_add_glb_part(oak, "AncientTrunk", LIFE_OAK_DIR, "ancient_trunk", oak_origin, Vector3.ZERO, true)
	_add_glb_part(oak, "CrownLobes", LIFE_OAK_DIR, "crown_lobes", oak_origin, Vector3.ZERO, false)
	_add_glb_part(oak, "LowTasselLimb", LIFE_OAK_DIR, "low_tassel_limb", oak_origin, Vector3.ZERO, false)

	# 3. Walk Root & Elevated Bridge (TREE04, TREE09 at E)
	var walk_root := _add_group("WalkRootBridge")
	var e_xz := Vector3(-5.0, 0.0, 13.0)
	_add_glb_part(walk_root, "CrestAndArch", LIFE_OAK_DIR, "crest_and_arch", e_xz, Vector3.ZERO, true)
	_add_glb_part(walk_root, "BridgeOriginTail", LIFE_OAK_DIR, "bridge_origin_tail", e_xz, Vector3.ZERO, false)
	_add_glb_part(walk_root, "ShelfCapMossE", LIFE_OAK_DIR, "shelf_cap_moss_e", STATIONS["Station_E"], Vector3.ZERO, false)

	# 4. Sheltering Buttress framing K/L (TREE05)
	var buttress := _add_group("ShelteringButtress")
	_add_glb_part(buttress, "ButtressWest", LIFE_OAK_DIR, "buttress_west", Vector3.ZERO, Vector3.ZERO, true)
	_add_glb_part(buttress, "ButtressEast", LIFE_OAK_DIR, "buttress_east", Vector3.ZERO, Vector3.ZERO, true)

	# 5. Water Root (TREE06: M east flank toward H/I pool edge)
	var water_root := _add_group("WaterRoot")
	_add_glb_part(water_root, "WaterRootMesh", LIFE_OAK_DIR, "water_root", Vector3.ZERO, Vector3.ZERO, true)

	# 6. West Climb Spur (TREE07 climb assembly at F -> G, approach ramp, safe apron, G->E return ridge, TREE09 at G)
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
	_add_glb_part(west_spur, "ApproachRampF", LIFE_OAK_DIR, "approach_ramp_f", Vector3.ZERO, Vector3.ZERO, true)
	_add_glb_part(west_spur, "ClimbApron", LIFE_OAK_DIR, "climb_apron", CLIMB_CORNER_POS, Vector3(0.0, CLIMB_CORNER_ROT_Y, 0.0), true)
	_add_glb_part(west_spur, "ReturnRidgeGtoE", LIFE_OAK_DIR, "return_ridge_g_to_e", Vector3.ZERO, Vector3.ZERO, true)
	_add_glb_part(west_spur, "ShelfCapMossG", LIFE_OAK_DIR, "shelf_cap_moss_g", STATIONS["Station_G"], Vector3(0.0, CLIMB_CORNER_ROT_Y, 0.0), false)

	# 7. Distant perimeter trunks (TREE10, visual-only silhouette layer)
	var perimeter := _add_group("DistantTrunks")
	var far_specs := [
		["FarTrunkNW", "distant_trunk_a", Vector3(-48.0, 0.0, -34.0), 0.25],
		["FarTrunkW", "distant_trunk_b", Vector3(-52.0, 0.0, 20.0), 1.40],
		["FarTrunkNE", "distant_trunk_a", Vector3(46.0, 0.0, -36.0), -0.90],
		["FarTrunkE", "distant_trunk_b", Vector3(52.0, 0.0, 18.0), 2.15],
		["ConvexScreenN", "distant_trunk_c", Vector3(31.0, 0.0, -25.0), -0.35],
	]
	for spec in far_specs:
		_add_glb_part(perimeter, spec[0], LIFE_OAK_DIR, spec[1], spec[2], Vector3(0.0, spec[3], 0.0), false)

	# 8. Grove Flora (PLANT01, PLANT04, PLANT05, PLANT06, PLANT09, PLANT10, PLANT12 - part of world & scale)
	var flora := _add_group("GroveFlora")
	_add_glb_part(flora, "LeafShelterA", GROVE_FLORA_DIR, "leaf_shelter", STATIONS["Station_A"], Vector3.ZERO, false)
	_add_glb_part(flora, "TorsoSeedC", GROVE_FLORA_DIR, "torso_seed", _ground(-9.1, 30.8, 0.0), Vector3(0.0, 0.45, 0.0), false)
	# PLANT05 Tassels hanging from LowTasselLimb tip & twig forks above Station I
	_add_glb_part(flora, "TasselClusterMain", GROVE_FLORA_DIR, "tassel_cluster_a", Vector3(16.6, 10.65, 1.5), Vector3(0.0, 0.2, 0.0), false)
	_add_glb_part(flora, "TasselClusterTwigB", GROVE_FLORA_DIR, "tassel_cluster_b", Vector3(12.2, 11.0, -0.4), Vector3(0.0, -0.6, 0.0), false)
	_add_glb_part(flora, "TasselClusterBrushed", GROVE_FLORA_DIR, "tassel_brushed", Vector3(18.2, 10.4, 1.2), Vector3(0.0, 0.9, 0.0), false)
	# PLANT06 Bell cups at I beneath tassels
	_add_glb_part(flora, "BellCupHeroI", GROVE_FLORA_DIR, "bell_cup_hero", _ground(15.8, 1.4, -0.02), Vector3(0.0, -0.45, 0.0), false)
	_add_glb_part(flora, "BellCupDressAI", GROVE_FLORA_DIR, "bell_cup_dress_a", _ground(16.4, 0.2, -0.02), Vector3(0.0, 0.80, 0.0), false)
	_add_glb_part(flora, "BellCupDressBI", GROVE_FLORA_DIR, "bell_cup_dress_b", _ground(15.1, -1.0, -0.02), Vector3(0.0, -1.35, 0.0), false)
	# PLANT09 Fungi family (F & H dry bank edges; solid broad cap + decorative button)
	_add_glb_part(flora, "FungiBroadF", GROVE_FLORA_DIR, "fungi_broad_cap", _ground(-17.4, 18.4, -0.02), Vector3(0.0, 0.5, 0.0), true)
	_add_glb_part(flora, "FungiButtonF", GROVE_FLORA_DIR, "fungi_button", _ground(-16.9, 17.7, -0.02), Vector3(0.0, -0.4, 0.0), false)
	_add_glb_part(flora, "FungiBroadH", GROVE_FLORA_DIR, "fungi_broad_cap", _ground(13.8, 8.6, -0.02), Vector3(0.0, -1.1, 0.0), true)
	_add_glb_part(flora, "FungiButtonH", GROVE_FLORA_DIR, "fungi_button", _ground(14.3, 9.1, -0.02), Vector3(0.0, 0.6, 0.0), false)
	# PLANT10 Folded dew leaf cantilevered over H pool edge
	_add_glb_part(flora, "FoldedDewLeafH", GROVE_FLORA_DIR, "folded_dew_leaf", _ground(8.7, 11.4, 0.04), Vector3(0.0, 1.32, 0.0), false)
	# PLANT12 Canopy skirt & litter beyond N & west edge (no doorway-shaped false exits)
	_add_glb_part(flora, "CanopySkirtN1", GROVE_FLORA_DIR, "canopy_skirt_a", _ground(29.8, -15.6, -0.04), Vector3(0.0, -0.8, 0.0), false)
	_add_glb_part(flora, "CanopySkirtN2", GROVE_FLORA_DIR, "canopy_skirt_b", _ground(32.5, -10.5, -0.04), Vector3(0.0, 0.5, 0.0), false)
	_add_glb_part(flora, "BoundaryLitterN", GROVE_FLORA_DIR, "boundary_litter", _ground(27.8, -9.2, 0.0), Vector3(0.0, 0.4, 0.0), false)
	_add_glb_part(flora, "BoundaryLitterNW", GROVE_FLORA_DIR, "boundary_litter", _ground(-28.0, 7.5, 0.0), Vector3(0.0, -1.2, 0.0), false)
	_add_glb_part(flora, "CanopySkirtW", GROVE_FLORA_DIR, "canopy_skirt_a", _ground(-26.5, 24.5, -0.04), Vector3(0.0, 1.3, 0.0), false)

	# 9. Handmade Props & Resting Shelf (STRUCTURAL SET03, SET04)
	var props := _add_group("HandmadeProps")
	_add_glb_part(props, "DewShellA", GROVE_PROPS_DIR, "dew_shell", _ground(-13.3, 48.2, -0.01), Vector3(0.0, -0.35, 0.0), false)
	_add_glb_part(props, "RestingShelfD", GROVE_PROPS_DIR, "berry_resting_shelf", _ground(5.2, 24.4, -0.06), Vector3(0.0, -0.55, 0.0), true)
	_add_glb_part(props, "RestingShelfJ", GROVE_PROPS_DIR, "berry_resting_shelf", _ground(3.8, -6.4, -0.08), Vector3(0.0, 0.35, 0.0), true)

	# 10. StoryBeats (hidden automatically when GroveBlockoutController.neutral_mode = true!)
	var story := _add_group("StoryBeats")
	_add_glb_part(story, "BerryRevealB", GROVE_FLORA_DIR, "berry_reveal_plant", _ground(-10.4, 39.2, -0.01), Vector3(0.0, 0.48, 0.0), false)
	_add_glb_part(story, "LooseBerryD", GROVE_FLORA_DIR, "loose_berry", _ground(4.1, 24.9, 0.0), Vector3(0.0, 0.3, 0.0), false)
	_add_glb_part(story, "BerrySlingD", GROVE_PROPS_DIR, "berry_sling_taut", _ground(4.1, 24.9, 0.01), Vector3(0.0, 0.3, 0.0), false)
	_add_glb_part(story, "AcornCupGUpright", GROVE_PROPS_DIR, "acorn_cup_upright", Vector3(-21.6, 8.00, 2.2), Vector3(0.0, 0.25, 0.0), false)
	_add_glb_part(story, "AcornCupGSide", GROVE_PROPS_DIR, "acorn_cup_side", Vector3(-21.35, 8.00, 2.38), Vector3(0.0, 1.15, 0.0), false)
	_add_glb_part(story, "AcornCupKChipped", GROVE_PROPS_DIR, "acorn_cup_chipped", _ground(-6.3, -12.6, 0.0), Vector3(0.0, -0.7, 0.0), false)
	_add_glb_part(story, "DewWebH", GROVE_PROPS_DIR, "dew_web", _ground(8.0, 10.6, 0.04), Vector3(0.0, 0.85, 0.0), false)
	_add_glb_part(story, "SocksTwigLineJ", GROVE_PROPS_DIR, "socks_twig_line", Vector3(-8.4, 3.65, -13.0), Vector3(0.0, 0.55, 0.0), false)
	_add_glb_part(story, "WovenBasketJ", GROVE_PROPS_DIR, "woven_basket", _ground(2.4, -5.6, 0.0), Vector3(0.0, -0.4, 0.0), false)
	_add_glb_part(story, "PocketBirthBudL", GROVE_FLORA_DIR, "pocket_birth_bud", _ground(1.5, -13.65, -0.02), Vector3(0.0, 0.35, 0.0), false)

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
	_terrain.free()
	_terrain_cam.free()
	quit(0)


func _ground(x: float, z: float, y_bias: float = 0.0) -> Vector3:
	var h := 0.0
	if _terrain != null and _terrain.data != null:
		var sampled := _terrain.data.get_height(Vector3(x, 0.0, z))
		if is_finite(sampled):
			h = sampled
	return Vector3(x, h + y_bias, z)


func _add_glb_part(parent: Node3D, node_name: String, base_dir: String, slug: String, pos: Vector3, rot: Vector3, with_collision: bool) -> Node3D:
	var holder := Node3D.new()
	holder.name = node_name
	holder.position = pos
	holder.rotation = rot
	parent.add_child(holder)
	holder.owner = _root

	var glb_path := "%s%s.glb" % [base_dir, slug]
	var glb_ps := load(glb_path) as PackedScene
	if glb_ps == null:
		push_error("Missing GLB: %s" % glb_path)
		return holder
	var visual := glb_ps.instantiate() as Node3D
	visual.name = "Visual"
	holder.add_child(visual)
	visual.owner = _root

	if with_collision:
		var col_path := "%scollision/%s_collision.tres" % [base_dir, slug]
		var shape := load(col_path) as Shape3D
		if shape == null:
			push_error("Missing collision resource: %s" % col_path)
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
