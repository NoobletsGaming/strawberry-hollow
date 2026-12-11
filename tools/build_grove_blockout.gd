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
const ROUTE_DECK_HALF_WIDTH := 1.38
const ROUTE_DECK_THICKNESS := 0.24

# Existing gameplay route tops sampled from the authored Grove collisions.
# These profiles keep the established crest, return and approach elevations;
# the visible bark deck and its trimesh collision are generated together.
const CREST_DECK_POINTS := [
	Vector3(-7.0, 3.50, 30.0),
	Vector3(-6.7, 3.84, 27.25),
	Vector3(-6.4, 4.18, 24.5),
	Vector3(-6.1, 4.43, 21.75),
	Vector3(-5.8, 4.68, 19.0),
	Vector3(-5.4, 4.84, 16.0),
	Vector3(-5.0, 5.0, 13.0),
	Vector3(-4.25, 4.66, 10.2),
	Vector3(-3.5, 4.32, 7.4),
	Vector3(-2.75, 3.60, 4.6),
	Vector3(-2.0, 2.80, 1.8),
	Vector3(-1.5, 2.20, 0.35),
	Vector3(-1.0, 2.0, -1.1),
	Vector3(-0.5, 2.0, -2.55),
	Vector3(0.0, 2.0, -4.0),
]
const RETURN_DECK_POINTS := [
	Vector3(-23.0, 8.0, 1.0),
	Vector3(-21.0, 7.97, 2.3),
	Vector3(-19.625, 7.71, 3.225),
	Vector3(-18.25, 7.45, 4.15),
	Vector3(-16.875, 7.20, 5.075),
	Vector3(-15.5, 6.95, 6.0),
	Vector3(-14.125, 6.70, 6.9),
	Vector3(-12.75, 6.46, 7.8),
	Vector3(-11.375, 6.21, 8.7),
	Vector3(-10.0, 5.96, 9.6),
	Vector3(-8.75, 5.72, 10.45),
	Vector3(-7.5, 5.48, 11.3),
	Vector3(-6.25, 5.24, 12.15),
	Vector3(-5.0, 5.0, 13.0),
]
const APPROACH_DECK_POINTS := [
	Vector3(-20.0, 2.0, 16.0),
	Vector3(-20.5315, 2.63, 13.3275),
	Vector3(-21.063, 3.29, 10.655),
	Vector3(-21.5945, 3.93, 7.9825),
	Vector3(-22.126, 4.3, 5.31),
	# Carry the level landing forward to the existing +Z hold face. These points
	# are wall-local z=3.4 and z=1.35 in world space; stopping at z=4.4 left a
	# gap where the runner fell before reaching the authored holds.
	Vector3(-22.3245, 4.3, 4.333),
	Vector3(-22.731, 4.3, 2.323),
]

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
	# The old single limb was stretched from the Oak to Station I. Three natural
	# 12.5 m sections now overlap from the Oak's flank to the same tassel canopy.
	var limb_yaw := atan2(16.1, 32.9)
	for i in range(3):
		var t := 0.15 + float(i) * 0.35
		var limb_pos := Vector3(2.5 + 16.1 * t, 10.4, -31.0 + 32.9 * t)
		_add_glb_part(oak, "LowTasselLimb_%d" % (i + 1), LIFE_OAK_DIR, "low_tassel_limb",
			limb_pos, Vector3(0.0, limb_yaw, 0.0), false)

	# 3. Walk Root & Elevated Bridge (TREE04, TREE09 at E)
	var walk_root := _add_group("WalkRootBridge")
	var crest_arch := _add_scaled_root_support(walk_root, "CrestAndArch", "crest_and_arch",
		-5.0, 13.0, 5.0, 3.7008341, PI)
	_add_scaled_root_support(walk_root, "CrestSpanSupportWest", "crest_and_arch",
		-6.4, 24.5, 4.18, 3.7008341, PI)
	_add_scaled_root_support(walk_root, "CrestSpanSupportEast", "crest_and_arch",
		-3.5, 7.4, 4.32, 3.7008341, PI)
	_add_glb_part(walk_root, "BridgeOriginTail", LIFE_OAK_DIR, "bridge_origin_tail",
		Vector3(-0.4, 0.5, -11.45), Vector3(0.0, 0.28, 0.0), false)
	_add_glb_part(walk_root, "ShelfCapMossE", LIFE_OAK_DIR, "shelf_cap_moss_e", STATIONS["Station_E"], Vector3.ZERO, false)

	# 4. Sheltering Buttress framing K/L (TREE05)
	var buttress := _add_group("ShelteringButtress")
	_add_glb_part(buttress, "ButtressWest", LIFE_OAK_DIR, "buttress_west",
		Vector3(-8.28, 1.85, -18.41), Vector3.ZERO, true, true)
	_add_glb_part(buttress, "ButtressEast", LIFE_OAK_DIR, "buttress_east",
		Vector3(7.61, 1.56, -19.56), Vector3.ZERO, true, true)

	# 5. Water Root (TREE06: M east flank toward H/I pool edge)
	var water_root := _add_group("WaterRoot")
	_add_glb_part(water_root, "WaterRootMesh", LIFE_OAK_DIR, "water_root",
		Vector3(15.03, -0.30, -8.01), Vector3.ZERO, true, true)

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
	_add_glb_part(west_spur, "ApproachRampF", LIFE_OAK_DIR, "approach_ramp_f",
		Vector3(-20.9, 0.45, 11.2), Vector3.ZERO, false)
	_add_glb_part(west_spur, "ClimbApron", LIFE_OAK_DIR, "climb_apron",
		Vector3(-22.1, 3.6, 5.0), Vector3(0.0, CLIMB_CORNER_ROT_Y, 0.0), false)
	_add_glb_part(west_spur, "ReturnRidgeGtoE", LIFE_OAK_DIR, "return_ridge_g_to_e",
		Vector3(-13.1, 3.92, 7.6), Vector3.ZERO, false)
	# Root buttresses reach the elevated return at two visible spans while the
	# dry underpass at E and its lower approach stay open.
	_add_scaled_root_support(west_spur, "ReturnSpanSupportWest", "buttress_west",
		-17.5, 4.7, 7.08, 4.5564145, 0.15)
	_add_scaled_root_support(west_spur, "ReturnSpanSupportEast", "buttress_east",
		-10.0, 9.6, 5.96, 4.5642839, -0.12)
	# The optimized moss cap is a 29 cm patch; use a light scatter across the
	# climb summit instead of enlarging one patch to the old five-metre proxy.
	var moss_offsets := [
		Vector2(-1.35, -0.62), Vector2(-0.45, -0.68), Vector2(0.48, -0.61), Vector2(1.36, -0.52),
		Vector2(-1.52, 0.05), Vector2(-0.52, 0.08), Vector2(0.48, 0.06), Vector2(1.47, 0.11),
		Vector2(-1.31, 0.63), Vector2(-0.37, 0.68), Vector2(0.62, 0.64), Vector2(1.38, 0.59),
	]
	for i in range(moss_offsets.size()):
		var offset: Vector2 = moss_offsets[i]
		var moss_pos := STATIONS["Station_G"] + Vector3(offset.x, 0.0, offset.y)
		_add_glb_part(west_spur, "ShelfCapMossG_%02d" % (i + 1), LIFE_OAK_DIR,
			"shelf_cap_moss_g", moss_pos, Vector3(0.0, float(i % 4) * 0.47, 0.0), false)

	# The lifted routes keep their original elevations. A visible bark deck spans
	# them between natural-size roots; each deck's trimesh is its own collision.
	var route_decks := _add_group("RouteDecks")
	var route_material := _make_bark_deck_material(
		_first_surface_material(oak.get_node("AncientTrunk/Visual")))
	_add_bark_route(route_decks, "CrestWalkDeck", CREST_DECK_POINTS, ROUTE_DECK_HALF_WIDTH, route_material, 10)
	_add_bark_route(route_decks, "ReturnWalkDeck", RETURN_DECK_POINTS, ROUTE_DECK_HALF_WIDTH, route_material)
	_add_bark_route(route_decks, "ApproachWalkDeck", APPROACH_DECK_POINTS, 1.12, route_material)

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
	_add_glb_part(story, "BerryRevealB", GROVE_FLORA_DIR, "berry_reveal_plant", _ground(-8.0, 39.2, -0.01), Vector3(0.0, 0.48, 0.0), false)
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


func _first_surface_material(node: Node) -> Material:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			for surface_index in mesh_instance.mesh.get_surface_count():
				var material := mesh_instance.get_surface_override_material(surface_index)
				if material == null:
					material = mesh_instance.mesh.surface_get_material(surface_index)
				if material != null:
					return material
	for child in node.get_children():
		var material := _first_surface_material(child)
		if material != null:
			return material
	return null


func _make_bark_deck_material(source: Material) -> StandardMaterial3D:
	var material := source.duplicate(true) as StandardMaterial3D if source is StandardMaterial3D else StandardMaterial3D.new()
	if material.albedo_texture == null:
		material.albedo_color = Color(0.24, 0.13, 0.075, 1.0)
	material.roughness = 0.94
	material.metallic = 0.0
	material.uv1_scale = Vector3(0.5, 0.5, 1.0)
	return material


func _add_bark_route(parent: Node3D, route_name: String, points: Array, half_width: float,
		material: Material, taper_tail_start_index: int = -1) -> void:
	if points.size() < 2:
		push_error("%s needs at least two route points" % route_name)
		return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var travel_distance := 0.0
	for i in range(points.size() - 1):
		var start: Vector3 = points[i]
		var finish: Vector3 = points[i + 1]
		var delta := Vector3(finish.x - start.x, 0.0, finish.z - start.z)
		var segment_length := delta.length()
		if segment_length < 0.001:
			continue
		var tangent := delta / segment_length
		var lateral := Vector3(-tangent.z, 0.0, tangent.x)
		var left_start := start - lateral * half_width
		var right_start := start + lateral * half_width
		var left_finish := finish - lateral * half_width
		var right_finish := finish + lateral * half_width
		var depth_start := _route_deck_depth(i, points.size(), taper_tail_start_index)
		var depth_finish := _route_deck_depth(i + 1, points.size(), taper_tail_start_index)
		var down_start := Vector3.DOWN * depth_start
		var down_finish := Vector3.DOWN * depth_finish
		var u0 := travel_distance / 2.5
		var u1 := (travel_distance + segment_length) / 2.5
		_add_uv_quad_reversed(surface, left_start, Vector2(u0, 0.0), right_start, Vector2(u0, 1.0),
			left_finish, Vector2(u1, 0.0), right_finish, Vector2(u1, 1.0))
		if depth_start > 0.001 or depth_finish > 0.001:
			_add_uv_quad_reversed(surface, left_start + down_start, Vector2(u0, 0.0), left_finish + down_finish, Vector2(u1, 0.0),
				right_start + down_start, Vector2(u0, 1.0), right_finish + down_finish, Vector2(u1, 1.0))
		_add_uv_quad(surface, left_start, Vector2(u0, 0.0), left_finish, Vector2(u1, 0.0),
			left_start + down_start, Vector2(u0, 1.0), left_finish + down_finish, Vector2(u1, 1.0))
		_add_uv_quad(surface, right_start, Vector2(u0, 0.0), right_start + down_start, Vector2(u0, 1.0),
			right_finish, Vector2(u1, 0.0), right_finish + down_finish, Vector2(u1, 1.0))
		travel_distance += segment_length
	# End caps keep the deck thickness visible where it meets soil or a root.
	var first: Vector3 = points[0]
	var first_next: Vector3 = points[1]
	var first_tangent := Vector3(first_next.x - first.x, 0.0, first_next.z - first.z).normalized()
	var first_lateral := Vector3(-first_tangent.z, 0.0, first_tangent.x)
	var first_left := first - first_lateral * half_width
	var first_right := first + first_lateral * half_width
	var first_depth := _route_deck_depth(0, points.size(), taper_tail_start_index)
	var last_depth := _route_deck_depth(points.size() - 1, points.size(), taper_tail_start_index)
	if first_depth > 0.001:
		_add_uv_quad(surface, first_left, Vector2.ZERO, first_right, Vector2.RIGHT,
			first_left + Vector3.DOWN * first_depth, Vector2.DOWN,
			first_right + Vector3.DOWN * first_depth, Vector2.ONE)
	var last: Vector3 = points[points.size() - 1]
	var last_previous: Vector3 = points[points.size() - 2]
	var last_tangent := Vector3(last.x - last_previous.x, 0.0, last.z - last_previous.z).normalized()
	var last_lateral := Vector3(-last_tangent.z, 0.0, last_tangent.x)
	var last_left := last - last_lateral * half_width
	var last_right := last + last_lateral * half_width
	if last_depth > 0.001:
		_add_uv_quad(surface, last_left, Vector2.ZERO, last_left + Vector3.DOWN * last_depth, Vector2.DOWN,
			last_right, Vector2.RIGHT, last_right + Vector3.DOWN * last_depth, Vector2.ONE)
	surface.generate_normals()
	var route_mesh := surface.commit()
	route_mesh.surface_set_material(0, material)
	var visual := MeshInstance3D.new()
	visual.name = route_name
	visual.mesh = route_mesh
	parent.add_child(visual)
	visual.owner = _root
	var body := StaticBody3D.new()
	body.name = route_name + "Collision"
	body.collision_layer = 1
	body.collision_mask = 1
	var collision := CollisionShape3D.new()
	collision.name = "Shape"
	collision.shape = route_mesh.create_trimesh_shape()
	body.add_child(collision)
	parent.add_child(body)
	body.owner = _root
	collision.owner = _root


func _route_deck_depth(point_index: int, point_count: int, taper_tail_start_index: int) -> float:
	if taper_tail_start_index < 0 or point_index <= taper_tail_start_index:
		return ROUTE_DECK_THICKNESS
	var fade_length := maxf(float(point_count - 1 - taper_tail_start_index), 1.0)
	var remaining := clampf(1.0 - float(point_index - taper_tail_start_index) / fade_length, 0.0, 1.0)
	return ROUTE_DECK_THICKNESS * remaining * remaining


func _add_scaled_root_support(parent: Node3D, node_name: String, slug: String, x: float, z: float,
		top_y: float, authored_height: float, yaw: float) -> Node3D:
	var ground_position := _ground(x, z)
	var support_height := maxf(top_y - ground_position.y, 0.5)
	var uniform_scale := support_height / authored_height
	var support := _add_glb_part(parent, node_name, LIFE_OAK_DIR, slug,
		Vector3(x, ground_position.y, z), Vector3(0.0, yaw, 0.0), false)
	support.scale = Vector3.ONE * uniform_scale
	return support


func _add_uv_quad(surface: SurfaceTool, a: Vector3, uv_a: Vector2, b: Vector3, uv_b: Vector2,
		c: Vector3, uv_c: Vector2, d: Vector3, uv_d: Vector2) -> void:
	_add_uv_triangle(surface, a, uv_a, b, uv_b, c, uv_c)
	_add_uv_triangle(surface, b, uv_b, d, uv_d, c, uv_c)


func _add_uv_quad_reversed(surface: SurfaceTool, a: Vector3, uv_a: Vector2, b: Vector3, uv_b: Vector2,
		c: Vector3, uv_c: Vector2, d: Vector3, uv_d: Vector2) -> void:
	_add_uv_triangle(surface, a, uv_a, c, uv_c, b, uv_b)
	_add_uv_triangle(surface, b, uv_b, c, uv_c, d, uv_d)


func _add_uv_triangle(surface: SurfaceTool, a: Vector3, uv_a: Vector2, b: Vector3, uv_b: Vector2,
		c: Vector3, uv_c: Vector2) -> void:
	surface.set_uv(uv_a)
	surface.add_vertex(a)
	surface.set_uv(uv_b)
	surface.add_vertex(b)
	surface.set_uv(uv_c)
	surface.add_vertex(c)


func _add_visual_mesh_collisions(visual: Node3D, collision_parent: Node3D) -> void:
	_add_visual_mesh_collisions_recursive(visual, Transform3D.IDENTITY, collision_parent, 0)


func _add_visual_mesh_collisions_recursive(node: Node, parent_transform: Transform3D,
		collision_parent: Node3D, mesh_index: int) -> int:
	var current_transform := parent_transform
	if node is Node3D:
		current_transform = parent_transform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			var shape := mesh_instance.mesh.create_trimesh_shape()
			if shape != null:
				var body := StaticBody3D.new()
				body.name = "%sCollision_%02d" % [mesh_instance.name, mesh_index]
				body.transform = current_transform
				body.collision_layer = 1
				body.collision_mask = 1
				var collision := CollisionShape3D.new()
				collision.name = "Shape"
				collision.shape = shape
				body.add_child(collision)
				collision_parent.add_child(body)
				body.owner = _root
				collision.owner = _root
				mesh_index += 1
	for child in node.get_children():
		mesh_index = _add_visual_mesh_collisions_recursive(child, current_transform, collision_parent, mesh_index)
	return mesh_index


func _add_glb_part(parent: Node3D, node_name: String, base_dir: String, slug: String, pos: Vector3, rot: Vector3, with_collision: bool, mesh_collision: bool = false) -> Node3D:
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
		if mesh_collision:
			_add_visual_mesh_collisions(visual, holder)
		else:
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
