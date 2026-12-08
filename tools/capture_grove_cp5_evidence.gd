extends SceneTree

## Renders private Metal 4.0 Forward Mobile visual evidence and performance profile
## for Checkpoint 5 (Tasks 5.1-5.6) into res://docs/planning/first-steps/evidence/cp5/.
## Never run in headless mode (requires --rendering-method mobile and window capture).

const VALLEY_SCENE := "res://levels/first_steps/first_steps_valley.tscn"
const NEUTRAL_SCENE := "res://levels/first_steps/grove_neutral_review.tscn"
const OUT_DIR := "res://docs/planning/first-steps/evidence/cp5/"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(1280, 720)
	await _frames(4)

	var valley_ps := load(VALLEY_SCENE) as PackedScene
	var level := valley_ps.instantiate() as Node3D
	root.add_child(level)
	await _frames(10)

	var runner := level.get_node_or_null("ChibiRunner") as ParkourController
	var director := level.get_node_or_null("GroveMorningDirector") as GroveMorningDirector
	var framing := level.get_node_or_null("OpeningFraming")
	if runner == null or director == null or framing == null:
		printerr("Missing core grove nodes for CP5 capture.")
		quit(1)
		return

	# Ensure audio muted & camera assist disabled for shot 01
	var master_idx := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(master_idx, true)
	framing.call("set_camera_assist_enabled", false)

	# 1. Shot 01: Opening at B with camera assist off + muted caption + HeroDropletB + LeafShelterA behind
	runner.reset_for_respawn(Vector3(-12.0, 3.05, 40.0))
	if runner.camera_ctrl != null:
		runner.camera_ctrl.yaw = -0.52
		runner.camera_ctrl.pitch = -0.10
		runner.camera_ctrl.reset_after_teleport()
	await _sim_seconds(1.1)
	await _save_shot("01_opening_assist_off_1280x720.png")

	# Profile entrance B
	var perf_b := await _profile_window(90)
	print("CP5_PERF_ENTRANCE_B: ", perf_b)

	# Advance cleanly to settled D/J and move to Wedge K-Low
	await _sim_seconds(4.2)
	director.force_porters_settled_state(true)
	runner.reset_for_respawn(Vector3(-5.0, 3.1, -12.0))
	if runner.camera_ctrl != null:
		runner.camera_ctrl.yaw = -1.32
		runner.camera_ctrl.pitch = -0.14
		runner.camera_ctrl.reset_after_teleport()

	# Step until invitation_available so LocalChild is scooted & patting moss seat
	for _i in range(400):
		await physics_frame
		if director.get_session().square_phase == &"invitation_available" and director.get_session().square_phase_elapsed >= 0.7:
			break
	await _frames(4)
	await _save_shot("02_invitation_scoot_k_1280x720.png")

	# Profile living square J/K
	var perf_k := await _profile_window(90)
	print("CP5_PERF_LIVING_SQUARE_JK: ", perf_k)

	# 3. Shot 03: bud_opening at WingRelease + FX08 birth dust (unobstructed side-angle framing L)
	runner.reset_for_respawn(Vector3(-0.3, 3.1, -10.6))
	for _i in range(600):
		await physics_frame
		if director.get_session().square_phase == &"bud_opening" and director.get_session().square_phase_elapsed >= 4.75:
			break
	if runner.camera_ctrl != null:
		runner.camera_ctrl.yaw = -0.35
		runner.camera_ctrl.pitch = -0.14
		runner.camera_ctrl.reset_after_teleport()
	await _frames(3)
	await _save_shot("03_bud_opening_wing_release_1280x720.png")

	# Profile active ceremony bud_opening at K/L
	var perf_bud := await _profile_window(60)
	print("CP5_PERF_BUD_OPENING_KL: ", perf_bud)

	# 4. Shot 04: OfferFinger / Reach + whisper caption ("All of them.")
	for _i in range(600):
		await physics_frame
		if director.get_session().square_phase == &"bud_opening" and director.get_session().square_phase_elapsed >= 10.1:
			break
	if runner.camera_ctrl != null:
		runner.camera_ctrl.yaw = -0.35
		runner.camera_ctrl.pitch = -0.14
		runner.camera_ctrl.reset_after_teleport()
	await _frames(3)
	await _save_shot("04_newborn_reach_whisper_1280x720.png")

	# 5. Shot 05: No-bloom / emission-off readability check along WaterRoot corridor
	director.set_no_bloom_debug_mode(true)
	runner.reset_for_respawn(Vector3(10.5, 2.2, -3.5))
	director.trigger_station_i_cycle_for_test()
	if runner.camera_ctrl != null:
		runner.camera_ctrl.yaw = -2.85
		runner.camera_ctrl.pitch = -0.22
		runner.camera_ctrl.reset_after_teleport()
	await _sim_seconds(2.3)
	await _save_shot("05_no_bloom_emission_off_1280x720.png")
	director.set_no_bloom_debug_mode(false)

	# 6. Shot 06: Paused + muted phone 844x390 landscape safe area check
	root.size = Vector2i(844, 390)
	director.get_caption_overlay().show_caption("“Here. You can see from here.”", 4.0, &"phone_safe_test")
	paused = true
	await _frames(4)
	await _save_shot("06_paused_muted_phone_844x390.png")
	paused = false
	root.size = Vector2i(1280, 720)
	await _frames(4)

	# 7. Shot 07: Welcomed + return greeting + AcornCupKChipped nudged aside (D10 & D11)
	for _i in range(600):
		await physics_frame
		if director.get_session().square_phase == &"welcomed":
			break
	runner.reset_for_respawn(Vector3(12.0, 2.5, 4.0))
	await _frames(15)
	runner.reset_for_respawn(Vector3(-4.0, 3.1, -10.5))
	if runner.camera_ctrl != null:
		runner.camera_ctrl.yaw = 1.05
		runner.camera_ctrl.pitch = -0.22
		runner.camera_ctrl.reset_after_teleport()
	await _frames(20)
	await _save_shot("07_return_greeting_cup_nudged_1280x720.png")

	AudioServer.set_bus_mute(master_idx, false)
	level.free()
	await process_frame

	# 8. Shot 08: Clean neutral review scene
	var neutral_ps := load(NEUTRAL_SCENE) as PackedScene
	var neutral := neutral_ps.instantiate() as Node3D
	root.add_child(neutral)
	await _frames(10)
	await _save_shot("08_neutral_review_clean_1280x720.png")
	neutral.free()

	print("CP5_EVIDENCE_COMPLETE")
	quit(0)


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _sim_seconds(secs: float) -> void:
	var ticks := int(ceilf(secs * 60.0))
	for _i in range(ticks):
		await physics_frame


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var err := img.save_png(OUT_DIR + filename)
	if err != OK:
		printerr("Failed to save screenshot ", filename, " err=", err)
	else:
		print("Captured ", filename, " size=", img.get_size())


func _profile_window(sample_frames: int) -> Dictionary:
	var times: Array[float] = []
	var last_usec := Time.get_ticks_usec()
	for _i in range(sample_frames):
		await process_frame
		var now_usec := Time.get_ticks_usec()
		times.append(float(now_usec - last_usec) / 1000.0)
		last_usec = now_usec
	times.sort()
	var median_ms := times[times.size() / 2]
	var p95_ms := times[mini(times.size() - 1, int(float(times.size()) * 0.95))]
	var rid := root.get_viewport_rid()
	return {
		"adapter": RenderingServer.get_video_adapter_name(),
		"median_ms": snappedf(median_ms, 0.001),
		"p95_ms": snappedf(p95_ms, 0.001),
		"draws": RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"prims": RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
	}
