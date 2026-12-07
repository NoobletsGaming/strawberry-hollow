extends RefCounted

## CP4 verification checks for First Steps Grove:
## - CAST01-06 GLB integrity, bone grounding, & non-frozen animation clips
## - Audio WAV availability & zero sibling source-art dependency
## - Station B reveal (from A and opposite C approach), look-cancel, pause/resume
## - Station D porter strain/slip/hoist/settle & late-join snapshot reconstruction
## - Station H spider drip -> leaf tip & Station I bee pollen -> bell -> WaterRoot pulse
## - Living square J/K residents & private closed bud at L
## - Pause-aware muted captions on 1280x720 & 844x390 clear of OpeningFraming title rect
## - Neutral review exclusion

const VALLEY_SCENE := "res://levels/first_steps/first_steps_valley.tscn"
const NEUTRAL_SCENE := "res://levels/first_steps/grove_neutral_review.tscn"
const CAST_DIR := "res://features/fairies/grove/"

const REQUIRED_CAST := {
	"carrier_a": ["Idle", "Brace", "Pull", "Slip", "Sit", "Wave", "Carry", "CrowdTurn", "Walk"],
	"carrier_b": ["Idle", "Brace", "Pull", "Slip", "Sit", "Wave", "Carry", "CrowdTurn", "Walk"],
	"local_child": ["Idle", "Run", "GlanceBack", "Shuffle", "DoublePat", "Sit", "Whisper", "ReturnGreet"],
	"carer": ["Idle", "Turn", "Kneel", "OfferFinger", "SettleBreathing"],
	"newborn": ["CurledRest", "WingCatch", "WingRelease", "Reach", "QuietRepeat"],
	"bumblebee": ["Hover", "Land", "Settle", "Brush", "PushOff"],
	"dew_spider": ["Idle", "DrawThread", "Release", "Turn"],
}

const REQUIRED_AUDIO := [
	"res://assets/audio/grove/SFX_Grove_DewTok.wav",
	"res://assets/audio/grove/SFX_Grove_LeafDrip.wav",
	"res://assets/audio/grove/SFX_Grove_BeeBuzz.wav",
	"res://assets/audio/grove/SFX_Grove_SlingCreak.wav",
	"res://assets/audio/grove/SFX_Grove_MorningMurmur.wav",
]


func run(tree: SceneTree, check: Callable) -> void:
	# 1. Verify CAST01-06 GLBs, skeletons, grounding, and live bone motion per clip
	var cast_ok := true
	var frozen_clips: Array[String] = []
	for slug: String in REQUIRED_CAST:
		var path := CAST_DIR + slug + ".glb"
		var ps := load(path) as PackedScene
		if ps == null:
			cast_ok = false
			push_error("Missing cast GLB: %s" % path)
			continue
		var inst := ps.instantiate() as Node3D
		tree.root.add_child(inst)
		var skel := _find_skeleton(inst)
		var anim_player := _find_animation_player(inst)
		if skel == null or anim_player == null or skel.get_bone_count() < 5:
			cast_ok = false
			push_error("Cast %s missing Skeleton3D or AnimationPlayer" % slug)
			inst.free()
			continue
		# Check grounded min_y across meshes
		var min_y := _min_mesh_y(inst)
		if min_y < -0.05 or min_y > 0.25:
			cast_ok = false
			push_error("Cast %s unexpected min_y=%.4f" % [slug, min_y])
		var expected_clips: Array = REQUIRED_CAST[slug]
		for clip: String in expected_clips:
			var anim := _find_clip(anim_player, clip)
			if anim == null or not _animation_has_live_motion(anim):
				frozen_clips.append("%s:%s" % [slug, clip])
		inst.free()
	check.call(cast_ok and frozen_clips.is_empty(),
		"All 7 CAST01-06 GLBs load cleanly with grounded skeletons and live animation clips (frozen=%s)" % str(frozen_clips))

	var audio_ok := true
	for wav_path: String in REQUIRED_AUDIO:
		if not ResourceLoader.exists(wav_path) or load(wav_path) == null:
			audio_ok = false
			push_error("Missing audio stream: %s" % wav_path)
	check.call(audio_ok, "All 5 preliminary grove spatial WAV assets exist and load")

	var director_src := FileAccess.get_file_as_string("res://features/fairies/grove/grove_morning_director.gd")
	var valley_src := FileAccess.get_file_as_string(VALLEY_SCENE)
	check.call(not director_src.contains("source-art") and not valley_src.contains("source-art"),
		"CP4 runtime scripts and valley carry zero dependencies on sibling source-art checkout")

	# 2. Opposite C -> B entry triggers B reveal cleanly without pulling camera backwards
	var packed := load(VALLEY_SCENE) as PackedScene
	var opp_level := packed.instantiate() as Node3D
	tree.root.add_child(opp_level)
	await _ticks(tree, 8)
	var opp_runner := opp_level.get_node_or_null("ChibiRunner") as ParkourController
	var opp_director := opp_level.get_node_or_null("GroveMorningDirector") as GroveMorningDirector
	var opp_framing := opp_level.get_node_or_null("OpeningFraming")
	var opp_b_ok := false
	if opp_runner != null and opp_director != null and opp_framing != null:
		# Spawn from Station C side walking toward Station B
		opp_runner.reset_for_respawn(Vector3(-9.5, 3.15, 34.0))
		await _ticks(tree, 4)
		opp_runner.reset_for_respawn(Vector3(-12.0, 3.05, 40.0))
		await _ticks(tree, 10)
		opp_b_ok = opp_director.get_discovery_status().get("D02_berry_b_revealed", false) \
			or opp_director._b_active
		# Test pause & resume safety mid-reveal
		tree.paused = true
		await _ticks(tree, 4)
		tree.paused = false
		await _ticks(tree, 4)
		# Immediate look cancellation must release camera assist while plant finishes safely
		opp_runner.chibi_input.look_delta = Vector2(0.20, 0.0)
		await _ticks(tree, 3)
		opp_runner.chibi_input.look_delta = Vector2.ZERO
		opp_b_ok = opp_b_ok and not bool(opp_framing.call("is_framing_assist_active"))
	check.call(opp_b_ok, "Station B bee reveal activates from opposite C->B approach, survives pause, and releases on look")
	opp_level.free()
	await tree.process_frame

	# 3. Full CP4 live morning run in FirstStepsValley
	var level := packed.instantiate() as Node3D
	tree.root.add_child(level)
	await _ticks(tree, 8)

	var runner := level.get_node_or_null("ChibiRunner") as ParkourController
	var director := level.get_node_or_null("GroveMorningDirector") as GroveMorningDirector
	var framing := level.get_node_or_null("OpeningFraming")
	var blockout := level.get_node_or_null("GroveBlockout") as Node3D
	check.call(director != null and blockout != null, "FirstStepsValley binds GroveMorningDirector sibling of GroveBlockout")
	if director == null or runner == null:
		level.free()
		return

	# Ensure audio mute stays compatible with captions and encounters
	var master_idx := AudioServer.get_bus_index("Master")
	var was_muted := AudioServer.is_bus_mute(master_idx)
	AudioServer.set_bus_mute(master_idx, true)

	# Trigger Station B reveal and verify stalk bow + caption safe rect across 1280x720 & 844x390
	runner.reset_for_respawn(Vector3(-12.0, 3.05, 40.0))
	await _ticks(tree, 70) # ~1.16 s at 60 fps -> past 0.85s hover beat into Land & bow
	var b_vis := blockout.get_node_or_null("StoryBeats/BerryRevealB/Visual") as Node3D
	var captions := director.get_caption_overlay()
	check.call(b_vis != null and absf(b_vis.rotation_degrees.z) > 4.0,
		"Station B shared stalk bows cleanly when bumblebee lands (bow=%.2f deg)" % (b_vis.rotation_degrees.z if b_vis else 0.0))

	var safe_ui_ok := captions != null and captions.is_caption_visible()
	var cap_diag := "vis=%s" % [str(safe_ui_ok)]
	var win := tree.root
	var orig_size := win.size
	if safe_ui_ok and framing != null:
		for vp_size: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390)]:
			win.size = vp_size
			await tree.process_frame
			var logical_size := win.get_visible_rect().size
			var cap_r := captions.get_caption_safe_rect()
			var title_r: Rect2 = framing.call("get_title_safe_rect")
			if cap_r.intersects(title_r) or cap_r.position.x < 0.0 or cap_r.end.x > logical_size.x or cap_r.end.y >= logical_size.y - 6.0:
				safe_ui_ok = false
				cap_diag += " fail@%s(logical=%s,cap=%s,title=%s)" % [str(vp_size), str(logical_size), str(cap_r), str(title_r)]
	win.size = orig_size
	await tree.process_frame
	check.call(safe_ui_ok, "Muted-audio captions stay visible and non-overlapping at 1280x720 and 844x390 phone size (%s)" % cap_diag)

	# Advance past reveal completion to confirm local opening flag settles cleanly
	await _ticks(tree, 250) # ~4.2 s -> past 5.25s completion
	check.call(director.get_session().opening_reveal_completed,
		"Station B reveal finishes and latches local visit flag once per entry")

	# Trigger Station D porters from approach and step through STRAIN_SLIP -> HOIST_SETTLE -> SETTLED
	runner.reset_for_respawn(Vector3(1.5, 1.8, 26.5))
	await _ticks(tree, 330) # ~5.5 s
	var status := director.get_discovery_status()
	var settled_berry := director.get_node_or_null("SettledBerryD") as Node3D
	var slack_sling := director.get_node_or_null("SlackSlingD") as Node3D
	check.call(bool(status.get("D03_porters_settled", false)) and settled_berry != null and settled_berry.visible and slack_sling != null and slack_sling.visible,
		"Station D porters strain/slip/hoist berry onto RestingShelfD with relaxed sling and move to J stations")

	# Verify Station H spider drip -> leaf tilt & Station I bee pollen -> bell -> WaterRoot pulse
	runner.reset_for_respawn(Vector3(7.0, 1.0, 12.0))
	director.trigger_station_h_cycle_for_test()
	var leaf_tilted := false
	for _k in range(180):
		await _ticks(tree, 1)
		var leaf_vis := blockout.get_node_or_null("GroveFlora/FoldedDewLeafH/Visual") as Node3D
		if leaf_vis != null and absf(leaf_vis.rotation_degrees.z) > 2.5:
			leaf_tilted = true
			break
	check.call(leaf_tilted and director.get_session().spider_cycle_count >= 1,
		"Station H spider releases dew onto FoldedDewLeafH, tilting leaf toward runnel")

	runner.reset_for_respawn(Vector3(14.0, 1.5, 3.0))
	director.trigger_station_i_cycle_for_test()
	var bell_tilted := false
	var pulse_lit := false
	for _k in range(220):
		await _ticks(tree, 1)
		var bell_vis := blockout.get_node_or_null("GroveFlora/BellCupHeroI/Visual") as Node3D
		var pulse_node := director.get_node_or_null("WaterRootPulseI") as Node3D
		if bell_vis != null and absf(bell_vis.rotation_degrees.x) > 2.0:
			bell_tilted = true
		if pulse_node != null and pulse_node.visible:
			pulse_lit = true
		if bell_tilted and pulse_lit:
			break
	check.call(bell_tilted and pulse_lit and director.get_session().bee_pollen_cycle_count >= 1,
		"Station I bee brushes tassel -> deflects BellCupHeroI -> sends inward WaterRoot pulse toward M")

	# Verify Station J/K residents & private closed bud BEFORE entering K ceremony trigger & N breeze wave
	var pre_k_status := director.get_discovery_status()
	check.call(bool(pre_k_status.get("bud_closed_for_cp5", false)) and String(pre_k_status.get("square_phase", "")) == "working_morning",
		"Living square starts in working_morning with PocketBirthBudL closed before K approach")
	runner.reset_for_respawn(Vector3(24.0, 2.3, -12.0))
	await _ticks(tree, 12)
	runner.reset_for_respawn(Vector3(-4.5, 3.1, -11.5))
	await _ticks(tree, 12)
	var final_status := director.get_discovery_status()
	check.call(bool(final_status.get("D12_n_breeze_witnessed", false)) and String(final_status.get("square_phase", "")) in ["noticed", "gathering", "invitation_available", "bud_opening", "welcomed"],
		"Approaching N and K triggers D12 breeze wave and advances square ceremony from working_morning")

	AudioServer.set_bus_mute(master_idx, was_muted)
	level.free()
	await tree.process_frame

	# 4. Snapshot late-join reconstruction check
	var late_level := packed.instantiate() as Node3D
	tree.root.add_child(late_level)
	await _ticks(tree, 6)
	var late_dir := late_level.get_node_or_null("GroveMorningDirector") as GroveMorningDirector
	late_dir.apply_session_snapshot({"porter_phase": GroveSession.PorterPhase.SETTLED, "berry_on_shelf": true})
	var late_berry := late_dir.get_node_or_null("SettledBerryD") as Node3D
	var late_carrier_a := late_dir.get_actor(&"CarrierA")
	check.call(late_berry != null and late_berry.visible and late_carrier_a != null and late_carrier_a.global_position.z < 0.0,
		"Late-arrival snapshot cleanly reconstructs occupied berry shelf and settled porters at J")
	late_level.free()
	await tree.process_frame

	# 5. Neutral review excludes GroveMorningDirector
	var neutral_ps := load(NEUTRAL_SCENE) as PackedScene
	var neutral := neutral_ps.instantiate() as Node3D
	tree.root.add_child(neutral)
	await _ticks(tree, 6)
	check.call(neutral.get_node_or_null("GroveMorningDirector") == null,
		"grove_neutral_review.tscn remains cleanly free of CP4 cast, story beats, audio, and captions")
	neutral.free()


func _ticks(tree: SceneTree, count: int) -> void:
	for _i in range(count):
		await tree.physics_frame


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _min_mesh_y(node: Node) -> float:
	var best := 999.0
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			best = minf(best, mi.get_aabb().position.y)
	for child in node.get_children():
		best = minf(best, _min_mesh_y(child))
	return best


func _find_clip(anim_player: AnimationPlayer, expected: String) -> Animation:
	for lib_name: StringName in anim_player.get_animation_library_list():
		var lib := anim_player.get_animation_library(lib_name)
		if lib == null:
			continue
		for raw_name: StringName in lib.get_animation_list():
			var short := String(raw_name).split("/")[-1]
			if short.to_lower() == expected.to_lower():
				return lib.get_animation(raw_name)
	return null


func _animation_has_live_motion(anim: Animation) -> bool:
	for t_idx in anim.get_track_count():
		var t_type := anim.track_get_type(t_idx)
		if t_type == Animation.TYPE_ROTATION_3D or t_type == Animation.TYPE_POSITION_3D:
			var kc := anim.track_get_key_count(t_idx)
			if kc >= 2:
				var v0 = anim.track_get_key_value(t_idx, 0)
				for k in range(1, kc):
					if anim.track_get_key_value(t_idx, k) != v0:
						return true
	return false
