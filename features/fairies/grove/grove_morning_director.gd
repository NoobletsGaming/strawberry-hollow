class_name GroveMorningDirector
extends Node3D

## Coordinates CP4 + CP5 ambient life, discovery cues (D01-D12), shared ceremony
## state machine, spatial audio with hush ducking, pause-aware captions, FX01-FX09,
## and LAN snapshot projection for First Steps Grove.
## Excluded from grove_neutral_review.tscn.

const CAST_DIR := "res://features/fairies/grove/"
const PROPS_DIR := "res://assets/environment/grove_props/"
const FLORA_DIR := "res://assets/environment/woodland/grove_flora/"

const SFX_DEW_TOK := preload("res://assets/audio/grove/SFX_Grove_DewTok.wav")
const SFX_LEAF_DRIP := preload("res://assets/audio/grove/SFX_Grove_LeafDrip.wav")
const SFX_BEE_BUZZ := preload("res://assets/audio/grove/SFX_Grove_BeeBuzz.wav")
const SFX_SLING_CREAK := preload("res://assets/audio/grove/SFX_Grove_SlingCreak.wav")
const SFX_MORNING_MURMUR := preload("res://assets/audio/grove/SFX_Grove_MorningMurmur.wav")
const SFX_GROVE_BED := preload("res://assets/audio/grove/SFX_Grove_Bed.wav")
const SFX_RUNNEL_BED := preload("res://assets/audio/grove/SFX_Grove_RunnelBed.wav")
const SFX_FRUIT_SCUFF := preload("res://assets/audio/grove/SFX_Grove_FruitScuff.wav")
const SFX_WING_RELEASE := preload("res://assets/audio/grove/SFX_Grove_WingRelease.wav")
const SFX_CUP_SLIDE := preload("res://assets/audio/grove/SFX_Grove_CupSlide.wav")

const STATION_A := Vector3(-13.3, 2.0, 48.2)
const STATION_B := Vector3(-12.0, 3.0, 40.0)
const BERRY_B_BASE := Vector3(-10.4, 3.0, 39.2)
const STATION_D := Vector3(4.1, 0.8, 24.9)
const SHELF_D := Vector3(5.2, 0.8, 24.4)
const STATION_H_WEB := Vector3(8.0, 0.7, 10.6)
const STATION_H_LEAF := Vector3(8.7, 0.7, 11.4)
const STATION_I_TASSEL := Vector3(16.6, 10.35, 1.5)
const STATION_I_BELL := Vector3(15.8, 1.4, 1.4)
const STATION_J := Vector3(0.0, 2.0, -4.0)
const STATION_K := Vector3(-5.0, 3.0, -12.0)
const STATION_L_BUD := Vector3(1.5, 2.98, -13.65)
const STATION_N := Vector3(24.0, 2.2, -12.0)

# Two clear viewing wedges for Station K overlooking PocketBirthBudL (Task 5.2)
const WEDGE_K_LOW_POS := Vector3(-5.0, 3.0, -12.0)
const WEDGE_K_LOW_RADIUS := 4.8
const WEDGE_K_HIGH_POS := Vector3(-2.6, 3.0, -13.8)
const WEDGE_K_HIGH_RADIUS := 4.4

const CHILD_WAIT_POS := Vector3(-3.4, 3.0, -9.8)
const CHILD_SEAT_INITIAL := Vector3(-4.65, 3.0, -12.2)
const CHILD_SEAT_SCOOTED := Vector3(-3.82, 3.0, -12.58)
const CARER_STATION := Vector3(0.45, 3.0, -13.25)
const NEWBORN_REVEAL_START_OFFSET := Vector3(0.0, 0.45, 0.12)
const NEWBORN_REVEAL_END_OFFSET := Vector3(0.0, 0.65, 0.48)
const NEWBORN_MOSS_OFFSET := Vector3(0.0, 0.14, 0.0)
const NEWBORN_SETTLE_DURATION := 0.65
const BUD_OPENING_DURATION := 11.5
const POLLEN_GRAIN_COUNT := 12
const BIRTH_DUST_COUNT := 7
const SUN_MOTE_COUNT := 6

const ROOT_LIGHT_POINTS := [
	Vector3(14.5, 1.45, 1.5),
	Vector3(11.6, 1.62, -1.8),
	Vector3(8.4, 1.78, -6.2),
	Vector3(5.6, 1.98, -12.5),
	Vector3(3.4, 2.35, -21.0),
	Vector3(2.4, 2.85, -29.0),
]

@export var runner_path: NodePath = NodePath("../ChibiRunner")
@export var terrain_path: NodePath = NodePath("../GroveTerrain")
@export var blockout_path: NodePath = NodePath("../GroveBlockout")
@export var opening_framing_path: NodePath = NodePath("../OpeningFraming")

var _runner: ParkourController
var _terrain: Terrain3D
var _blockout: Node3D
var _opening_framing: Node
var _lan_session: LanRegionSession

var _session: GroveSession
var _captions: GroveCaptionOverlay
var _actors: Dictionary[StringName, GroveCastActor] = {}

# Blockout targets (animated visually without mutating blockout structure or collision)
var _berry_b_visual: Node3D
var _loose_berry_d_node: Node3D
var _berry_sling_d_node: Node3D
var _folded_leaf_h_visual: Node3D
var _bell_cup_i_visual: Node3D
var _pocket_bud_l_node: Node3D
var _bud_lobe_nodes: Array[Node3D] = []
var _bud_lobe_axes: Array[Vector3] = []
var _bud_lobe_base_bases: Array[Basis] = []
var _bud_lobe_max_deg: Array[float] = [62.0, 56.0, 56.0]
var _bud_morph_meshes: Array[MeshInstance3D] = []
var _bud_morph_shape_indices: Array[int] = []
var _bud_velvet_core: Node3D
var _acorn_cup_k_node: Node3D
var _acorn_cup_k_base_pos: Vector3 = Vector3(-6.3, 3.0, -12.6)
var _acorn_cup_k_base_yaw: float = 0.0
var _torso_seed_c_node: Node3D
var _socks_line_j_node: Node3D
var _n_breeze_targets: Array[Node3D] = []

# Dynamic props owned by GroveMorningDirector (kept outside GroveBlockout)
var _settled_berry_d: Node3D
var _slack_sling_d: Node3D
var _dew_drop_a: MeshInstance3D
var _hero_droplet_b: MeshInstance3D
var _spider_drop_h: MeshInstance3D
var _pollen_grains: Array[MeshInstance3D] = []
var _b_sun_motes: Array[MeshInstance3D] = []
var _birth_dust_grains: Array[MeshInstance3D] = []
var _root_pulse: MeshInstance3D
var _root_pulse_rim: MeshInstance3D
var _emission_materials: Array[StandardMaterial3D] = []
var _emission_defaults: Array[bool] = []
var _no_bloom_debug := false

# Audio players (clean positional 3D + 2D canopy bed, respects master mute / pause)
var _sfx_grove_bed: AudioStreamPlayer
var _sfx_dew_a: AudioStreamPlayer3D
var _sfx_bee_b: AudioStreamPlayer3D
var _sfx_sling_d: AudioStreamPlayer3D
var _sfx_scuff_d: AudioStreamPlayer3D
var _sfx_leaf_h: AudioStreamPlayer3D
var _sfx_runnel_h: AudioStreamPlayer3D
var _sfx_bee_i: AudioStreamPlayer3D
var _sfx_square_j: AudioStreamPlayer3D
var _sfx_wing_release_l: AudioStreamPlayer3D
var _sfx_cup_slide_k: AudioStreamPlayer3D

# Encounter timers & flags
var _b_active := false
var _b_elapsed := 0.0
var _b_said_push := false
var _b_landed := false
var _b_mote_timer := 0.0

var _d_elapsed := 0.0
var _d_slip_cued := false
var _d_hoist_sfx_played := false

var _a_drip_timer := 2.4
var _h_cycle_timer := 0.5
var _h_drip_fired := false
var _i_cycle_timer := 1.2
var _i_dust_fired := false
var _j_child_timer := 0.0
var _n_breeze_timer := 0.0
var _d12_witnessed := false
var _d09_witnessed := false

# CP5 square ceremony & hush state
var _hush_factor := 0.0
var _ceremony_beat_flags: Dictionary[StringName, bool] = {}
var _bud_open_angle_deg := 0.0
var _lan_sync_heartbeat := 0.0
var _return_left_k := false
var _return_cooldown := 0.0
var _return_greet_anim_timer := 0.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _ready() -> void:
	_session = GroveSession.new()
	_session.name = "GroveSession"
	add_child(_session)
	if not _session.shared_state_changed.is_connected(_on_session_shared_state_changed):
		_session.shared_state_changed.connect(_on_session_shared_state_changed)

	_captions = GroveCaptionOverlay.new()
	_captions.name = "CaptionOverlay"
	add_child(_captions)

	_resolve_scene_refs()
	_apply_leaf_shelter_transmission_fx()
	_spawn_cast_actors()
	_spawn_dynamic_props()
	_setup_audio()
	_apply_initial_grounding()
	_project_square_phase_immediately()


func _resolve_scene_refs() -> void:
	_runner = get_node_or_null(runner_path) as ParkourController
	_terrain = get_node_or_null(terrain_path) as Terrain3D
	_blockout = get_node_or_null(blockout_path) as Node3D
	_opening_framing = get_node_or_null(opening_framing_path)
	if _blockout != null:
		_berry_b_visual = _blockout.get_node_or_null("StoryBeats/BerryRevealB/Visual") as Node3D
		_loose_berry_d_node = _blockout.get_node_or_null("StoryBeats/LooseBerryD") as Node3D
		_berry_sling_d_node = _blockout.get_node_or_null("StoryBeats/BerrySlingD") as Node3D
		_folded_leaf_h_visual = _blockout.get_node_or_null("GroveFlora/FoldedDewLeafH/Visual") as Node3D
		_bell_cup_i_visual = _blockout.get_node_or_null("GroveFlora/BellCupHeroI/Visual") as Node3D
		_pocket_bud_l_node = _blockout.get_node_or_null("StoryBeats/PocketBirthBudL") as Node3D
		_acorn_cup_k_node = _blockout.get_node_or_null("StoryBeats/AcornCupKChipped") as Node3D
		_torso_seed_c_node = _blockout.get_node_or_null("GroveFlora/TorsoSeedC") as Node3D
		_socks_line_j_node = _blockout.get_node_or_null("StoryBeats/SocksTwigLineJ") as Node3D
		if _acorn_cup_k_node != null:
			_acorn_cup_k_base_pos = _acorn_cup_k_node.global_position
			_acorn_cup_k_base_yaw = _acorn_cup_k_node.rotation.y
		_cache_bud_lobes()
	var parent_root := get_parent()
	if parent_root != null:
		for rel in [
			"Dressing/Flora/GiantFlowers/GiantBellCupN_W",
			"Dressing/Flora/GiantFlowers/GiantBellCupN_E",
			"Dressing/Flora/VioletsN",
		]:
			var node := parent_root.get_node_or_null(rel) as Node3D
			if node != null:
				_n_breeze_targets.append(node)


func _cache_bud_lobes() -> void:
	_bud_lobe_nodes.clear()
	_bud_lobe_axes.clear()
	_bud_lobe_base_bases.clear()
	_bud_morph_meshes.clear()
	_bud_morph_shape_indices.clear()
	_bud_velvet_core = null
	if _pocket_bud_l_node == null:
		return
	var visual := _pocket_bud_l_node.get_node_or_null("Visual") as Node3D
	var search_root := visual if visual != null else _pocket_bud_l_node
	for lobe_name: String in ["SM_PLANT11_BudLobe1", "SM_PLANT11_BudLobe2", "SM_PLANT11_BudLobe3"]:
		var lobe := search_root.find_child(lobe_name, true, false) as Node3D
		if lobe == null:
			continue
		var out_dir := Vector3(1.0, 0.0, 0.0)
		if lobe is MeshInstance3D:
			var center := (lobe as MeshInstance3D).get_aabb().get_center()
			var flat := Vector3(center.x, 0.0, center.z)
			if flat.length_squared() > 0.0001:
				out_dir = flat.normalized()
		var axis := Vector3.UP.cross(out_dir)
		if axis.length_squared() < 0.0001:
			axis = Vector3.RIGHT
		_bud_lobe_nodes.append(lobe)
		_bud_lobe_axes.append(axis.normalized())
		_bud_lobe_base_bases.append(lobe.transform.basis)
	_bud_velvet_core = search_root.find_child("SM_PLANT11_BudVelvetCore", true, false) as Node3D
	if not _bud_lobe_nodes.is_empty():
		return
	# The upgraded batch model is one connected mesh with a named glTF morph target.
	# Keep the older independently named lobes above as a fallback for existing art.
	for mesh_instance: MeshInstance3D in _collect_mesh_instances(search_root):
		if mesh_instance.mesh == null:
			continue
		var shape_idx := mesh_instance.find_blend_shape_by_name(&"GroveBudOpen")
		if shape_idx < 0:
			continue
		_bud_morph_meshes.append(mesh_instance)
		_bud_morph_shape_indices.append(shape_idx)


func _collect_mesh_instances(root: Node) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		meshes.append(root as MeshInstance3D)
	for candidate: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		if mesh_instance != null:
			meshes.append(mesh_instance)
	return meshes


func _apply_leaf_shelter_transmission_fx() -> void:
	## FX01: Thin green leaf vein/backlight warmth at LeafShelterA without washing out the gap.
	if _blockout == null:
		return
	var leaf_visual := _blockout.get_node_or_null("GroveFlora/LeafShelterA/Visual") as Node3D
	if leaf_visual == null:
		return
	var named_roof: MeshInstance3D
	if leaf_visual is MeshInstance3D and leaf_visual.name == "SM_PLANT01_ShelterRoofMain":
		named_roof = leaf_visual as MeshInstance3D
	else:
		named_roof = leaf_visual.find_child("SM_PLANT01_ShelterRoofMain", true, false) as MeshInstance3D
	if named_roof != null:
		_apply_leaf_shelter_backlight(named_roof)
		return
	# Upgraded imported flora may use one unnamed mesh instead of named roof parts.
	# Apply the transmission cue to its imported mesh surfaces while keeping the
	# source material resources shared and untouched.
	for mesh_instance: MeshInstance3D in _collect_mesh_instances(leaf_visual):
		_apply_leaf_shelter_backlight(mesh_instance)


func _apply_leaf_shelter_backlight(mesh_instance: MeshInstance3D) -> void:
	if mesh_instance.mesh == null:
		return
	for surf_idx in mesh_instance.mesh.get_surface_count():
		var mat := mesh_instance.get_active_material(surf_idx)
		if mat is StandardMaterial3D:
			var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			dup.backlight_enabled = true
			dup.backlight = Color(0.28, 0.54, 0.22, 1.0)
			mesh_instance.set_surface_override_material(surf_idx, dup)


func _ground_y(pos: Vector3) -> float:
	if _terrain != null and _terrain.data != null:
		var h := _terrain.data.get_height(Vector3(pos.x, 0.0, pos.z))
		if is_finite(h):
			return h
	return pos.y


func _spawn_cast_actors() -> void:
	var specs := [
		["BumblebeeB", "bumblebee", Vector3(-10.1, 3.0, 39.8), -2.4, &"Hover"],
		["CarrierA", "carrier_a", Vector3(3.48, 0.8, 25.15), 1.15, &"Brace"],
		["CarrierB", "carrier_b", Vector3(4.68, 0.8, 24.62), -1.95, &"Pull"],
		["DewSpiderH", "dew_spider", Vector3(8.05, 0.7, 10.65), 0.72, &"Idle"],
		["BumblebeeI", "bumblebee", STATION_I_TASSEL + Vector3(0.45, 0.25, 0.35), -2.2, &"Hover"],
		["LocalChild", "local_child", CHILD_WAIT_POS, 0.55, &"Idle"],
		["Carer", "carer", CARER_STATION, 2.15, &"Kneel"],
		["Newborn", "newborn", Vector3(STATION_L_BUD.x, 3.0, STATION_L_BUD.z), -2.35, &"CurledRest"],
	]
	for spec in specs:
		var actor := GroveCastActor.new()
		actor.name = spec[0]
		add_child(actor)
		actor.setup(spec[1], CAST_DIR + spec[1] + ".glb", spec[4])
		actor.global_position = spec[2]
		actor.rotation.y = spec[3]
		if spec[0] == "Newborn":
			actor.visible = false
		_actors[StringName(spec[0])] = actor


func _register_emission_material(mat: StandardMaterial3D) -> void:
	_emission_materials.append(mat)
	_emission_defaults.append(mat.emission_enabled)


func _make_droplet_material() -> StandardMaterial3D:
	var dew_mat := StandardMaterial3D.new()
	dew_mat.albedo_color = Color(0.86, 0.96, 1.0, 0.88)
	dew_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dew_mat.roughness = 0.05
	dew_mat.metallic = 0.06
	dew_mat.clearcoat = 1.0
	dew_mat.clearcoat_roughness = 0.04
	dew_mat.emission_enabled = true
	dew_mat.emission = Color(0.45, 0.72, 0.85)
	dew_mat.emission_energy_multiplier = 0.22
	_register_emission_material(dew_mat)
	return dew_mat


func _spawn_dynamic_props() -> void:
	var settled_ps := load(FLORA_DIR + "loose_berry_settled.glb") as PackedScene
	if settled_ps != null:
		_settled_berry_d = settled_ps.instantiate() as Node3D
		_settled_berry_d.name = "SettledBerryD"
		_settled_berry_d.visible = false
		add_child(_settled_berry_d)

	var slack_ps := load(PROPS_DIR + "berry_sling_slack.glb") as PackedScene
	if slack_ps != null:
		_slack_sling_d = slack_ps.instantiate() as Node3D
		_slack_sling_d.name = "SlackSlingD"
		_slack_sling_d.visible = false
		add_child(_slack_sling_d)

	var bead_mesh := SphereMesh.new()
	bead_mesh.radius = 0.032
	bead_mesh.height = 0.068
	bead_mesh.radial_segments = 8
	bead_mesh.rings = 4
	var dew_mat := _make_droplet_material()

	_dew_drop_a = MeshInstance3D.new()
	_dew_drop_a.name = "DewDropA"
	_dew_drop_a.mesh = bead_mesh
	_dew_drop_a.material_override = dew_mat
	_dew_drop_a.visible = false
	add_child(_dew_drop_a)

	var hero_bead := SphereMesh.new()
	hero_bead.radius = 0.044
	hero_bead.height = 0.092
	hero_bead.radial_segments = 10
	hero_bead.rings = 5
	_hero_droplet_b = MeshInstance3D.new()
	_hero_droplet_b.name = "HeroDropletB"
	_hero_droplet_b.mesh = hero_bead
	_hero_droplet_b.material_override = dew_mat
	_hero_droplet_b.visible = true
	add_child(_hero_droplet_b)

	_spider_drop_h = MeshInstance3D.new()
	_spider_drop_h.name = "SpiderDewDropH"
	_spider_drop_h.mesh = bead_mesh
	_spider_drop_h.material_override = dew_mat
	_spider_drop_h.visible = false
	add_child(_spider_drop_h)

	var grain_mesh := SphereMesh.new()
	grain_mesh.radius = 0.026
	grain_mesh.height = 0.052
	grain_mesh.radial_segments = 6
	grain_mesh.rings = 3
	var grain_mat := StandardMaterial3D.new()
	grain_mat.albedo_color = Color(0.98, 0.88, 0.42, 0.92)
	grain_mat.roughness = 0.42
	grain_mat.emission_enabled = true
	grain_mat.emission = Color(1.0, 0.84, 0.32)
	grain_mat.emission_energy_multiplier = 0.85
	_register_emission_material(grain_mat)
	for idx in range(POLLEN_GRAIN_COUNT):
		var g := MeshInstance3D.new()
		g.name = "PollenGrain_%d" % idx
		g.mesh = grain_mesh
		g.material_override = grain_mat
		g.visible = false
		add_child(g)
		_pollen_grains.append(g)

	# FX03 local sun motes beneath oak limb near B (capped at SUN_MOTE_COUNT = 6)
	var mote_mesh := SphereMesh.new()
	mote_mesh.radius = 0.022
	mote_mesh.height = 0.044
	mote_mesh.radial_segments = 6
	mote_mesh.rings = 3
	for idx in range(SUN_MOTE_COUNT):
		var m := MeshInstance3D.new()
		m.name = "SunMoteB_%d" % idx
		m.mesh = mote_mesh
		m.material_override = grain_mat
		m.visible = false
		add_child(m)
		_b_sun_motes.append(m)

	# FX08 birth dust grains: strictly smaller count (7 < 12) and tighter radius than tassel dust
	var birth_grain_mesh := SphereMesh.new()
	birth_grain_mesh.radius = 0.017
	birth_grain_mesh.height = 0.034
	birth_grain_mesh.radial_segments = 6
	birth_grain_mesh.rings = 3
	for idx in range(BIRTH_DUST_COUNT):
		var bd := MeshInstance3D.new()
		bd.name = "BirthDustL_%d" % idx
		bd.mesh = birth_grain_mesh
		bd.material_override = grain_mat
		bd.visible = false
		add_child(bd)
		_birth_dust_grains.append(bd)

	# FX04 return light: readable albedo + contrast sleeve even with emission/bloom disabled
	var pulse_mesh := SphereMesh.new()
	pulse_mesh.radius = 0.16
	pulse_mesh.height = 0.18
	pulse_mesh.radial_segments = 8
	pulse_mesh.rings = 4
	var pulse_mat := StandardMaterial3D.new()
	pulse_mat.albedo_color = Color(1.0, 0.86, 0.36, 0.94)
	pulse_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pulse_mat.roughness = 0.28
	pulse_mat.emission_enabled = true
	pulse_mat.emission = Color(1.0, 0.72, 0.22)
	pulse_mat.emission_energy_multiplier = 1.55
	_register_emission_material(pulse_mat)
	_root_pulse = MeshInstance3D.new()
	_root_pulse.name = "WaterRootPulseI"
	_root_pulse.mesh = pulse_mesh
	_root_pulse.material_override = pulse_mat
	_root_pulse.scale = Vector3(1.1, 0.55, 1.8)
	_root_pulse.visible = false
	add_child(_root_pulse)

	var rim_mesh := SphereMesh.new()
	rim_mesh.radius = 0.20
	rim_mesh.height = 0.10
	rim_mesh.radial_segments = 8
	rim_mesh.rings = 3
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.48, 0.31, 0.12, 0.75)
	rim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rim_mat.roughness = 0.65
	_root_pulse_rim = MeshInstance3D.new()
	_root_pulse_rim.name = "RimContrast"
	_root_pulse_rim.mesh = rim_mesh
	_root_pulse_rim.material_override = rim_mat
	_root_pulse.add_child(_root_pulse_rim)


func _setup_audio() -> void:
	_sfx_grove_bed = AudioStreamPlayer.new()
	_sfx_grove_bed.name = "AudioGroveBed"
	_sfx_grove_bed.stream = SFX_GROVE_BED
	_sfx_grove_bed.volume_db = -19.0
	_sfx_grove_bed.autoplay = true
	add_child(_sfx_grove_bed)

	_sfx_dew_a = _make_player3d("AudioDewShellA", SFX_DEW_TOK, Vector3(STATION_A.x, _ground_y(STATION_A) + 0.12, STATION_A.z), 12.0, -6.0)
	_sfx_bee_b = _make_player3d("AudioBeeB", SFX_BEE_BUZZ, Vector3(BERRY_B_BASE.x, _ground_y(BERRY_B_BASE) + 2.0, BERRY_B_BASE.z), 14.0, -10.0)
	_sfx_sling_d = _make_player3d("AudioSlingD", SFX_SLING_CREAK, Vector3(STATION_D.x, _ground_y(STATION_D) + 0.3, STATION_D.z), 20.0, -4.0)
	_sfx_scuff_d = _make_player3d("AudioFruitScuffD", SFX_FRUIT_SCUFF, Vector3(STATION_D.x, _ground_y(STATION_D) + 0.25, STATION_D.z), 18.0, -5.0)
	_sfx_leaf_h = _make_player3d("AudioLeafDripH", SFX_LEAF_DRIP, Vector3(STATION_H_LEAF.x, _ground_y(STATION_H_LEAF) + 0.25, STATION_H_LEAF.z), 14.0, -5.0)
	_sfx_runnel_h = _make_player3d("AudioRunnelH", SFX_RUNNEL_BED, Vector3(10.5, _ground_y(Vector3(10.5, 0.7, 12.0)) + 0.1, 12.0), 16.0, -14.0)
	_sfx_runnel_h.autoplay = true
	_sfx_bee_i = _make_player3d("AudioBeeI", SFX_BEE_BUZZ, STATION_I_TASSEL, 18.0, -10.0)
	_sfx_square_j = _make_player3d("AudioMorningSquareJ", SFX_MORNING_MURMUR, Vector3(STATION_J.x, _ground_y(STATION_J) + 0.8, STATION_J.z), 22.0, -12.0)
	_sfx_wing_release_l = _make_player3d("AudioWingReleaseL", SFX_WING_RELEASE, Vector3(STATION_L_BUD.x, _ground_y(STATION_L_BUD) + 0.28, STATION_L_BUD.z), 16.0, -4.5)
	_sfx_cup_slide_k = _make_player3d("AudioCupSlideK", SFX_CUP_SLIDE, Vector3(STATION_K.x, _ground_y(STATION_K) + 0.2, STATION_K.z), 14.0, -5.0)


func _make_player3d(node_name: String, stream: AudioStream, pos: Vector3, max_dist: float, vol_db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = node_name
	p.stream = stream
	p.max_distance = max_dist
	p.volume_db = vol_db
	p.unit_size = 3.5
	add_child(p)
	p.global_position = pos
	return p


func _apply_initial_grounding() -> void:
	for key in [&"CarrierA", &"CarrierB", &"LocalChild", &"Carer"]:
		var actor: GroveCastActor = _actors.get(key)
		if actor != null:
			actor.global_position.y = _ground_y(actor.global_position)
	var carer_actor: GroveCastActor = _actors.get(&"Carer")
	if carer_actor != null:
		carer_actor.face_toward(STATION_L_BUD, 10.0, 1.0)
	var newborn: GroveCastActor = _actors.get(&"Newborn")
	if newborn != null:
		newborn.global_position = Vector3(STATION_L_BUD.x, _ground_y(STATION_L_BUD) + 0.14, STATION_L_BUD.z)
	var spider: GroveCastActor = _actors.get(&"DewSpiderH")
	if spider != null:
		spider.global_position.y = _ground_y(STATION_H_WEB) + 0.14
	var bee_b: GroveCastActor = _actors.get(&"BumblebeeB")
	if bee_b != null:
		bee_b.global_position = Vector3(BERRY_B_BASE.x + 0.35, _ground_y(BERRY_B_BASE) + 2.38, BERRY_B_BASE.z + 0.45)
	if _settled_berry_d != null:
		_settled_berry_d.global_position = Vector3(SHELF_D.x, _ground_y(SHELF_D) + 0.18, SHELF_D.z)
	if _slack_sling_d != null:
		_slack_sling_d.global_position = Vector3(STATION_D.x, _ground_y(STATION_D) + 0.01, STATION_D.z)
	_update_hero_droplet_b()


func _update_hero_droplet_b() -> void:
	if _hero_droplet_b == null:
		return
	if _berry_b_visual != null:
		_hero_droplet_b.global_position = _berry_b_visual.to_global(Vector3(-0.34, 1.82, 0.24))
	else:
		_hero_droplet_b.global_position = Vector3(BERRY_B_BASE.x - 0.34, _ground_y(BERRY_B_BASE) + 1.82, BERRY_B_BASE.z + 0.24)


func _process(delta: float) -> void:
	if _runner == null:
		_runner = get_node_or_null(runner_path) as ParkourController
		if _runner == null:
			return
	var runner_pos := _runner.global_position
	var witnesses := _get_witness_positions(runner_pos)

	# Station A slow drip cadence (D01)
	_tick_station_a_drip(delta, runner_pos)

	# Station B bee reveal + hero droplet tracking + bounded sun motes (D02 + FX02 + FX03)
	if not _session.opening_reveal_completed and not _b_active:
		if runner_pos.distance_to(STATION_B) <= 4.2 or (_opening_framing != null and bool(_opening_framing.call("has_triggered_opening"))):
			trigger_station_b_reveal()
	if _b_active:
		_tick_station_b_reveal(delta)
	else:
		_update_hero_droplet_b()
	_tick_station_b_sun_motes(delta, runner_pos)

	# Station D porter team (D03 + D09)
	if _session.porter_phase == GroveSession.PorterPhase.WORKING:
		if runner_pos.distance_to(STATION_D) <= 14.0 or (_session.opening_reveal_completed and runner_pos.distance_to(Vector3(0.0, 2.5, 28.0)) <= 12.0):
			trigger_station_d_porters()
	elif _session.porter_phase == GroveSession.PorterPhase.STRAIN_SLIP or _session.porter_phase == GroveSession.PorterPhase.HOIST_SETTLE:
		_tick_station_d_porters(delta)
	elif _session.porter_phase == GroveSession.PorterPhase.SETTLED:
		_tick_station_j_porter_check(runner_pos)

	# Station H dew spider repeatable loop (D06)
	_tick_station_h_spider(delta, runner_pos)

	# Station I bee tassel -> bell cup -> root light repeatable loop (D07 + FX04)
	_tick_station_i_cycle(delta, runner_pos)

	# Shared square ceremony state machine (Tasks 5.1, 5.2, 5.3, 5.6 + D08/D10/D11)
	_tick_square_ceremony(delta, runner_pos, witnesses)

	# Hush audio ducking (Task 5.4 / FX07 / SND01-SND06)
	_tick_hush_audio(delta)

	# Station N distant sequential breeze wave (D12)
	_tick_station_n_breeze(delta, runner_pos)


func _get_witness_positions(runner_pos: Vector3) -> Array[Vector3]:
	var positions: Array[Vector3] = [runner_pos]
	if _lan_session != null and _is_host_authority():
		for p: Vector3 in _lan_session.get_remote_companion_world_positions():
			positions.append(p)
	return positions


func _is_host_authority() -> bool:
	return _lan_session == null or not _lan_session.is_guest_session()


func _any_witness_within(witnesses: Array[Vector3], center: Vector3, radius: float) -> bool:
	var r_sq := radius * radius
	for p: Vector3 in witnesses:
		if Vector2(p.x - center.x, p.z - center.z).length_squared() <= r_sq:
			return true
	return false


func _any_witness_in_k_wedge(witnesses: Array[Vector3]) -> bool:
	return _any_witness_within(witnesses, WEDGE_K_LOW_POS, WEDGE_K_LOW_RADIUS) \
		or _any_witness_within(witnesses, WEDGE_K_HIGH_POS, WEDGE_K_HIGH_RADIUS)


func _any_witness_near_square(witnesses: Array[Vector3]) -> bool:
	return _any_witness_within(witnesses, STATION_J, 13.5) \
		or _any_witness_within(witnesses, STATION_K, 11.5)


func _local_near_square(runner_pos: Vector3, max_dist: float = 20.0) -> bool:
	return runner_pos.distance_to(STATION_K) <= max_dist or runner_pos.distance_to(STATION_L_BUD) <= max_dist


func _tick_square_ceremony(delta: float, runner_pos: Vector3, witnesses: Array[Vector3]) -> void:
	_session.square_phase_elapsed += delta
	var child: GroveCastActor = _actors.get(&"LocalChild")
	var carer: GroveCastActor = _actors.get(&"Carer")
	var newborn: GroveCastActor = _actors.get(&"Newborn")
	if _pocket_bud_l_node != null:
		_pocket_bud_l_node.visible = true

	var host_auth := _is_host_authority()
	var sq_phase := _session.square_phase
	var in_wedge := _any_witness_in_k_wedge(witnesses)

	if host_auth:
		match sq_phase:
			&"working_morning":
				if _any_witness_near_square(witnesses):
					if _session.porter_phase == GroveSession.PorterPhase.WORKING:
						force_porters_settled_state(false)
					_session.advance_square_phase(&"noticed")
					_apply_phase_enter_cues(&"noticed", runner_pos)
			&"noticed":
				var notice_wait := 0.55 if in_wedge else 1.6
				if _session.square_phase_elapsed >= notice_wait:
					_session.advance_square_phase(&"gathering")
					_apply_phase_enter_cues(&"gathering", runner_pos)
			&"gathering":
				var seat_target := Vector3(CHILD_SEAT_INITIAL.x, _ground_y(CHILD_SEAT_INITIAL), CHILD_SEAT_INITIAL.z)
				if child == null or child.global_position.distance_to(seat_target) <= 0.35 or _session.square_phase_elapsed >= 4.2:
					if child != null:
						child.snap_to_station(seat_target, 2.35, &"GlanceBack", false)
					_session.advance_square_phase(&"invitation_available")
					_apply_phase_enter_cues(&"invitation_available", runner_pos)
			&"invitation_available":
				if _session.square_phase_elapsed >= 1.25 and in_wedge:
					_session.advance_square_phase(&"bud_opening")
					_apply_phase_enter_cues(&"bud_opening", runner_pos)
			&"bud_opening":
				_lan_sync_heartbeat += delta
				if _lan_session != null and _lan_sync_heartbeat >= 0.75:
					_lan_sync_heartbeat = 0.0
					_lan_session.broadcast_region_state()
				if _session.square_phase_elapsed >= BUD_OPENING_DURATION:
					_session.advance_square_phase(&"welcomed")
					_apply_phase_enter_cues(&"welcomed", runner_pos)
			&"welcomed":
				_tick_return_greeting_check(delta, runner_pos, witnesses)

	# Visual & beat projection for current phase (runs identically on Host and Guest)
	_project_square_phase_visuals(delta, runner_pos, child, carer, newborn)


func _apply_phase_enter_cues(phase: StringName, runner_pos: Vector3) -> void:
	_ceremony_beat_flags.clear()
	var child: GroveCastActor = _actors.get(&"LocalChild")
	var carer: GroveCastActor = _actors.get(&"Carer")
	var ca: GroveCastActor = _actors.get(&"CarrierA")
	var cb: GroveCastActor = _actors.get(&"CarrierB")
	var near_local := _local_near_square(runner_pos, 26.0)
	match phase:
		&"noticed":
			if child != null:
				child.face_toward(STATION_L_BUD, 10.0, 1.0)
				child.play_clip(&"GlanceBack", false)
			if ca != null and not ca.is_moving():
				ca.face_toward(STATION_L_BUD, 8.0, 1.0)
				ca.play_clip(&"CrowdTurn", true)
			if cb != null and not cb.is_moving():
				cb.face_toward(STATION_L_BUD, 8.0, 1.0)
				cb.play_clip(&"CrowdTurn", true)
			if near_local and _captions != null:
				_captions.show_caption("“Which side? I can't see!”", 2.2, &"jk_noticed")
		&"gathering":
			if child != null:
				var seat_target := Vector3(CHILD_SEAT_INITIAL.x, _ground_y(CHILD_SEAT_INITIAL), CHILD_SEAT_INITIAL.z)
				child.move_to(seat_target, 2.5, &"Run", &"GlanceBack", 4.0, runner_pos)
		&"invitation_available":
			if child != null:
				var scoot_pos := Vector3(CHILD_SEAT_SCOOTED.x, _ground_y(CHILD_SEAT_SCOOTED), CHILD_SEAT_SCOOTED.z)
				child.move_to(scoot_pos, 0.85, &"Shuffle", &"DoublePat", 2.0, STATION_L_BUD)
			if near_local and _captions != null:
				_captions.show_caption("“Here. You can see from here.”", 3.0, &"k_make_room")
		&"bud_opening":
			if child != null and child.get_current_clip() != &"Sit":
				child.play_clip(&"Sit", true)
			if near_local and _captions != null:
				_captions.show_caption("[bud seam loosens against the moss]", 2.2, &"l_bud_seam")
		&"welcomed":
			if carer != null:
				carer.play_clip(&"SettleBreathing", true)
			var newborn: GroveCastActor = _actors.get(&"Newborn")
			if newborn != null:
				newborn.visible = true
				newborn.play_clip(&"QuietRepeat", true)
			if child != null:
				child.play_clip(&"Sit", true)


func _project_square_phase_visuals(delta: float, runner_pos: Vector3, child: GroveCastActor,
		carer: GroveCastActor, newborn: GroveCastActor) -> void:
	var sq_phase := _session.square_phase
	var t := _session.square_phase_elapsed
	var near_local := _local_near_square(runner_pos, 22.0)

	if sq_phase == &"working_morning":
		_j_child_timer += delta
		_set_bud_open_amount(0.0)
		if newborn != null:
			newborn.visible = false
		_hide_birth_dust()
		if carer != null and carer.get_current_clip() != &"Kneel":
			carer.play_clip(&"Kneel", true)
		if child != null and not child.is_moving():
			var slot := int(fmod(_j_child_timer, 9.0) / 3.0)
			var desired_clip := &"Idle" if slot == 0 else (&"GlanceBack" if slot == 1 else &"Sit")
			if child.get_current_clip() != desired_clip:
				child.play_clip(desired_clip, true)
		return

	if sq_phase == &"noticed":
		_set_bud_open_amount(0.0)
		if newborn != null:
			newborn.visible = false
		if carer != null and carer.get_current_clip() != &"Kneel":
			carer.play_clip(&"Kneel", true)
		return

	if sq_phase == &"gathering":
		_set_bud_open_amount(0.0)
		if newborn != null:
			newborn.visible = false
		if child != null and not child.is_moving():
			var seat_target := Vector3(CHILD_SEAT_INITIAL.x, _ground_y(CHILD_SEAT_INITIAL), CHILD_SEAT_INITIAL.z)
			if child.global_position.distance_to(seat_target) > 0.35:
				child.move_to(seat_target, 2.5, &"Run", &"GlanceBack", 4.0, runner_pos)
		return

	if sq_phase == &"invitation_available":
		_set_bud_open_amount(0.0)
		if newborn != null:
			newborn.visible = false
		if child != null and not child.is_moving():
			var scoot_pos := Vector3(CHILD_SEAT_SCOOTED.x, _ground_y(CHILD_SEAT_SCOOTED), CHILD_SEAT_SCOOTED.z)
			if t < 1.1 and child.global_position.distance_to(scoot_pos) > 0.12:
				child.move_to(scoot_pos, 0.85, &"Shuffle", &"DoublePat", 2.0, STATION_L_BUD)
			else:
				child.global_position = scoot_pos
				child.face_toward(STATION_L_BUD, 10.0, 1.0)
				var desired := &"DoublePat" if fmod(t, 4.5) < 2.2 else &"Sit"
				if child.get_current_clip() != desired:
					child.play_clip(desired, true)
		return

	if sq_phase == &"bud_opening":
		# 0.0 -> 2.8s: The connected shell opens around Newborn
		var open_u := clampf(t / 2.8, 0.0, 1.0)
		var opening_ease := open_u * open_u * (3.0 - 2.0 * open_u)
		_set_bud_open_amount(opening_ease)
		if newborn != null:
			newborn.visible = open_u > 0.18
			var reveal_offset := NEWBORN_MOSS_OFFSET
			if not _bud_morph_meshes.is_empty():
				reveal_offset = NEWBORN_REVEAL_START_OFFSET.lerp(NEWBORN_REVEAL_END_OFFSET, opening_ease)
			newborn.global_position = Vector3(STATION_L_BUD.x, _ground_y(STATION_L_BUD), STATION_L_BUD.z) + reveal_offset
			newborn.face_toward(STATION_K, 10.0, 1.0)

		if t < 2.8:
			if newborn != null and newborn.get_current_clip() != &"CurledRest":
				newborn.play_clip(&"CurledRest", true)
			if carer != null and carer.get_current_clip() != &"Kneel":
				carer.play_clip(&"Kneel", true)
		elif t < 4.4:
			if not _ceremony_beat_flags.get(&"wing_catch", false):
				_ceremony_beat_flags[&"wing_catch"] = true
				if newborn != null:
					newborn.play_clip(&"WingCatch", false)
				if child != null and child.get_current_clip() != &"Sit":
					child.play_clip(&"Sit", true)
		elif t < 5.6:
			if not _ceremony_beat_flags.get(&"wing_release", false):
				_ceremony_beat_flags[&"wing_release"] = true
				if newborn != null:
					newborn.play_clip(&"WingRelease", false)
				if near_local and _sfx_wing_release_l != null:
					_sfx_wing_release_l.play()
				if near_local and _captions != null:
					_captions.show_caption("[a stuck wing frees with a few grains of dust]", 2.0, &"l_wing_release")
			_tick_birth_dust(clampf((t - 4.4) / 1.2, 0.0, 1.0))
		elif t < 8.4:
			_hide_birth_dust()
			if not _ceremony_beat_flags.get(&"offer_reach", false):
				_ceremony_beat_flags[&"offer_reach"] = true
				if carer != null:
					carer.play_clip(&"OfferFinger", false)
				if newborn != null:
					newborn.play_clip(&"Reach", false)
			if t >= 7.2 and not _ceremony_beat_flags.get(&"hush_drip", false):
				_ceremony_beat_flags[&"hush_drip"] = true
				if near_local and _sfx_dew_a != null:
					_sfx_dew_a.play()
		elif t < 9.9:
			_hide_birth_dust()
			if not _ceremony_beat_flags.get(&"whisper_toes", false):
				_ceremony_beat_flags[&"whisper_toes"] = true
				if near_local and _captions != null:
					_captions.show_caption("“Toes?”", 1.4, &"l_whisper_toes")
		else:
			_hide_birth_dust()
			if not _ceremony_beat_flags.get(&"whisper_all", false):
				_ceremony_beat_flags[&"whisper_all"] = true
				if child != null:
					child.play_clip(&"Whisper", false)
				if near_local and _captions != null:
					_captions.show_caption("“All of them.”", 1.8, &"l_whisper_all")
		return

	# Welcomed settled state
	_set_bud_open_amount(1.0)
	_hide_birth_dust()
	if newborn != null:
		newborn.visible = true
		var newborn_offset := NEWBORN_MOSS_OFFSET
		if not _bud_morph_meshes.is_empty():
			var settle_u := smoothstep(0.0, NEWBORN_SETTLE_DURATION, t)
			newborn_offset = NEWBORN_REVEAL_END_OFFSET.lerp(NEWBORN_MOSS_OFFSET, settle_u)
		newborn.global_position = Vector3(STATION_L_BUD.x, _ground_y(STATION_L_BUD), STATION_L_BUD.z) + newborn_offset
		if newborn.get_current_clip() != &"QuietRepeat":
			newborn.play_clip(&"QuietRepeat", true)
	if carer != null and carer.get_current_clip() != &"SettleBreathing":
		carer.play_clip(&"SettleBreathing", true)
	if _return_greet_anim_timer > 0.0:
		_return_greet_anim_timer = maxf(0.0, _return_greet_anim_timer - delta)
		if _return_greet_anim_timer <= 0.0 and child != null and child.get_current_clip() != &"Sit":
			child.play_clip(&"Sit", true)
	elif child != null and not child.is_moving():
		var scoot_pos := Vector3(CHILD_SEAT_SCOOTED.x, _ground_y(CHILD_SEAT_SCOOTED), CHILD_SEAT_SCOOTED.z)
		child.global_position = scoot_pos
		child.face_toward(STATION_L_BUD, 8.0, delta)
		if child.get_current_clip() != &"Sit" and child.get_current_clip() != &"ReturnGreet":
			child.play_clip(&"Sit", true)
	_apply_cup_nudged_visual(_session.cup_nudged_aside)


func _tick_return_greeting_check(delta: float, runner_pos: Vector3, witnesses: Array[Vector3]) -> void:
	if _return_cooldown > 0.0:
		_return_cooldown = maxf(0.0, _return_cooldown - delta)
	var min_dist := 999.0
	for p: Vector3 in witnesses:
		min_dist = minf(min_dist, Vector2(p.x - STATION_K.x, p.z - STATION_K.z).length())
	if min_dist > 9.0:
		_return_left_k = true
	elif _return_left_k and min_dist <= 5.4 and _return_cooldown <= 0.0:
		_return_left_k = false
		_return_cooldown = 5.0
		_trigger_return_greeting(runner_pos)


func _trigger_return_greeting(runner_pos: Vector3) -> void:
	_session.record_return_greet()
	_return_greet_anim_timer = 1.8
	var child: GroveCastActor = _actors.get(&"LocalChild")
	if child != null:
		child.face_toward(runner_pos, 10.0, 1.0)
		child.play_clip(&"ReturnGreet", false)
	_apply_cup_nudged_visual(true)
	if _local_near_square(runner_pos, 16.0):
		if _sfx_cup_slide_k != null:
			_sfx_cup_slide_k.play()
		if _captions != null:
			_captions.show_caption("[acorn cup nudged aside on the moss]", 2.2, &"k_cup_nudged")


func _apply_cup_nudged_visual(nudged: bool) -> void:
	if _acorn_cup_k_node == null:
		return
	if nudged:
		_acorn_cup_k_node.global_position = _acorn_cup_k_base_pos + Vector3(-0.36, 0.0, -0.22)
		_acorn_cup_k_node.rotation.y = _acorn_cup_k_base_yaw + 0.42
	else:
		_acorn_cup_k_node.global_position = _acorn_cup_k_base_pos
		_acorn_cup_k_node.rotation.y = _acorn_cup_k_base_yaw


func _set_bud_open_amount(open_u: float) -> void:
	var u := clampf(open_u, 0.0, 1.0)
	_bud_open_angle_deg = u * 62.0
	for idx in _bud_lobe_nodes.size():
		var lobe := _bud_lobe_nodes[idx]
		var axis := _bud_lobe_axes[idx]
		var base_b := _bud_lobe_base_bases[idx]
		var max_deg := _bud_lobe_max_deg[idx] if idx < _bud_lobe_max_deg.size() else 56.0
		var rot := Basis(axis, deg_to_rad(max_deg * u))
		lobe.transform = Transform3D(rot * base_b, Vector3.ZERO)
	for idx in _bud_morph_meshes.size():
		_bud_morph_meshes[idx].set_blend_shape_value(_bud_morph_shape_indices[idx], u)
	if _bud_velvet_core != null:
		_bud_velvet_core.scale = Vector3(1.0 + 0.14 * u, lerpf(1.0, 0.24, u), 1.0 + 0.14 * u)


func _tick_birth_dust(u: float) -> void:
	var origin := Vector3(STATION_L_BUD.x + 0.08, _ground_y(STATION_L_BUD) + 0.34, STATION_L_BUD.z + 0.06)
	var alive := u > 0.0 and u < 0.98
	for idx in _birth_dust_grains.size():
		var g := _birth_dust_grains[idx]
		g.visible = alive
		if alive:
			var angle := float(idx) * 0.95 + u * 0.6
			var spread := 0.05 + 0.16 * u
			g.global_position = origin + Vector3(cos(angle) * spread, -0.18 * u + 0.03 * sin(angle * 2.0), sin(angle) * spread)


func _hide_birth_dust() -> void:
	for g: MeshInstance3D in _birth_dust_grains:
		g.visible = false


func _project_square_phase_immediately() -> void:
	var child: GroveCastActor = _actors.get(&"LocalChild")
	var carer: GroveCastActor = _actors.get(&"Carer")
	var newborn: GroveCastActor = _actors.get(&"Newborn")
	match _session.square_phase:
		&"working_morning":
			_set_bud_open_amount(0.0)
			if child != null:
				child.snap_to_station(Vector3(CHILD_WAIT_POS.x, _ground_y(CHILD_WAIT_POS), CHILD_WAIT_POS.z), 0.55, &"Idle", true)
			if carer != null:
				carer.snap_to_station(Vector3(CARER_STATION.x, _ground_y(CARER_STATION), CARER_STATION.z), 2.15, &"Kneel", true)
			if newborn != null:
				newborn.visible = false
		&"noticed", &"gathering":
			_set_bud_open_amount(0.0)
			if child != null:
				child.snap_to_station(Vector3(CHILD_SEAT_INITIAL.x, _ground_y(CHILD_SEAT_INITIAL), CHILD_SEAT_INITIAL.z), 2.35, &"GlanceBack", true)
			if newborn != null:
				newborn.visible = false
		&"invitation_available":
			_set_bud_open_amount(0.0)
			if child != null:
				child.snap_to_station(Vector3(CHILD_SEAT_SCOOTED.x, _ground_y(CHILD_SEAT_SCOOTED), CHILD_SEAT_SCOOTED.z), 2.35, &"DoublePat", true)
			if newborn != null:
				newborn.visible = false
		&"bud_opening", &"welcomed":
			if child != null:
				child.snap_to_station(Vector3(CHILD_SEAT_SCOOTED.x, _ground_y(CHILD_SEAT_SCOOTED), CHILD_SEAT_SCOOTED.z), 1.78, &"Sit", true)
				child.face_toward(STATION_L_BUD, 10.0, 1.0)
			_ceremony_beat_flags.clear()
			var t_cur := _session.square_phase_elapsed
			if _session.square_phase == &"bud_opening":
				if t_cur >= 4.4:
					_ceremony_beat_flags[&"wing_catch"] = true
				if t_cur >= 5.6:
					_ceremony_beat_flags[&"wing_release"] = true
				if t_cur >= 8.4:
					_ceremony_beat_flags[&"offer_reach"] = true
					_ceremony_beat_flags[&"hush_drip"] = true
				if t_cur >= 9.9:
					_ceremony_beat_flags[&"whisper_toes"] = true
			var runner_pos := _runner.global_position if _runner != null else Vector3.ZERO
			_project_square_phase_visuals(0.0, runner_pos, child, carer, newborn)


func _tick_hush_audio(delta: float) -> void:
	var target_hush := 0.0
	if _session.square_phase in [&"noticed", &"gathering", &"invitation_available", &"bud_opening"]:
		target_hush = 1.0
	elif _session.square_phase == &"welcomed":
		target_hush = 0.15
	_hush_factor = lerpf(_hush_factor, target_hush, clampf(delta * 2.5, 0.0, 1.0))
	if _sfx_square_j != null:
		_sfx_square_j.volume_db = lerpf(-12.0, -28.0, _hush_factor)
	if _sfx_grove_bed != null:
		_sfx_grove_bed.volume_db = -19.0
	if _sfx_runnel_h != null:
		_sfx_runnel_h.volume_db = -14.0


func trigger_station_b_reveal() -> void:
	if _b_active or _session.opening_reveal_completed:
		return
	_b_active = true
	_b_elapsed = 0.0
	_b_landed = false
	_b_said_push = false
	if _sfx_bee_b != null and not _sfx_bee_b.playing:
		_sfx_bee_b.play()


func _tick_station_b_reveal(delta: float) -> void:
	_b_elapsed += delta
	var bee: GroveCastActor = _actors.get(&"BumblebeeB")
	var blossom_target := Vector3(BERRY_B_BASE.x + 0.16, _ground_y(BERRY_B_BASE) + 2.22, BERRY_B_BASE.z + 0.14)

	if _b_elapsed < 0.85:
		if bee != null:
			bee.global_position = blossom_target + Vector3(0.26, 0.22 + 0.04 * sin(_b_elapsed * 8.0), 0.32)
			bee.face_toward(blossom_target)
		_update_hero_droplet_b()
		return

	if not _b_landed:
		_b_landed = true
		if _sfx_bee_b != null:
			_sfx_bee_b.stop()
		if bee != null:
			bee.play_clip(&"Land", false)
		if _captions != null:
			_captions.show_caption("[bee settles on blossom]", 2.2, &"b_bee_land")

	var t_land := _b_elapsed - 0.85
	if _berry_b_visual != null:
		var bow_deg := 0.0
		if t_land < 1.8:
			var env := sin(minf(t_land / 1.8, 1.0) * PI)
			var wobble := sin(t_land * 6.5) * exp(-t_land * 1.4)
			bow_deg = -18.5 * env - 4.0 * wobble
		elif t_land < 3.6:
			var settle_t := t_land - 1.8
			bow_deg = -4.5 * sin(settle_t * 5.0) * exp(-settle_t * 2.2)
		_berry_b_visual.rotation_degrees.z = bow_deg
	_update_hero_droplet_b()

	if bee != null:
		if t_land < 1.9:
			bee.global_position = blossom_target + Vector3(0.0, -0.05 * sin(minf(t_land, 1.0) * PI * 0.5), 0.0)
			if t_land > 0.7 and bee.get_current_clip() != &"Settle":
				bee.play_clip(&"Settle", true)
		elif t_land < 4.2:
			if bee.get_current_clip() != &"PushOff":
				bee.play_clip(&"PushOff", false)
			var u := (t_land - 1.9) / 2.3
			bee.global_position = blossom_target.lerp(Vector3(-4.0, 5.4, 30.0), u)
			bee.face_toward(Vector3(6.0, 5.4, 18.0))
		else:
			if bee.get_current_clip() != &"Hover":
				bee.play_clip(&"Hover", true)
			bee.global_position = Vector3(11.5, 4.4, 24.0)

	if not _b_said_push and t_land >= 1.95:
		_b_said_push = true
		if _captions != null:
			_captions.show_caption("“Give it a push from your side!”", 2.8, &"d_overheard")
		if _sfx_square_j != null:
			_sfx_square_j.play()

	if t_land >= 4.4:
		_b_active = false
		_session.mark_opening_reveal_completed()


func _tick_station_b_sun_motes(delta: float, runner_pos: Vector3) -> void:
	_b_mote_timer += delta
	var show_motes := runner_pos.distance_to(STATION_B) <= 14.0
	for idx in _b_sun_motes.size():
		var m := _b_sun_motes[idx]
		m.visible = show_motes
		if show_motes:
			var ph := _b_mote_timer * 0.6 + float(idx) * 1.1
			m.global_position = Vector3(-8.4 + sin(ph) * 0.85, _ground_y(STATION_B) + 1.55 + cos(ph * 1.3) * 0.35, 36.2 + cos(ph * 0.9) * 0.75)


func trigger_station_d_porters() -> void:
	if _session.porter_phase != GroveSession.PorterPhase.WORKING:
		return
	_session.set_porter_phase(GroveSession.PorterPhase.STRAIN_SLIP)
	_d_elapsed = 0.0
	_d_slip_cued = false
	_d_hoist_sfx_played = false
	var a: GroveCastActor = _actors.get(&"CarrierA")
	var b: GroveCastActor = _actors.get(&"CarrierB")
	if a != null:
		a.play_clip(&"Brace", true)
	if b != null:
		b.play_clip(&"Pull", true)
	if _sfx_sling_d != null:
		_sfx_sling_d.play()


func _tick_station_d_porters(delta: float) -> void:
	_d_elapsed += delta
	var a: GroveCastActor = _actors.get(&"CarrierA")
	var b: GroveCastActor = _actors.get(&"CarrierB")
	var base_y := _ground_y(STATION_D)

	if _d_elapsed < 1.2:
		if _loose_berry_d_node != null:
			_loose_berry_d_node.global_position = Vector3(STATION_D.x, base_y + 0.09 * sin((_d_elapsed / 1.2) * PI * 0.5), STATION_D.z)
		return

	if not _d_slip_cued:
		_d_slip_cued = true
		if a != null:
			a.play_clip(&"Slip", false)
		if b != null:
			b.play_clip(&"Slip", false)
		if _captions != null:
			_captions.show_caption("“It's a good one, though.”", 2.4, &"d_slip_remark")
		if _sfx_sling_d != null:
			_sfx_sling_d.play()
		if _sfx_scuff_d != null:
			_sfx_scuff_d.play()

	if _d_elapsed < 2.3:
		var t_slip := (_d_elapsed - 1.2) / 1.1
		if _loose_berry_d_node != null:
			_loose_berry_d_node.global_position = Vector3(STATION_D.x + 0.08 * sin(t_slip * PI), base_y + 0.09 * (1.0 - t_slip), STATION_D.z)
		return

	if _d_elapsed < 3.2:
		if a != null and a.get_current_clip() != &"Wave":
			a.play_clip(&"Wave", false)
		if b != null and b.get_current_clip() != &"Sit":
			b.play_clip(&"Sit", true)
		return

	if _session.porter_phase == GroveSession.PorterPhase.STRAIN_SLIP:
		_session.set_porter_phase(GroveSession.PorterPhase.HOIST_SETTLE)
		if a != null:
			a.play_clip(&"Carry", true)
		if b != null:
			b.play_clip(&"Carry", true)

	if _d_elapsed < 5.2:
		if not _d_hoist_sfx_played and _d_elapsed >= 4.7:
			_d_hoist_sfx_played = true
			if _sfx_scuff_d != null:
				_sfx_scuff_d.play()
		var u := (_d_elapsed - 3.2) / 2.0
		var start_p := Vector3(STATION_D.x, base_y, STATION_D.z)
		var end_p := Vector3(SHELF_D.x, _ground_y(SHELF_D) + 0.18, SHELF_D.z)
		var arc_p := start_p.lerp(end_p, u) + Vector3(0.0, 0.36 * sin(u * PI), 0.0)
		if _loose_berry_d_node != null:
			_loose_berry_d_node.global_position = arc_p
		return

	force_porters_settled_state()


func force_porters_settled_state(snap_immediately: bool = false) -> void:
	_session.set_porter_phase(GroveSession.PorterPhase.SETTLED)
	if _loose_berry_d_node != null:
		_loose_berry_d_node.visible = false
	if _berry_sling_d_node != null:
		_berry_sling_d_node.visible = false
	if _settled_berry_d != null:
		_settled_berry_d.visible = true
		_settled_berry_d.global_position = Vector3(SHELF_D.x, _ground_y(SHELF_D) + 0.18, SHELF_D.z)
	if _slack_sling_d != null:
		_slack_sling_d.visible = true
		_slack_sling_d.global_position = Vector3(STATION_D.x, _ground_y(STATION_D) + 0.01, STATION_D.z)

	var a: GroveCastActor = _actors.get(&"CarrierA")
	var b: GroveCastActor = _actors.get(&"CarrierB")
	var pos_a := Vector3(-1.35, _ground_y(Vector3(-1.35, 2.0, -5.2)), -5.2)
	var pos_b := Vector3(1.85, _ground_y(Vector3(1.85, 2.0, -5.4)), -5.4)
	if a != null:
		if not snap_immediately and a.global_position.distance_to(pos_a) > 8.0 and a.global_position.distance_to(STATION_D) < 5.0:
			a.move_to(pos_a, 1.8, &"Walk", &"CrowdTurn", 8.0, pos_b)
		else:
			a.snap_to_station(pos_a, 1.4, &"CrowdTurn", true)
	if b != null:
		if not snap_immediately and b.global_position.distance_to(pos_b) > 8.0 and b.global_position.distance_to(STATION_D) < 5.0:
			b.move_to(pos_b, 1.8, &"Walk", &"Idle", 8.0, pos_a)
		else:
			b.snap_to_station(pos_b, -1.2, &"Idle", true)


func _tick_station_j_porter_check(runner_pos: Vector3) -> void:
	if not _d09_witnessed and runner_pos.distance_to(STATION_J) <= 6.5:
		_d09_witnessed = true
		var a: GroveCastActor = _actors.get(&"CarrierA")
		if a != null and not a.is_moving():
			a.play_clip(&"CrowdTurn", true)


func _tick_station_a_drip(delta: float, runner_pos: Vector3) -> void:
	_a_drip_timer += delta
	var near_a := runner_pos.distance_to(STATION_A) <= 7.5
	if _dew_drop_a == null:
		return
	var shell_y := _ground_y(STATION_A)
	var cycle := fposmod(_a_drip_timer, 4.2)
	if cycle < 0.75:
		_dew_drop_a.visible = true
		var u := cycle / 0.75
		_dew_drop_a.global_position = Vector3(STATION_A.x, shell_y + 2.15 - u * 2.02, STATION_A.z)
	else:
		if _dew_drop_a.visible:
			_dew_drop_a.visible = false
			if near_a and _sfx_dew_a != null:
				_sfx_dew_a.play()
				if _captions != null and not _captions.is_caption_visible() and _session.opening_reveal_completed:
					_captions.show_caption("[soft drip · tok]", 1.6, &"a_dew_tok")


func _tick_station_h_spider(delta: float, runner_pos: Vector3) -> void:
	_h_cycle_timer += delta
	var cycle := fposmod(_h_cycle_timer, 7.2)
	var spider: GroveCastActor = _actors.get(&"DewSpiderH")
	var near_h := runner_pos.distance_to(STATION_H_WEB) <= 13.0
	var web_top := Vector3(STATION_H_WEB.x, _ground_y(STATION_H_WEB) + 0.24, STATION_H_WEB.z)
	var leaf_top := Vector3(STATION_H_LEAF.x, _ground_y(STATION_H_LEAF) + 0.34, STATION_H_LEAF.z)

	if cycle < 1.6:
		_h_drip_fired = false
		if spider != null and spider.get_current_clip() != &"Idle":
			spider.play_clip(&"Idle", true)
		if _spider_drop_h != null:
			_spider_drop_h.visible = false
		if _folded_leaf_h_visual != null:
			_folded_leaf_h_visual.rotation_degrees.z = lerpf(_folded_leaf_h_visual.rotation_degrees.z, 0.0, clampf(delta * 5.0, 0.0, 1.0))
	elif cycle < 3.6:
		if spider != null and spider.get_current_clip() != &"DrawThread":
			spider.play_clip(&"DrawThread", false)
		var u := (cycle - 1.6) / 2.0
		if _spider_drop_h != null:
			_spider_drop_h.visible = true
			_spider_drop_h.global_position = web_top.lerp(leaf_top, u) + Vector3(0.0, 0.06 * sin(u * PI), 0.0)
	elif cycle < 5.4:
		if spider != null and spider.get_current_clip() != &"Release":
			spider.play_clip(&"Release", false)
		if not _h_drip_fired:
			_h_drip_fired = true
			_session.record_spider_cycle()
			if near_h:
				if _sfx_leaf_h != null:
					_sfx_leaf_h.play()
				if _captions != null and not _captions.is_caption_visible() and _session.square_phase != &"bud_opening":
					_captions.show_caption("[dew drop tips folded leaf]", 2.0, &"h_leaf_drip")
		var tip_u := (cycle - 3.6) / 1.8
		if _folded_leaf_h_visual != null:
			_folded_leaf_h_visual.rotation_degrees.z = -16.0 * sin(tip_u * PI)
		if _spider_drop_h != null:
			_spider_drop_h.visible = tip_u < 0.75
			_spider_drop_h.global_position = leaf_top.lerp(Vector3(9.4, _ground_y(Vector3(9.4, 0.3, 12.0)) - 0.04, 12.0), tip_u)
	else:
		if spider != null and spider.get_current_clip() != &"Turn":
			spider.play_clip(&"Turn", false)
		if _spider_drop_h != null:
			_spider_drop_h.visible = false
		if _folded_leaf_h_visual != null:
			_folded_leaf_h_visual.rotation_degrees.z = lerpf(_folded_leaf_h_visual.rotation_degrees.z, 0.0, clampf(delta * 6.0, 0.0, 1.0))


func _tick_station_i_cycle(delta: float, runner_pos: Vector3) -> void:
	_i_cycle_timer += delta
	var cycle := fposmod(_i_cycle_timer, 8.8)
	var bee: GroveCastActor = _actors.get(&"BumblebeeI")
	var near_i := runner_pos.distance_to(STATION_I_BELL) <= 22.0 and not _b_active
	var bell_lip := Vector3(STATION_I_BELL.x, _ground_y(STATION_I_BELL) + 3.85, STATION_I_BELL.z)

	if cycle < 2.4:
		_i_dust_fired = false
		if bee != null:
			if bee.get_current_clip() != &"Brush":
				bee.play_clip(&"Brush", true)
			bee.global_position = STATION_I_TASSEL + Vector3(0.18 * sin(cycle * 2.5), -0.15, 0.14 * cos(cycle * 2.5))
		_hide_pollen_and_pulse()
	elif cycle < 4.4:
		var u := (cycle - 2.4) / 2.0
		if not _i_dust_fired:
			_i_dust_fired = true
			_session.record_bee_pollen_cycle()
			if near_i and _sfx_bee_i != null:
				_sfx_bee_i.play()
		if bee != null:
			if bee.get_current_clip() != &"Hover":
				bee.play_clip(&"Hover", true)
			bee.global_position = STATION_I_TASSEL.lerp(bell_lip, u)
		for idx in _pollen_grains.size():
			var g: MeshInstance3D = _pollen_grains[idx]
			g.visible = true
			var phase := clampf(u * 1.15 - idx * 0.04, 0.0, 1.0)
			var spread := Vector3(sin(idx * 1.9) * 0.48 * phase, 0.0, cos(idx * 2.3) * 0.48 * phase)
			g.global_position = STATION_I_TASSEL.lerp(bell_lip, phase) + spread
		if _bell_cup_i_visual != null:
			_bell_cup_i_visual.rotation_degrees.x = -12.0 * sin(clampf((u - 0.55) / 0.45, 0.0, 1.0) * PI)
	elif cycle < 6.6:
		var u_pulse := (cycle - 4.4) / 2.2
		for g: MeshInstance3D in _pollen_grains:
			g.visible = false
		if bee != null:
			bee.global_position = bell_lip.lerp(STATION_I_TASSEL + Vector3(0.45, 0.25, 0.35), minf(1.0, u_pulse * 1.2))
		if _bell_cup_i_visual != null:
			_bell_cup_i_visual.rotation_degrees.x = lerpf(_bell_cup_i_visual.rotation_degrees.x, 0.0, clampf(delta * 5.0, 0.0, 1.0))
		if _root_pulse != null:
			_root_pulse.visible = true
			var seg_f := u_pulse * float(ROOT_LIGHT_POINTS.size() - 1)
			var i0 := mini(ROOT_LIGHT_POINTS.size() - 2, int(seg_f))
			var t_seg := seg_f - float(i0)
			var p0: Vector3 = ROOT_LIGHT_POINTS[i0]
			var p1: Vector3 = ROOT_LIGHT_POINTS[i0 + 1]
			var pos := p0.lerp(p1, t_seg)
			_root_pulse.global_position = pos
			if pos.distance_squared_to(p1) > 0.0001:
				_root_pulse.look_at(p1, Vector3.UP)
	else:
		if bee != null and bee.get_current_clip() != &"Hover":
			bee.play_clip(&"Hover", true)
		_hide_pollen_and_pulse()


func _hide_pollen_and_pulse() -> void:
	for g: MeshInstance3D in _pollen_grains:
		g.visible = false
	if _root_pulse != null:
		_root_pulse.visible = false


func _tick_station_n_breeze(delta: float, runner_pos: Vector3) -> void:
	_n_breeze_timer += delta
	var near_n := runner_pos.distance_to(STATION_N) <= 10.5
	if near_n:
		_d12_witnessed = true
	for idx in _n_breeze_targets.size():
		var target := _n_breeze_targets[idx]
		var amp := 4.5 if near_n else 1.8
		target.rotation_degrees.z = amp * sin(_n_breeze_timer * 1.4 - idx * 0.75)


func bind_lan_session(session: LanRegionSession) -> void:
	if session == null:
		return
	_lan_session = session
	if session.is_guest_session():
		_session.host_authoritative = false
		if not session.region_state_received.is_connected(_on_lan_region_state_received):
			session.region_state_received.connect(_on_lan_region_state_received)
		var initial_state := session.get_initial_region_state()
		_on_lan_region_state_received(initial_state)
	else:
		_session.host_authoritative = true
		session.set_region_state_provider(Callable(self, &"get_lan_grove_snapshot"))


func get_lan_grove_snapshot() -> Dictionary:
	return _session.get_snapshot() if _session != null else {}


func _on_session_shared_state_changed() -> void:
	if _lan_session != null and _is_host_authority():
		_lan_session.broadcast_region_state()


func _on_lan_region_state_received(state: Dictionary) -> void:
	if state.has("grove") and state["grove"] is Dictionary:
		apply_session_snapshot(state["grove"])


func set_no_bloom_debug_mode(enabled: bool) -> void:
	_no_bloom_debug = enabled
	for i in _emission_materials.size():
		_emission_materials[i].emission_enabled = false if enabled else _emission_defaults[i]
	var parent_root := get_parent()
	var world_env := parent_root.get_node_or_null("WorldEnvironment") as WorldEnvironment if parent_root != null else null
	if world_env != null and world_env.environment != null:
		world_env.environment.glow_enabled = false


func get_session() -> GroveSession:
	return _session


func get_actor(actor_name: StringName) -> GroveCastActor:
	return _actors.get(actor_name)


func get_caption_overlay() -> GroveCaptionOverlay:
	return _captions


func get_hush_factor() -> float:
	return _hush_factor


func get_bud_open_angle_deg() -> float:
	return _bud_open_angle_deg


func get_acorn_cup_offset() -> float:
	if _acorn_cup_k_node == null:
		return 0.0
	return _acorn_cup_k_node.global_position.distance_to(_acorn_cup_k_base_pos)


func apply_session_snapshot(snap: Dictionary) -> void:
	if _session == null:
		return
	var prev_phase := _session.square_phase
	var prev_elapsed := _session.square_phase_elapsed
	_session.apply_snapshot(snap)
	if _session.porter_phase >= GroveSession.PorterPhase.SETTLED:
		force_porters_settled_state(true)
	var time_jumped := absf(_session.square_phase_elapsed - prev_elapsed) >= 1.2
	if not _is_host_authority() and _session.square_phase != prev_phase and _runner != null:
		_apply_phase_enter_cues(_session.square_phase, _runner.global_position)
	if _session.square_phase != prev_phase or (_session.square_phase == &"welcomed" and prev_phase != &"welcomed") or time_jumped:
		_project_square_phase_immediately()
	if _session.cup_nudged_aside:
		_apply_cup_nudged_visual(true)


func get_discovery_status() -> Dictionary:
	var child: GroveCastActor = _actors.get(&"LocalChild")
	var newborn: GroveCastActor = _actors.get(&"Newborn")
	return {
		"D01_dew_tok_ready": _sfx_dew_a != null and _dew_drop_a != null,
		"D02_berry_b_revealed": _session.opening_reveal_completed,
		"D03_porters_settled": _session.porter_phase == GroveSession.PorterPhase.SETTLED and _session.berry_on_shelf,
		"D04_torso_seed_present": _torso_seed_c_node != null and _torso_seed_c_node.visible,
		"D05_sock_line_present": _socks_line_j_node != null and _socks_line_j_node.visible,
		"D06_spider_cycles": _session.spider_cycle_count,
		"D07_bee_pollen_cycles": _session.bee_pollen_cycle_count,
		"D08_child_made_room": _session.square_phase_index() >= _session.square_phase_index(&"invitation_available") and child != null,
		"D09_stained_palm_porter": _actors.has(&"CarrierA"),
		"D10_birth_welcomed": _session.square_phase == &"welcomed" and newborn != null and newborn.visible and _bud_open_angle_deg >= 45.0,
		"D11_return_cup_nudged": _session.cup_nudged_aside and _session.return_greet_count >= 1,
		"D12_n_breeze_witnessed": _d12_witnessed,
		"square_phase": String(_session.square_phase),
		"bud_closed_for_cp5": _pocket_bud_l_node != null and _pocket_bud_l_node.visible and _bud_open_angle_deg < 1.0,
	}


func trigger_station_h_cycle_for_test() -> void:
	_h_cycle_timer = 1.65


func trigger_station_i_cycle_for_test() -> void:
	_i_cycle_timer = 2.45
