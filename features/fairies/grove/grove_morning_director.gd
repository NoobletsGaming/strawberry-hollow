class_name GroveMorningDirector
extends Node3D

## Coordinates CP4 ambient life, discovery cues (D01-D09, D12), preliminary
## spatial audio, and pause-aware captions for First Steps Grove.
## Excluded from grove_neutral_review.tscn; leaves CP5 birth machinery inactive.

const CAST_DIR := "res://features/fairies/grove/"
const PROPS_DIR := "res://assets/environment/grove_props/"
const FLORA_DIR := "res://assets/environment/woodland/grove_flora/"

const SFX_DEW_TOK := preload("res://assets/audio/grove/SFX_Grove_DewTok.wav")
const SFX_LEAF_DRIP := preload("res://assets/audio/grove/SFX_Grove_LeafDrip.wav")
const SFX_BEE_BUZZ := preload("res://assets/audio/grove/SFX_Grove_BeeBuzz.wav")
const SFX_SLING_CREAK := preload("res://assets/audio/grove/SFX_Grove_SlingCreak.wav")
const SFX_MORNING_MURMUR := preload("res://assets/audio/grove/SFX_Grove_MorningMurmur.wav")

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
const STATION_L_BUD := Vector3(1.5, 3.0, -18.2)
const STATION_N := Vector3(24.0, 2.2, -12.0)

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
var _n_breeze_targets: Array[Node3D] = []

# CP4 visual props owned by GroveMorningDirector
var _settled_berry_d: Node3D
var _slack_sling_d: Node3D
var _dew_drop_a: MeshInstance3D
var _spider_drop_h: MeshInstance3D
var _pollen_grains: Array[MeshInstance3D] = []
var _root_pulse: MeshInstance3D

# Audio players (clean positional 3D, respects master mute / pause)
var _sfx_dew_a: AudioStreamPlayer3D
var _sfx_bee_b: AudioStreamPlayer3D
var _sfx_sling_d: AudioStreamPlayer3D
var _sfx_leaf_h: AudioStreamPlayer3D
var _sfx_bee_i: AudioStreamPlayer3D
var _sfx_square_j: AudioStreamPlayer3D

# Encounter timers & flags
var _b_active := false
var _b_elapsed := 0.0
var _b_said_push := false
var _b_landed := false

var _d_elapsed := 0.0
var _d_slip_cued := false

var _a_drip_timer := 2.4
var _h_cycle_timer := 0.5
var _h_drip_fired := false
var _i_cycle_timer := 1.2
var _i_dust_fired := false
var _j_child_timer := 0.0
var _n_breeze_timer := 0.0
var _d12_witnessed := false
var _d09_witnessed := false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _ready() -> void:
	_session = GroveSession.new()
	_session.name = "GroveSession"
	add_child(_session)

	_captions = GroveCaptionOverlay.new()
	_captions.name = "CaptionOverlay"
	add_child(_captions)

	_resolve_scene_refs()
	_spawn_cast_actors()
	_spawn_dynamic_props()
	_setup_audio()
	_apply_initial_grounding()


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
		["LocalChild", "local_child", Vector3(-4.2, 3.0, -11.6), 0.45, &"Idle"],
		["Carer", "carer", Vector3(0.45, 3.0, -17.55), 2.15, &"Kneel"],
	]
	for spec in specs:
		var actor := GroveCastActor.new()
		actor.name = spec[0]
		add_child(actor)
		actor.setup(spec[1], CAST_DIR + spec[1] + ".glb", spec[4])
		actor.global_position = spec[2]
		actor.rotation.y = spec[3]
		_actors[StringName(spec[0])] = actor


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
	var dew_mat := StandardMaterial3D.new()
	dew_mat.albedo_color = Color(0.84, 0.96, 1.0, 0.85)
	dew_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dew_mat.roughness = 0.12
	dew_mat.emission_enabled = true
	dew_mat.emission = Color(0.45, 0.72, 0.85)
	dew_mat.emission_energy_multiplier = 0.25

	_dew_drop_a = MeshInstance3D.new()
	_dew_drop_a.name = "DewDropA"
	_dew_drop_a.mesh = bead_mesh
	_dew_drop_a.material_override = dew_mat
	_dew_drop_a.visible = false
	add_child(_dew_drop_a)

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
	grain_mat.roughness = 0.45
	grain_mat.emission_enabled = true
	grain_mat.emission = Color(1.0, 0.84, 0.32)
	grain_mat.emission_energy_multiplier = 0.85
	for idx in range(12):
		var g := MeshInstance3D.new()
		g.name = "PollenGrain_%d" % idx
		g.mesh = grain_mesh
		g.material_override = grain_mat
		g.visible = false
		add_child(g)
		_pollen_grains.append(g)

	var pulse_mesh := SphereMesh.new()
	pulse_mesh.radius = 0.16
	pulse_mesh.height = 0.18
	pulse_mesh.radial_segments = 8
	pulse_mesh.rings = 4
	var pulse_mat := StandardMaterial3D.new()
	pulse_mat.albedo_color = Color(1.0, 0.80, 0.35, 0.88)
	pulse_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pulse_mat.roughness = 0.35
	pulse_mat.emission_enabled = true
	pulse_mat.emission = Color(1.0, 0.72, 0.22)
	pulse_mat.emission_energy_multiplier = 1.65
	_root_pulse = MeshInstance3D.new()
	_root_pulse.name = "WaterRootPulseI"
	_root_pulse.mesh = pulse_mesh
	_root_pulse.material_override = pulse_mat
	_root_pulse.scale = Vector3(1.1, 0.55, 1.8)
	_root_pulse.visible = false
	add_child(_root_pulse)


func _setup_audio() -> void:
	_sfx_dew_a = _make_player3d("AudioDewShellA", SFX_DEW_TOK, Vector3(STATION_A.x, _ground_y(STATION_A) + 0.12, STATION_A.z), 12.0, -6.0)
	_sfx_bee_b = _make_player3d("AudioBeeB", SFX_BEE_BUZZ, Vector3(BERRY_B_BASE.x, _ground_y(BERRY_B_BASE) + 2.0, BERRY_B_BASE.z), 14.0, -10.0)
	_sfx_sling_d = _make_player3d("AudioSlingD", SFX_SLING_CREAK, Vector3(STATION_D.x, _ground_y(STATION_D) + 0.3, STATION_D.z), 20.0, -4.0)
	_sfx_leaf_h = _make_player3d("AudioLeafDripH", SFX_LEAF_DRIP, Vector3(STATION_H_LEAF.x, _ground_y(STATION_H_LEAF) + 0.25, STATION_H_LEAF.z), 14.0, -5.0)
	_sfx_bee_i = _make_player3d("AudioBeeI", SFX_BEE_BUZZ, STATION_I_TASSEL, 18.0, -10.0)
	_sfx_square_j = _make_player3d("AudioMorningSquareJ", SFX_MORNING_MURMUR, Vector3(STATION_J.x, _ground_y(STATION_J) + 0.8, STATION_J.z), 22.0, -12.0)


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


func _process(delta: float) -> void:
	if _runner == null:
		_runner = get_node_or_null(runner_path) as ParkourController
		if _runner == null:
			return
	var runner_pos := _runner.global_position

	# Station A slow drip cadence (D01)
	_tick_station_a_drip(delta, runner_pos)

	# Station B bee reveal (Task 4.2 + D02)
	if not _session.opening_reveal_completed and not _b_active:
		if runner_pos.distance_to(STATION_B) <= 4.2 or (_opening_framing != null and bool(_opening_framing.call("has_triggered_opening"))):
			trigger_station_b_reveal()
	if _b_active:
		_tick_station_b_reveal(delta)

	# Station D porter team (Task 4.3 + D03 + D09)
	if _session.porter_phase == GroveSession.PorterPhase.WORKING:
		if runner_pos.distance_to(STATION_D) <= 14.0 or (_session.opening_reveal_completed and runner_pos.distance_to(Vector3(0.0, 2.5, 28.0)) <= 12.0):
			trigger_station_d_porters()
	elif _session.porter_phase == GroveSession.PorterPhase.STRAIN_SLIP or _session.porter_phase == GroveSession.PorterPhase.HOIST_SETTLE:
		_tick_station_d_porters(delta)
	elif _session.porter_phase == GroveSession.PorterPhase.SETTLED:
		_tick_station_j_porter_check(runner_pos)

	# Station H dew spider repeatable loop (Task 4.4 + D06)
	_tick_station_h_spider(delta, runner_pos)

	# Station I bee tassel -> bell cup -> root light repeatable loop (Task 4.4 + D07)
	_tick_station_i_cycle(delta, runner_pos)

	# Station J/K living square idle & Child response without opening CP5 birth bud (Task 4.5)
	_tick_station_jk_residents(delta, runner_pos)

	# Station N distant sequential breeze wave (Task 4.4 + D12)
	_tick_station_n_breeze(delta, runner_pos)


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
		# Quiet stillness on the berry before bee lands
		if bee != null:
			bee.global_position = blossom_target + Vector3(0.26, 0.22 + 0.04 * sin(_b_elapsed * 8.0), 0.32)
			bee.face_toward(blossom_target)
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
		# Bowed shared stalk: peaks around ~20 deg with single damped overshoot before resting
		var bow_deg := 0.0
		if t_land < 1.8:
			var env := sin(minf(t_land / 1.8, 1.0) * PI)
			var wobble := sin(t_land * 6.5) * exp(-t_land * 1.4)
			bow_deg = -18.5 * env - 4.0 * wobble
		elif t_land < 3.6:
			var settle_t := t_land - 1.8
			bow_deg = -4.5 * sin(settle_t * 5.0) * exp(-settle_t * 2.2)
		_berry_b_visual.rotation_degrees.z = bow_deg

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


func trigger_station_d_porters() -> void:
	if _session.porter_phase != GroveSession.PorterPhase.WORKING:
		return
	_session.set_porter_phase(GroveSession.PorterPhase.STRAIN_SLIP)
	_d_elapsed = 0.0
	_d_slip_cued = false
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
				if _captions != null and not _captions.is_caption_visible():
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
	var near_i := runner_pos.distance_to(STATION_I_BELL) <= 22.0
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


func _tick_station_jk_residents(delta: float, runner_pos: Vector3) -> void:
	_j_child_timer += delta
	var child: GroveCastActor = _actors.get(&"LocalChild")
	var carer: GroveCastActor = _actors.get(&"Carer")
	if _pocket_bud_l_node != null:
		_pocket_bud_l_node.visible = true
	if carer != null and carer.get_current_clip() != &"Kneel":
		carer.play_clip(&"Kneel", true)

	if child == null:
		return
	var dist_k := runner_pos.distance_to(STATION_K)
	if dist_k <= 5.8:
		child.face_toward(runner_pos, 4.0, delta)
		if child.get_current_clip() != &"DoublePat" and child.get_current_clip() != &"ReturnGreet":
			child.play_clip(&"DoublePat", true)
	else:
		var slot := int(fmod(_j_child_timer, 9.0) / 3.0)
		var desired_clip := &"Idle" if slot == 0 else (&"GlanceBack" if slot == 1 else &"Sit")
		if child.get_current_clip() != desired_clip:
			child.play_clip(desired_clip, true)


func _tick_station_n_breeze(delta: float, runner_pos: Vector3) -> void:
	_n_breeze_timer += delta
	var near_n := runner_pos.distance_to(STATION_N) <= 10.5
	if near_n:
		_d12_witnessed = true
	for idx in _n_breeze_targets.size():
		var target := _n_breeze_targets[idx]
		var amp := 4.5 if near_n else 1.8
		target.rotation_degrees.z = amp * sin(_n_breeze_timer * 1.4 - idx * 0.75)


func get_session() -> GroveSession:
	return _session


func get_actor(actor_name: StringName) -> GroveCastActor:
	return _actors.get(actor_name)


func get_caption_overlay() -> GroveCaptionOverlay:
	return _captions


func apply_session_snapshot(snap: Dictionary) -> void:
	if _session == null:
		return
	_session.apply_snapshot(snap)
	if _session.porter_phase >= GroveSession.PorterPhase.SETTLED:
		force_porters_settled_state(true)


func get_discovery_status() -> Dictionary:
	return {
		"D01_dew_tok_ready": _sfx_dew_a != null and _dew_drop_a != null,
		"D02_berry_b_revealed": _session.opening_reveal_completed,
		"D03_porters_settled": _session.porter_phase == GroveSession.PorterPhase.SETTLED and _session.berry_on_shelf,
		"D06_spider_cycles": _session.spider_cycle_count,
		"D07_bee_pollen_cycles": _session.bee_pollen_cycle_count,
		"D09_stained_palm_porter": _actors.has(&"CarrierA"),
		"D12_n_breeze_witnessed": _d12_witnessed,
		"square_phase": String(_session.square_phase),
		"bud_closed_for_cp5": _pocket_bud_l_node != null and _pocket_bud_l_node.visible,
	}


func trigger_station_h_cycle_for_test() -> void:
	_h_cycle_timer = 1.65


func trigger_station_i_cycle_for_test() -> void:
	_i_cycle_timer = 2.45
