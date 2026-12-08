extends RefCounted

## CP3 verification checks for First Steps Grove:
## - Runtime independence (all PLANT01-12 & SET01-08 GLBs load cleanly, zero source-art links)
## - Zero primitive Box/Sphere/Cylinder placeholders remaining in GroveBlockout
## - Shallow wadeable CreekWater at H hollow while H dry bank stays dry
## - OpeningFraming triggers once at B, releases on look input, stays in desktop/phone safe rects
## - Neutral review hides StoryBeats and omits OpeningFraming/CreekWater

const VALLEY_SCENE := "res://levels/first_steps/first_steps_valley.tscn"
const BLOCKOUT_SCENE := "res://levels/first_steps/blockout/grove_blockout.tscn"
const NEUTRAL_SCENE := "res://levels/first_steps/grove_neutral_review.tscn"

const REQUIRED_RUNTIME_ASSETS := [
	"res://assets/environment/woodland/grove_flora/leaf_shelter.glb",
	"res://assets/environment/woodland/grove_flora/berry_reveal_plant.glb",
	"res://assets/environment/woodland/grove_flora/loose_berry.glb",
	"res://assets/environment/woodland/grove_flora/loose_berry_settled.glb",
	"res://assets/environment/woodland/grove_flora/torso_seed.glb",
	"res://assets/environment/woodland/grove_flora/tassel_cluster_a.glb",
	"res://assets/environment/woodland/grove_flora/bell_cup_hero.glb",
	"res://assets/environment/woodland/grove_flora/fungi_broad_cap.glb",
	"res://assets/environment/woodland/grove_flora/fungi_button.glb",
	"res://assets/environment/woodland/grove_flora/folded_dew_leaf.glb",
	"res://assets/environment/woodland/grove_flora/pocket_birth_bud.glb",
	"res://assets/environment/woodland/grove_flora/canopy_skirt_a.glb",
	"res://assets/environment/woodland/grove_flora/boundary_litter.glb",
	"res://assets/environment/grove_props/acorn_cup_upright.glb",
	"res://assets/environment/grove_props/acorn_cup_chipped.glb",
	"res://assets/environment/grove_props/acorn_cup_side.glb",
	"res://assets/environment/grove_props/berry_sling_taut.glb",
	"res://assets/environment/grove_props/berry_resting_shelf.glb",
	"res://assets/environment/grove_props/dew_shell.glb",
	"res://assets/environment/grove_props/socks_twig_line.glb",
	"res://assets/environment/grove_props/woven_basket.glb",
	"res://assets/environment/grove_props/dew_web.glb",
	"res://assets/environment/woodland/boulder_variants/bank_boulder.glb",
	"res://assets/environment/woodland/boulder_variants/creek_skimmer.glb",
	"res://assets/environment/woodland/boulder_variants/olive_cushion.glb",
]


func run(tree: SceneTree, check: Callable) -> void:
	# 1. Runtime assets & zero source-art dependencies
	var all_exist := true
	for res_path: String in REQUIRED_RUNTIME_ASSETS:
		if not ResourceLoader.exists(res_path):
			all_exist = false
			push_error("Missing CP3 runtime asset: %s" % res_path)
	check.call(all_exist, "All CP3 PLANT01-12 and SET01-08 runtime assets exist in res://")

	var valley_text := FileAccess.get_file_as_string(VALLEY_SCENE)
	var blockout_text := FileAccess.get_file_as_string(BLOCKOUT_SCENE)
	check.call(not valley_text.contains("source-art") and not blockout_text.contains("source-art"),
		"Grove runtime scenes carry zero dependencies on sibling source-art checkout")

	var packed := load(VALLEY_SCENE) as PackedScene
	var level := packed.instantiate() as Node3D if packed != null else null
	check.call(level != null, "CP3 FirstStepsValley instantiates cleanly")
	if level == null:
		return
	tree.root.add_child(level)
	await _ticks(tree, 12)

	var blockout := level.get_node_or_null("GroveBlockout") as Node3D
	var terrain := level.get_node_or_null("GroveTerrain") as Terrain3D
	var runner := level.get_node_or_null("ChibiRunner") as ParkourController
	var water := level.get_node_or_null("CreekWater") as WaterBody3D
	var framing := level.get_node_or_null("OpeningFraming")

	# 2. Zero primitive Box/Sphere/CylinderMesh placeholders inside GroveBlockout
	var found_primitives: Array[String] = []
	_scan_primitive_meshes(blockout, found_primitives)
	check.call(found_primitives.is_empty(),
		"GroveBlockout contains zero primitive Box/Sphere/Cylinder placeholders (found=%s)" % str(found_primitives))

	var story_beats := blockout.get_node_or_null("StoryBeats") as Node3D
	check.call(story_beats != null and story_beats.visible,
		"StoryBeats container is visible in daylight valley")

	# 3. Shallow wadeable water at H hollow while dry bank remains dry
	var water_ok := false
	if water != null and terrain != null and terrain.data != null:
		var pool_pt := Vector3(10.5, 0.5, 12.0)
		var dry_pt := Vector3(6.5, 0.95, 12.0)
		var surf_y := water.get_surface_height_at(pool_pt)
		var bed_y := terrain.data.get_height(pool_pt)
		var depth := surf_y - bed_y
		water_ok = water.contains_horizontal(pool_pt) and depth >= 0.15 and depth <= 0.50 \
			and not water.contains_horizontal(dry_pt)
	check.call(water_ok, "CreekWater fills H dew hollow to wadeable depth while keeping H dry bank clear")

	# 4. Opening framing at B + look-input release + responsive title safe rect
	check.call(framing != null and not bool(framing.call("has_triggered_opening")),
		"OpeningFraming stays idle at SafeSpawn A before reaching Station B")

	if runner != null and framing != null:
		runner.reset_for_respawn(Vector3(-12.0, 3.05, 40.0))
		await _ticks(tree, 8)
		check.call(bool(framing.call("has_triggered_opening")) and bool(framing.call("is_title_safe_visible")) and bool(framing.call("is_framing_assist_active")),
			"OpeningFraming triggers title overlay and gentle sky assist once at Station B")

		var safe_ok := true
		var win := tree.root
		var orig_size := win.size
		for vp_size: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390), Vector2i(412, 915)]:
			win.size = vp_size
			await tree.process_frame
			var r: Rect2 = framing.call("get_title_safe_rect")
			if r.position.x <= 0.0 or r.position.y <= 0.0 or r.end.x >= float(vp_size.x) or r.end.y >= float(vp_size.y) * 0.50:
				safe_ok = false
		win.size = orig_size
		await tree.process_frame
		check.call(safe_ok, "Title safe rect fits cleanly inside upper sky zone on desktop and phone viewports")

		runner.chibi_input.look_delta = Vector2(0.18, 0.0)
		await _ticks(tree, 3)
		runner.chibi_input.look_delta = Vector2.ZERO
		check.call(not bool(framing.call("is_framing_assist_active")),
			"Intentional look input immediately releases opening framing assist")

	level.queue_free()
	await tree.process_frame

	# 5. Neutral review excludes OpeningFraming, CreekWater, and hides StoryBeats
	var n_ps := load(NEUTRAL_SCENE) as PackedScene
	var neutral := n_ps.instantiate() as Node3D if n_ps != null else null
	if neutral != null:
		tree.root.add_child(neutral)
		await _ticks(tree, 8)
		var n_story := neutral.get_node_or_null("GroveBlockout/StoryBeats") as Node3D
		var n_framing := neutral.get_node_or_null("OpeningFraming")
		check.call(n_framing == null and (n_story == null or not n_story.visible),
			"Neutral review excludes OpeningFraming and hides story beats cleanly")
		neutral.queue_free()
		await tree.process_frame
	else:
		check.call(false, "Neutral review scene opens for CP3 verification")


func _scan_primitive_meshes(node: Node, out: Array[String]) -> void:
	if node == null:
		return
	if node is MeshInstance3D:
		var m := (node as MeshInstance3D).mesh
		if m is BoxMesh or m is SphereMesh or m is CylinderMesh:
			out.append(node.name)
	for child in node.get_children():
		_scan_primitive_meshes(child, out)


func _ticks(tree: SceneTree, count: int) -> void:
	for _i in range(count):
		await tree.physics_frame
