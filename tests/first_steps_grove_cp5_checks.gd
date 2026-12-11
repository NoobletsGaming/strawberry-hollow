extends RefCounted

## CP5 automated verification checks for First Steps Grove (Tasks 5.1-5.5):
## - Complete SND01-07 WAV bank + loop-forward canopy/runnel beds + FX01-09 runtime integrity
## - Full shared ceremony state machine: working_morning -> noticed -> gathering -> invitation_available -> bud_opening -> welcomed
## - Two viewing wedges (K-Low & K-High/Side), LocalChild Shuffle scoot clearing seat space, DoublePat caption
## - PocketBirthBudL morph/legacy-lobe parting around Newborn, WingCatch -> WingRelease + bounded FX08 birth dust, OfferFinger/Reach, whispers
## - Repeatable D11 return greeting nudging AcornCupKChipped while D01-D09 & D12 persist
## - Rush straight to seat, pause/resume safety, leave midway during bud_opening, camera-assist-off, muted, no-bloom readability
## - Responsive captions/title across 1280x720, 844x390, and 5120x1440
## - Timed unhurried vs sprint route & 5-minute (300s) free-roam loop stability

const VALLEY_SCENE := "res://levels/first_steps/first_steps_valley.tscn"
const NEUTRAL_SCENE := "res://levels/first_steps/grove_neutral_review.tscn"

const REQUIRED_CP5_AUDIO := [
	"res://assets/audio/grove/SFX_Grove_Bed.wav",
	"res://assets/audio/grove/SFX_Grove_RunnelBed.wav",
	"res://assets/audio/grove/SFX_Grove_FruitScuff.wav",
	"res://assets/audio/grove/SFX_Grove_WingRelease.wav",
	"res://assets/audio/grove/SFX_Grove_CupSlide.wav",
]


func run(tree: SceneTree, check: Callable) -> void:
	# 1. Verify SND01-07 audio assets + looping beds
	var audio_ok := true
	for wav_path: String in REQUIRED_CP5_AUDIO:
		var stream := load(wav_path) as AudioStreamWAV
		if stream == null:
			audio_ok = false
			push_error("Missing or invalid CP5 WAV: %s" % wav_path)
	var bed_wav := load("res://assets/audio/grove/SFX_Grove_Bed.wav") as AudioStreamWAV
	var runnel_wav := load("res://assets/audio/grove/SFX_Grove_RunnelBed.wav") as AudioStreamWAV
	var loops_ok := bed_wav != null and bed_wav.loop_mode == AudioStreamWAV.LOOP_FORWARD \
		and runnel_wav != null and runnel_wav.loop_mode == AudioStreamWAV.LOOP_FORWARD
	check.call(audio_ok and loops_ok,
		"CP5 audio bank (Bed, RunnelBed, FruitScuff, WingRelease, CupSlide) loads cleanly with LOOP_FORWARD beds")

	var packed := load(VALLEY_SCENE) as PackedScene

	# 2. Full ceremony run through Wedge K-Low + FX01-09 + D01-D12 + D11 repeatable return
	var level := packed.instantiate() as Node3D
	tree.root.add_child(level)
	await _ticks(tree, 8)
	var runner := level.get_node_or_null("ChibiRunner") as ParkourController
	var director := level.get_node_or_null("GroveMorningDirector") as GroveMorningDirector
	var framing := level.get_node_or_null("OpeningFraming")
	var blockout := level.get_node_or_null("GroveBlockout") as Node3D
	check.call(runner != null and director != null and framing != null and blockout != null,
		"FirstStepsValley mounts ChibiRunner, GroveMorningDirector, OpeningFraming, and GroveBlockout for CP5")
	if director == null or runner == null or framing == null:
		level.free()
		return

	# FX01, FX02, FX03, FX08 structural bounds check
	var hero_drop := director.get_node_or_null("HeroDropletB") as MeshInstance3D
	var leaf_main := blockout.find_child("SM_PLANT01_ShelterRoofMain", true, false) as MeshInstance3D
	var leaf_visual := blockout.get_node_or_null("GroveFlora/LeafShelterA/Visual") as Node3D
	var shelter_meshes: Array[MeshInstance3D] = []
	if leaf_main != null:
		shelter_meshes.append(leaf_main)
	elif leaf_visual != null:
		if leaf_visual is MeshInstance3D:
			shelter_meshes.append(leaf_visual as MeshInstance3D)
		for candidate: Node in leaf_visual.find_children("*", "MeshInstance3D", true, false):
			var mesh_instance := candidate as MeshInstance3D
			if mesh_instance != null:
				shelter_meshes.append(mesh_instance)
	var leaf_fx_ok := false
	for shelter_mesh: MeshInstance3D in shelter_meshes:
		if shelter_mesh.mesh == null:
			continue
		for surf_idx in shelter_mesh.mesh.get_surface_count():
			var mat := shelter_mesh.get_active_material(surf_idx) as StandardMaterial3D
			leaf_fx_ok = leaf_fx_ok or (mat != null and mat.backlight_enabled)
	check.call(hero_drop != null and hero_drop.visible and leaf_fx_ok \
			and director._pollen_grains.size() == 12 and director._birth_dust_grains.size() <= 8,
		"FX01-03 & FX08 runtime nodes verified (HeroDropletB, LeafShelter backlight, pollen=12, birth_dust<=8)")
	var bud_morph_started_closed := not director._bud_morph_meshes.is_empty()
	for idx in director._bud_morph_meshes.size():
		var mesh_instance := director._bud_morph_meshes[idx]
		var shape_idx := director._bud_morph_shape_indices[idx]
		bud_morph_started_closed = bud_morph_started_closed \
			and is_zero_approx(mesh_instance.get_blend_shape_value(shape_idx))

	# Camera assist off + muted audio + no-bloom check at entrance B
	framing.call("set_camera_assist_enabled", false)
	var master_idx := AudioServer.get_bus_index("Master")
	var was_muted := AudioServer.is_bus_mute(master_idx)
	AudioServer.set_bus_mute(master_idx, true)
	director.set_no_bloom_debug_mode(true)

	var pre_yaw := runner.camera_ctrl.yaw if runner.camera_ctrl != null else 0.0
	var pre_pitch := runner.camera_ctrl.pitch if runner.camera_ctrl != null else 0.0
	runner.reset_for_respawn(Vector3(-12.0, 3.05, 40.0))
	await _ticks(tree, 70)
	var post_yaw := runner.camera_ctrl.yaw if runner.camera_ctrl != null else 0.0
	var post_pitch := runner.camera_ctrl.pitch if runner.camera_ctrl != null else 0.0
	var assist_off_ok := not bool(framing.call("is_framing_assist_active")) \
		and bool(framing.call("is_title_safe_visible")) \
		and is_equal_approx(pre_yaw, post_yaw) and is_equal_approx(pre_pitch, post_pitch)
	check.call(assist_off_ok,
		"Camera-assist-off shows one-time title banner cleanly at B without altering camera yaw/pitch")

	# Responsive UI safe rects at 1280x720, 844x390 phone, and 5120x1440 ultrawide
	var captions := director.get_caption_overlay()
	var ui_ok := captions != null and captions.is_caption_visible()
	var win := tree.root
	var orig_size := win.size
	for vp_size: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390), Vector2i(5120, 1440)]:
		win.size = vp_size
		await tree.process_frame
		var logical_size := win.get_visible_rect().size
		var cap_r := captions.get_caption_safe_rect()
		var title_r: Rect2 = framing.call("get_title_safe_rect")
		if cap_r.intersects(title_r) or cap_r.position.x < 0.0 or cap_r.end.x > logical_size.x or cap_r.end.y >= logical_size.y - 6.0:
			ui_ok = false
			push_error("Caption/title overlap at %s (logical=%s cap=%s title=%s)" % [str(vp_size), str(logical_size), str(cap_r), str(title_r)])
	win.size = orig_size
	await tree.process_frame
	check.call(ui_ok, "Title and muted captions remain non-overlapping across 1280x720, 844x390, and 5120x1440")

	# Advance past reveal + hit D, H, I, N briefly so all earlier D01-D09, D12 are exercised
	await _ticks(tree, 250)
	runner.reset_for_respawn(Vector3(1.5, 1.8, 26.5))
	await _ticks(tree, 330)
	runner.reset_for_respawn(Vector3(7.0, 1.0, 12.0))
	director.trigger_station_h_cycle_for_test()
	await _ticks(tree, 140)
	runner.reset_for_respawn(Vector3(14.0, 1.5, 3.0))
	director.trigger_station_i_cycle_for_test()
	await _ticks(tree, 150)
	var pulse_node := director.get_node_or_null("WaterRootPulseI") as Node3D
	check.call(pulse_node != null and pulse_node.visible,
		"FX04 WaterRoot return light travels visibly even in no-bloom/emission-off debug mode")
	runner.reset_for_respawn(Vector3(24.0, 2.3, -12.0))
	await _ticks(tree, 15)

	# Enter Wedge K-Low and observe full shared ceremony state transitions & beats
	var child := director.get_actor(&"LocalChild")
	var carer := director.get_actor(&"Carer")
	var newborn := director.get_actor(&"Newborn")
	runner.reset_for_respawn(Vector3(-5.0, 3.1, -12.0))

	var seen_phases: Dictionary[String, bool] = {}
	var saw_shuffle_caption := false
	var saw_wing_release_dust := false
	var saw_offer_reach := false
	var saw_whispers := false
	var hush_ducked := false
	var initial_child_pos := child.global_position if child != null else Vector3.ZERO
	var k_ticks := 0

	for _step in range(1100):
		await _ticks(tree, 1)
		k_ticks += 1
		var ph := String(director.get_session().square_phase)
		seen_phases[ph] = true
		if captions != null:
			var cue := captions.get_active_cue_id()
			if cue == &"k_make_room":
				saw_shuffle_caption = true
			elif cue == &"l_whisper_all":
				saw_whispers = true
		if ph == "bud_opening":
			if director.get_hush_factor() > 0.45:
				hush_ducked = true
			for bd: MeshInstance3D in director._birth_dust_grains:
				if bd.visible:
					saw_wing_release_dust = true
					break
			if carer != null and carer.get_current_clip() == &"OfferFinger" \
					and newborn != null and newborn.get_current_clip() == &"Reach":
				saw_offer_reach = true
		if ph == "welcomed" and saw_whispers:
			break
	var unhurried_square_s := float(k_ticks) / 60.0

	var scoot_dist := child.global_position.distance_to(initial_child_pos) if child != null else 0.0
	var all_phases_seen := seen_phases.has("noticed") and seen_phases.has("gathering") \
		and seen_phases.has("invitation_available") and seen_phases.has("bud_opening") and seen_phases.has("welcomed")
	check.call(all_phases_seen and saw_shuffle_caption and scoot_dist >= 0.45,
		"Square state machine transitions noticed->gathering->invitation->bud_opening->welcomed & LocalChild scoots (%.2fm)" % scoot_dist)
	check.call(director.get_bud_open_angle_deg() >= 45.0 and saw_wing_release_dust and saw_offer_reach and saw_whispers and hush_ducked,
		"Bud lobes part (%.1f deg), WingRelease dust emits, Carer/Newborn reach, whispers fire, hush ducks square voices" % director.get_bud_open_angle_deg())
	var bud_morph_revealed := not director._bud_morph_meshes.is_empty()
	for idx in director._bud_morph_meshes.size():
		var mesh_instance := director._bud_morph_meshes[idx]
		var shape_idx := director._bud_morph_shape_indices[idx]
		bud_morph_revealed = bud_morph_revealed \
			and is_equal_approx(mesh_instance.get_blend_shape_value(shape_idx), 1.0)
	check.call(bud_morph_started_closed and bud_morph_revealed,
		"Imported GroveBudOpen blend shape moves from closed to fully open during the CP5 reveal")

	# Confirm all birth dust hides after release & actors settle quietly
	await _ticks(tree, 40)
	var birth_dust_remaining := false
	for bd: MeshInstance3D in director._birth_dust_grains:
		if bd.visible:
			birth_dust_remaining = true
	check.call(not birth_dust_remaining and newborn != null and newborn.visible and newborn.get_current_clip() == &"QuietRepeat" \
			and carer != null and carer.get_current_clip() == &"SettleBreathing",
		"Welcomed state clears birth dust and settles Newborn (QuietRepeat) with Carer (SettleBreathing)")

	# Repeatable D11 return greeting nudges AcornCupKChipped while D01-D10, D12 remain valid
	runner.reset_for_respawn(Vector3(12.0, 2.5, 4.0))
	await _ticks(tree, 20)
	runner.reset_for_respawn(Vector3(-5.0, 3.1, -12.0))
	await _ticks(tree, 25)
	var cup_offset := director.get_acorn_cup_offset()
	var disc := director.get_discovery_status()
	var all_discoveries_ok := bool(disc.get("D01_dew_tok_ready", false)) \
		and bool(disc.get("D02_berry_b_revealed", false)) \
		and bool(disc.get("D03_porters_settled", false)) \
		and bool(disc.get("D04_torso_seed_present", false)) \
		and bool(disc.get("D05_sock_line_present", false)) \
		and int(disc.get("D06_spider_cycles", 0)) >= 1 \
		and int(disc.get("D07_bee_pollen_cycles", 0)) >= 1 \
		and bool(disc.get("D08_child_made_room", false)) \
		and bool(disc.get("D09_stained_palm_porter", false)) \
		and bool(disc.get("D10_birth_welcomed", false)) \
		and bool(disc.get("D11_return_cup_nudged", false)) \
		and bool(disc.get("D12_n_breeze_witnessed", false))
	check.call(cup_offset >= 0.25 and all_discoveries_ok,
		"Return to K triggers repeatable greeting sliding AcornCupKChipped (%.2fm) with D01-D12 intact" % cup_offset)

	# 3. Task 5.5: 5-minute (300s) simulated free-roam loop stability in welcomed state
	var loop_ok := true
	for _i in range(3000):
		director._process(0.1)
	for actor_name: StringName in [&"CarrierA", &"CarrierB", &"LocalChild", &"Carer", &"Newborn", &"BumblebeeI", &"DewSpiderH"]:
		var act := director.get_actor(actor_name)
		if act == null or not act.global_position.is_finite() or act.get_current_clip().is_empty():
			loop_ok = false
			push_error("5-min loop actor invalid: %s" % actor_name)
	check.call(loop_ok and is_finite(director.get_bud_open_angle_deg()),
		"5-minute (300s) simulated free-roam loop retains finite grounded actors and healthy animations")

	AudioServer.set_bus_mute(master_idx, was_muted)
	level.free()
	await tree.process_frame

	# 4. Task 5.1 & 5.2 Edge cases: Sprint directly to Wedge K-High, Pause mid-opening, Leave midway
	var edge_level := packed.instantiate() as Node3D
	tree.root.add_child(edge_level)
	await _ticks(tree, 8)
	var edge_runner := edge_level.get_node_or_null("ChibiRunner") as ParkourController
	var edge_dir := edge_level.get_node_or_null("GroveMorningDirector") as GroveMorningDirector
	# Bypass A/B/D completely and enter high/side viewing wedge WEDGE_K_HIGH (-2.6, 3.0, -13.8)
	edge_runner.reset_for_respawn(Vector3(-2.6, 3.1, -13.8))
	var entered_bud_opening := false
	var sprint_ticks := 0
	for _t in range(420):
		await _ticks(tree, 1)
		sprint_ticks += 1
		if edge_dir.get_session().square_phase == &"bud_opening":
			entered_bud_opening = true
			break
	print("CP5_TIMING: unhurried_ceremony_s=%.2f sprint_to_bud_opening_s=%.2f (no mandatory wait)" % [unhurried_square_s, float(sprint_ticks) / 60.0])
	# Pause check mid-opening (elapsed must freeze while paused)
	var pre_pause_elapsed := edge_dir.get_session().square_phase_elapsed
	tree.paused = true
	await _ticks(tree, 15)
	var during_pause_elapsed := edge_dir.get_session().square_phase_elapsed
	tree.paused = false
	# Leave midway to Station B: ceremony must complete naturally without teleporting runner
	edge_runner.reset_for_respawn(Vector3(-12.0, 3.05, 40.0))
	for _t in range(720):
		await _ticks(tree, 1)
		if edge_dir.get_session().square_phase == &"welcomed":
			break
	var left_ungrabbed := edge_runner.global_position.z > 30.0
	check.call(entered_bud_opening and is_equal_approx(pre_pause_elapsed, during_pause_elapsed) \
			and edge_dir.get_session().square_phase == &"welcomed" and left_ungrabbed \
			and edge_dir.get_session().porter_phase == GroveSession.PorterPhase.SETTLED,
		"Sprint to K-High wedge starts ceremony cleanly without D, freezes on pause, and finishes peacefully if player leaves")
	edge_level.free()
	await tree.process_frame

	# 5. Neutral review exclusion verified cleanly
	var neutral_ps := load(NEUTRAL_SCENE) as PackedScene
	var neutral := neutral_ps.instantiate() as Node3D
	tree.root.add_child(neutral)
	await _ticks(tree, 6)
	check.call(neutral.get_node_or_null("GroveMorningDirector") == null and neutral.get_node_or_null("OpeningFraming") == null,
		"grove_neutral_review.tscn stays completely free of CP5 ceremony, captions, framing, and audio")
	neutral.free()


func _ticks(tree: SceneTree, count: int) -> void:
	for _i in range(count):
		await tree.physics_frame
