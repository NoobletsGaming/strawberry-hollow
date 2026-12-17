extends "res://tests/sandboxed_test.gd"

## Comprehensive verification for ParkourStationInteractor trampoline support:
## 1. Bare ShCharacter3D + ParkourStationInteractor + ParkourTrampoline (pose_receiver == null)
##    - 3-stage pumping + Tier 3 cap (growing peaks, holds, mat depth, jump_anticipation)
##    - Mid-compression Jump release cancel
##    - Midair Jump release cancel + absorb on landing
##    - Passive unpowered drop + absorb on second landing + mid-compression Jump promotion
##    - Full offer rejection matrix
##    - Roll-buffered fall, removal during compression, reset during compression & midair,
##      interruption, and registered offer consumer
## 2. Full rooftop_gym_new_chibi.tscn integration (with and without ShPoseReceiver)

const BARE_CHARACTER_SCENE := preload("res://addons/sh_character/sh_character_3d.tscn")
const TRAMPOLINE_SCENE := preload("res://features/stations/trampoline/parkour_trampoline.tscn")
const NEW_CHIBI_GYM_SCENE := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
const InteractorScript := preload("res://features/stations/core/chibi_station_interactor.gd")


class MockTrampolineCapability extends ParkourStationTrampolineSupport:
	var bounce_count: int = 0
	var accept_contacts: bool = true
	var last_compression_depth: float = 0.0
	var base_velocity: float = 9.0
	var depth_updates: int = 0

	func get_station_mode() -> ParkourStationOffer.Mode:
		return ParkourStationOffer.Mode.TRAMPOLINE

	func accepts_contact(contact: ParkourStationContact) -> bool:
		return accept_contacts and super.accepts_contact(contact)

	func set_compression_depth(depth: float) -> void:
		last_compression_depth = depth
		depth_updates += 1

	func get_base_bounce_velocity() -> float:
		return base_velocity

	func on_bounce_accepted() -> void:
		bounce_count += 1


class MockUnsupportedModeCapability extends ParkourStationCapability:
	func get_station_mode() -> ParkourStationOffer.Mode:
		return 99 as ParkourStationOffer.Mode


var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _run_bare_character_suite()
	await _run_rooftop_gym_suite()
	print("=== CHIBI STATION TRAMPOLINE: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _run_bare_character_suite() -> void:
	var fixture := Node3D.new()
	fixture.name = "BareTrampolineFixture"
	root.add_child(fixture)
	current_scene = fixture

	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	floor_body.collision_layer = 1
	var floor_col := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(24.0, 1.0, 24.0)
	floor_col.shape = floor_box
	floor_col.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_col)
	fixture.add_child(floor_body)

	var trampoline := TRAMPOLINE_SCENE.instantiate() as ParkourTrampoline
	trampoline.name = "Trampoline_Test"
	trampoline.position = Vector3.ZERO
	fixture.add_child(trampoline)

	var character := BARE_CHARACTER_SCENE.instantiate() as ShCharacter3D
	character.name = "BareChibi"
	character.collision_layer = 2
	character.collision_mask = 1
	character.position = Vector3(4.0, 0.1, 0.0)
	fixture.add_child(character)

	var interactor := InteractorScript.new()
	interactor.name = "StationInteractor"
	character.add_child(interactor)

	await _ticks(2)

	_check(interactor.character == character, "Interactor binds parent bare ShCharacter3D automatically")
	_check(interactor.get_pose_receiver() == null, "Bare ShCharacter3D has no ShPoseReceiver (null)")
	_check(not interactor.has_active_station()
		and interactor.get_active_mode() == InteractorScript.NO_ACTIVE_MODE
		and interactor.trampoline_phase == InteractorScript.TrampolinePhase.NONE,
		"Interactor starts idle with no active station")

	_test_visible_pad_at_compression(trampoline)
	await _test_bare_three_stage_pumping(character, interactor, trampoline)
	await _test_bare_mid_compression_cancel(character, interactor, trampoline)
	await _test_bare_midair_cancel(character, interactor, trampoline)
	await _test_bare_passive_drop_and_absorb(character, interactor, trampoline)
	await _test_bare_passive_promotion_to_tier1(character, interactor, trampoline)
	await _test_bare_rejection_matrix(fixture, character, interactor, trampoline)
	await _test_bare_roll_buffered_fall(character, interactor, trampoline)
	await _test_bare_removal_during_compression(fixture, character, interactor)
	await _test_bare_reset_during_compression_and_midair(character, interactor, trampoline)
	await _test_bare_interruption(fixture, character, interactor, trampoline)
	await _test_bare_registered_offer_consumer(fixture, character, interactor)
	await _test_inspector_trampoline_landing(fixture, character, interactor)
	await _test_generic_trampoline_actor_isolation(fixture)

	fixture.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _test_visible_pad_at_compression(trampoline: ParkourTrampoline) -> void:
	# Test the rendered triangles, including the frame, from above the actual pad.
	# A solid frame can hide a depressed pad even when its collision is correct.
	var pad := trampoline.get("_pad_mesh") as MeshInstance3D
	if pad == null or not pad.mesh is CylinderMesh:
		_check(false, "Trampoline exposes a visible cylindrical pad")
		return
	var pad_mesh := pad.mesh as CylinderMesh
	var visible_meshes: Array[MeshInstance3D] = []
	for node in trampoline.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance.mesh != null and instance.is_visible_in_tree():
			visible_meshes.append(instance)
	for depth: float in [0.0, 0.13, 0.26, 0.0]:
		trampoline.set_compression_depth(depth)
		var samples := 0
		var obstructed := 0
		for radius_fraction: float in [0.12, 0.45, 0.75, 0.97]:
			for sector in 16:
				var angle := TAU * (float(sector) + 0.31) / 16.0
				var radius := pad_mesh.top_radius * radius_fraction
				var point := pad.to_global(Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))
				var nearest := _top_visible_mesh(visible_meshes, point)
				samples += 1
				if nearest != pad:
					obstructed += 1
		_check(obstructed == 0, "Visible pad is unobstructed at %.2fm compression (%d/%d blocked)"
			% [depth, obstructed, samples])
		if is_equal_approx(depth, 0.26):
			var visible_rim := 0
			for sector in 16:
				var angle := TAU * (float(sector) + 0.31) / 16.0
				var point := trampoline.to_global(Vector3(cos(angle) * 1.15, 0.0, sin(angle) * 1.15))
				var nearest := _top_visible_mesh(visible_meshes, point)
				if nearest != null and nearest != pad:
					visible_rim += 1
			_check(visible_rim == 16, "Frame remains visible around the compressed pad (%d/16)" % visible_rim)


func _top_visible_mesh(meshes: Array[MeshInstance3D], point: Vector3) -> MeshInstance3D:
	var start := point + Vector3.UP * 2.0
	var end := point - Vector3.UP * 2.0
	var best_height := -INF
	var best: MeshInstance3D = null
	for instance in meshes:
		var local_start := instance.to_local(start)
		var local_end := instance.to_local(end)
		var faces := instance.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var hit: Variant = Geometry3D.segment_intersects_triangle(
				local_start, local_end, faces[i], faces[i + 1], faces[i + 2])
			if hit == null:
				continue
			var world_hit := instance.to_global(hit as Vector3)
			if world_hit.y > best_height:
				best_height = world_hit.y
				best = instance
	return best


func _test_bare_three_stage_pumping(
	character: ShCharacter3D,
	interactor: InteractorScript,
	trampoline: ParkourTrampoline
) -> void:
	var events := _attach_event_log(interactor, trampoline)
	_reset_bare(character, trampoline.global_position + Vector3.UP * 2.35)
	await _ticks(1)
	events.clear()

	character.set_intent(Vector3.ZERO, true)
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var cycles: Array[Dictionary] = []
	var current: Dictionary = {}
	var active_cycle := false

	for _tick in 720:
		await _ticks(1)
		if not active_cycle and interactor.trampoline_phase == InteractorScript.TrampolinePhase.COMPRESSING:
			active_cycle = true
			current = {
				"tier": interactor.trampoline_pump_tier,
				"duration": interactor.trampoline_compression_duration,
				"hold_seconds": 0.0,
				"max_depth": 0.0,
				"max_prep": 0.0,
				"peak_y": character.global_position.y,
				"saw_compress_mode": false,
				"saw_airborne": false,
			}
		if active_cycle:
			if interactor.trampoline_phase == InteractorScript.TrampolinePhase.COMPRESSING:
				current.hold_seconds = float(current.hold_seconds) + dt
				current.max_depth = maxf(float(current.max_depth), trampoline.get_compression_depth())
				current.max_prep = maxf(float(current.max_prep), character.snapshot().jump_anticipation)
				if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_TRAMPOLINE_COMPRESS:
					current.saw_compress_mode = true
			elif interactor.trampoline_phase == InteractorScript.TrampolinePhase.AIRBORNE:
				current.saw_airborne = true
				current.peak_y = maxf(float(current.peak_y), character.global_position.y)
			elif not interactor.has_active_station() and bool(current.saw_airborne):
				current.peak_y = maxf(float(current.peak_y), character.global_position.y)
				cycles.append(current)
				active_cycle = false
				if cycles.size() >= 4:
					break

	character.set_intent(Vector3.ZERO, false)

	_check(cycles.size() == 4,
		"4 consecutive held-Jump pump cycles completed cleanly (cycles=%d)" % cycles.size())
	if cycles.size() < 4:
		events.disconnect_all()
		return

	var c1 := cycles[0]
	var c2 := cycles[1]
	var c3 := cycles[2]
	var c4 := cycles[3]

	print("[INFO] Bare 3-stage pumping metrics:")
	print("  Tier 1: tier=%d peak=%.2fm hold=%.3fs (cfg=%.3fs) depth=%.3fm prep=%.2f"
		% [c1.tier, c1.peak_y, c1.hold_seconds, c1.duration, c1.max_depth, c1.max_prep])
	print("  Tier 2: tier=%d peak=%.2fm hold=%.3fs (cfg=%.3fs) depth=%.3fm prep=%.2f"
		% [c2.tier, c2.peak_y, c2.hold_seconds, c2.duration, c2.max_depth, c2.max_prep])
	print("  Tier 3: tier=%d peak=%.2fm hold=%.3fs (cfg=%.3fs) depth=%.3fm prep=%.2f"
		% [c3.tier, c3.peak_y, c3.hold_seconds, c3.duration, c3.max_depth, c3.max_prep])
	print("  Tier 4 (cap): tier=%d peak=%.2fm hold=%.3fs (cfg=%.3fs) depth=%.3fm prep=%.2f"
		% [c4.tier, c4.peak_y, c4.hold_seconds, c4.duration, c4.max_depth, c4.max_prep])

	_check(int(c1.tier) == 1
		and float(c1.peak_y) >= 2.0 and float(c1.peak_y) <= 2.6
		and float(c1.hold_seconds) > 0.12
		and float(c1.max_depth) > 0.05
		and float(c1.max_prep) >= 0.55
		and bool(c1.saw_compress_mode),
		"Bounce 1 (Tier 1) reaches ~2.0..2.6m with >0.12s hold, mat depression, and >=0.55 prep (peak=%.2fm hold=%.3fs depth=%.3fm prep=%.2f)"
		% [c1.peak_y, c1.hold_seconds, c1.max_depth, c1.max_prep])

	_check(int(c2.tier) == 2
		and float(c2.peak_y) >= 3.1 and float(c2.peak_y) <= 3.8
		and float(c2.peak_y) > float(c1.peak_y) + 0.6
		and float(c2.peak_y) < 4.2
		and float(c2.hold_seconds) > float(c1.hold_seconds) + 0.05
		and float(c2.max_depth) > float(c1.max_depth)
		and float(c2.max_prep) > float(c1.max_prep),
		"Bounce 2 (Tier 2) grows peak (~3.1..3.8m, <4.2m), hold, depth, and prep over Tier 1 (peak=%.2fm hold=%.3fs depth=%.3fm prep=%.2f)"
		% [c2.peak_y, c2.hold_seconds, c2.max_depth, c2.max_prep])

	_check(int(c3.tier) == 3
		and float(c3.peak_y) >= 4.6
		and float(c3.peak_y) > float(c2.peak_y) + 0.8
		and float(c3.hold_seconds) > float(c2.hold_seconds) + 0.05
		and float(c3.max_depth) > float(c2.max_depth)
		and float(c3.max_prep) >= 0.95,
		"Bounce 3 (Tier 3 / Max) clears 4.2m deck (>=4.6m) with deepest hold, mat depth, and >=0.95 prep (peak=%.2fm hold=%.3fs depth=%.3fm prep=%.2f)"
		% [c3.peak_y, c3.hold_seconds, c3.max_depth, c3.max_prep])

	_check(int(c4.tier) == 3 and float(c4.peak_y) >= 4.6,
		"Bounce 4 remains capped at Tier 3 max height (tier=%d peak=%.2fm)" % [c4.tier, c4.peak_y])

	_check(events.entered.size() == 4 and events.bounces == 4 and events.released.size() == 4,
		"4 held-Jump pump bounces emit 4 enters, 4 bounce_accepted, and 4 releases (e=%d b=%d r=%d)"
		% [events.entered.size(), events.bounces, events.released.size()])
	var all_completed := true
	for rel in events.released:
		if rel.reason != &"completed":
			all_completed = false
	_check(all_completed, "All 4 held-Jump pump bounces release with reason 'completed'")
	var duplicate_release := interactor.release_active_station(&"cancelled")
	_check(not duplicate_release and events.released.size() == 4,
		"Calling release_active_station when idle is idempotent and emits nothing")

	events.disconnect_all()


func _test_bare_mid_compression_cancel(
	character: ShCharacter3D,
	interactor: InteractorScript,
	trampoline: ParkourTrampoline
) -> void:
	var events := _attach_event_log(interactor, trampoline)
	_reset_bare(character, trampoline.global_position + Vector3.UP * 2.35)
	await _ticks(1)
	events.clear()

	character.set_intent(Vector3.ZERO, true)
	var entered_compression := false
	var released_jump := false
	var saw_rebound_cancel := false
	var max_y_after_enter := 0.0
	var compress_ticks := 0
	for _tick in 120:
		await _ticks(1)
		if interactor.trampoline_phase == InteractorScript.TrampolinePhase.COMPRESSING:
			entered_compression = true
			compress_ticks += 1
			if compress_ticks == 5 and not released_jump:
				character.set_intent(Vector3.ZERO, false)
				released_jump = true
		if interactor.trampoline_phase == InteractorScript.TrampolinePhase.REBOUND_CANCEL:
			saw_rebound_cancel = true
		if entered_compression:
			max_y_after_enter = maxf(max_y_after_enter, character.global_position.y)
		if released_jump and events.released.size() > 0:
			break

	# Let physics settle a few ticks to verify no surprise upward launch
	for _tick in 12:
		await _ticks(1)
		max_y_after_enter = maxf(max_y_after_enter, character.global_position.y)

	_check(entered_compression and released_jump and saw_rebound_cancel,
		"Releasing Jump during compression transitions into REBOUND_CANCEL")
	_check(events.entered.size() == 1
		and events.bounces == 0
		and events.released.size() == 1
		and events.released[0].reason == &"cancelled"
		and interactor.trampoline_pump_tier == 0
		and is_zero_approx(trampoline.get_compression_depth())
		and not character.is_external_control_active()
		and max_y_after_enter < 0.6,
		"Mid-compression Jump release cancels cleanly without launching (max_y=%.2fm depth=%.3f tier=%d)"
		% [max_y_after_enter, trampoline.get_compression_depth(), interactor.trampoline_pump_tier])

	events.disconnect_all()


func _test_bare_midair_cancel(
	character: ShCharacter3D,
	interactor: InteractorScript,
	trampoline: ParkourTrampoline
) -> void:
	var events := _attach_event_log(interactor, trampoline)
	_reset_bare(character, trampoline.global_position + Vector3.UP * 2.35)
	await _ticks(1)
	events.clear()

	# Hold Jump through Tier 1 and Tier 2, then release Jump shortly after Tier 3 takeoff
	character.set_intent(Vector3.ZERO, true)
	var tier3_launched := false
	var airborne_ticks_t3 := 0
	var cancelled_midair := false
	var cancel_peak_y := 0.0
	var absorbed_after_cancel := false
	var max_y_after_absorb := 0.0

	for _tick in 600:
		await _ticks(1)
		if not tier3_launched and interactor.trampoline_pump_tier == 3 \
			and interactor.trampoline_phase == InteractorScript.TrampolinePhase.AIRBORNE:
			tier3_launched = true
		if tier3_launched:
			cancel_peak_y = maxf(cancel_peak_y, character.global_position.y)
			if not cancelled_midair:
				airborne_ticks_t3 += 1
				if airborne_ticks_t3 == 4:
					character.set_intent(Vector3.ZERO, false)
					cancelled_midair = true
		if cancelled_midair and events.released.size() >= 4:
			if events.released[events.released.size() - 1].reason == &"absorbed":
				absorbed_after_cancel = true
				break

	for _tick in 15:
		await _ticks(1)
		max_y_after_absorb = maxf(max_y_after_absorb, character.global_position.y)

	character.set_intent(Vector3.ZERO, false)

	var found_midair_cancel := false
	for rel in events.released:
		if rel.reason == &"cancelled":
			found_midair_cancel = true

	_check(tier3_launched and cancelled_midair and found_midair_cancel
		and interactor.trampoline_pump_tier == 0
		and cancel_peak_y < 3.5,
		"Midair Jump release during Tier 3 rise cancels upward speed and resets pump tier (cancel_peak=%.2fm vs >=4.6m)"
		% cancel_peak_y)
	_check(absorbed_after_cancel and max_y_after_absorb < 0.6 and events.bounces == 3,
		"Landing on trampoline after midair cancel without Jump absorbs cleanly with zero auto-bounce (max_y=%.2fm bounces=%d)"
		% [max_y_after_absorb, events.bounces])

	events.disconnect_all()


func _test_bare_passive_drop_and_absorb(
	character: ShCharacter3D,
	interactor: InteractorScript,
	trampoline: ParkourTrampoline
) -> void:
	var events := _attach_event_log(interactor, trampoline)
	_reset_bare(character, trampoline.global_position + Vector3.UP * 2.35)
	character.set_intent(Vector3.ZERO, false)
	await _ticks(1)
	events.clear()

	var peak_passive := 0.0
	var max_depth_passive := 0.0
	var absorbed := false
	var max_y_after_absorb := 0.0

	for _tick in 260:
		await _ticks(1)
		if interactor.trampoline_phase == InteractorScript.TrampolinePhase.COMPRESSING and events.entered.size() == 1:
			max_depth_passive = maxf(max_depth_passive, trampoline.get_compression_depth())
		if events.bounces == 1 and events.entered.size() == 1:
			peak_passive = maxf(peak_passive, character.global_position.y)
		if events.released.size() >= 2 and events.released[1].reason == &"absorbed":
			absorbed = true
			break

	for _tick in 15:
		await _ticks(1)
		max_y_after_absorb = maxf(max_y_after_absorb, character.global_position.y)

	_check(events.bounces == 1
		and max_depth_passive > 0.04
		and peak_passive >= 1.1 and peak_passive < 2.0
		and events.released.size() >= 1 and events.released[0].reason == &"completed",
		"First passive unpowered drop gives small bounce with mat depression (peak=%.2fm depth=%.3fm)"
		% [peak_passive, max_depth_passive])
	_check(absorbed and events.entered.size() == 2 and events.bounces == 1
		and max_y_after_absorb < 0.6 and not character.is_external_control_active(),
		"Second unpowered landing absorbs cleanly without auto-bouncing (max_y=%.2fm bounces=%d)"
		% [max_y_after_absorb, events.bounces])

	events.disconnect_all()


func _test_bare_passive_promotion_to_tier1(
	character: ShCharacter3D,
	interactor: InteractorScript,
	trampoline: ParkourTrampoline
) -> void:
	var events := _attach_event_log(interactor, trampoline)
	_reset_bare(character, trampoline.global_position + Vector3.UP * 2.35)
	character.set_intent(Vector3.ZERO, false)
	await _ticks(1)
	events.clear()

	var started_passive := false
	var promoted_tier1 := false
	var peak_y := 0.0
	var compress_ticks := 0
	for _tick in 200:
		await _ticks(1)
		if interactor.trampoline_phase == InteractorScript.TrampolinePhase.COMPRESSING:
			compress_ticks += 1
			if compress_ticks == 1:
				started_passive = not interactor.super_bounce_active and interactor.trampoline_pump_tier == 0
			elif compress_ticks == 3:
				character.set_intent(Vector3.ZERO, true)
			if interactor.super_bounce_active and interactor.trampoline_pump_tier == 1:
				promoted_tier1 = true
		if interactor.trampoline_phase == InteractorScript.TrampolinePhase.AIRBORNE:
			peak_y = maxf(peak_y, character.global_position.y)
		if events.released.size() > 0:
			break

	character.set_intent(Vector3.ZERO, false)
	_check(started_passive and promoted_tier1 and peak_y >= 2.0 and peak_y <= 2.6,
		"Holding Jump mid-compression promotes passive landing smoothly into Tier 1 (peak=%.2fm)" % peak_y)
	events.disconnect_all()


func _test_bare_rejection_matrix(
	fixture: Node3D,
	character: ShCharacter3D,
	interactor: InteractorScript,
	trampoline: ParkourTrampoline
) -> void:
	var events := _attach_event_log(interactor, trampoline)
	_reset_bare(character, trampoline.global_position + Vector3.UP * ParkourTrampoline.PAD_TOP)
	await _ticks(1)
	events.clear()

	# 1. invalid_offer: null
	var null_res := interactor.request_station_entry(null)
	_check(not null_res.accepted and null_res.reason == &"invalid_offer",
		"Null offer is rejected with 'invalid_offer'")

	# 2. invalid_offer: freed source
	var temp_body := StaticBody3D.new()
	var temp_col := CollisionShape3D.new()
	temp_col.shape = BoxShape3D.new()
	temp_body.add_child(temp_col)
	var temp_cap := MockTrampolineCapability.new()
	temp_body.add_child(temp_cap)
	fixture.add_child(temp_body)
	await _ticks(1)
	var freed_contact := interactor.capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, -5.0, false
	)
	var freed_offer := temp_cap.make_landing_offer(freed_contact)
	temp_body.free()
	var freed_res := interactor.request_station_entry(freed_offer)
	_check(not freed_res.accepted and freed_res.reason == &"invalid_offer",
		"Offer with freed source is rejected with 'invalid_offer'")

	# Reposition cleanly on the pad top without letting a physics step trigger a bounce
	_reset_bare(character, trampoline.global_position + Vector3.UP * ParkourTrampoline.PAD_TOP)
	interactor.trampoline_cooldown = 0.0
	events.clear()

	# 3. invalid_support: disabled capability
	trampoline.enabled = false
	var disabled_contact := interactor.capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, -5.0, false
	)
	var disabled_offer := ParkourStationOffer.new(
		ParkourStationOffer.Mode.TRAMPOLINE, trampoline, trampoline, disabled_contact,
		trampoline.get_bounce_attachment_world(), 0, 0.0, trampoline.stable_key()
	)
	var disabled_res := interactor.request_station_entry(disabled_offer)
	trampoline.enabled = true
	_check(not disabled_res.accepted and disabled_res.reason == &"invalid_support",
		"Disabled capability offer is rejected with 'invalid_support'")

	# 4. stale_offer: previous physics frame
	var stale_frame_contact := interactor.capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, -5.0, false
	)
	stale_frame_contact.physics_frame = Engine.get_physics_frames() - 1
	var stale_frame_offer := trampoline.make_landing_offer(stale_frame_contact)
	var stale_frame_res := interactor.request_station_entry(stale_frame_offer)
	_check(stale_frame_offer != null and not stale_frame_res.accepted and stale_frame_res.reason == &"stale_offer",
		"Previous physics frame offer is rejected with 'stale_offer'")

	# 5. stale_offer: wrong movement_mode
	var stale_mode_contact := interactor.capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, -5.0, false
	)
	stale_mode_contact.movement_mode = &"PolePerch"
	var stale_mode_offer := trampoline.make_landing_offer(stale_mode_contact)
	var stale_mode_res := interactor.request_station_entry(stale_mode_offer)
	_check(stale_mode_offer != null and not stale_mode_res.accepted and stale_mode_res.reason == &"stale_offer",
		"Mismatched movement_mode offer is rejected with 'stale_offer'")

	# 6. wrong_contact: was_on_floor = true
	var grounded_contact := interactor.capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, -5.0, true
	)
	var grounded_offer := trampoline.make_landing_offer(grounded_contact)
	var grounded_res := interactor.request_station_entry(grounded_offer)
	_check(grounded_offer != null and not grounded_res.accepted and grounded_res.reason == &"wrong_contact",
		"Grounded contact (was_on_floor=true) is rejected with 'wrong_contact'")

	# 7. wrong_contact: rising impact_velocity = 0.5
	var rising_contact := interactor.capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, 0.5, false
	)
	var rising_offer := trampoline.make_landing_offer(rising_contact)
	var rising_res := interactor.request_station_entry(rising_offer)
	_check(rising_offer != null and not rising_res.accepted and rising_res.reason == &"wrong_contact",
		"Rising impact_velocity (0.5) is rejected with 'wrong_contact'")

	# 8. invalid_contact: out of usable radius
	_reset_bare(character, trampoline.global_position + Vector3(
		ParkourTrampoline.PAD_RADIUS + character.get_standing_capsule_radius() + 0.30,
		ParkourTrampoline.PAD_TOP,
		0.0
	))
	var outside_contact := interactor.capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, -5.0, false
	)
	var outside_landing_offer := trampoline.make_landing_offer(outside_contact)
	var outside_forced_offer := trampoline.make_offer(outside_contact, trampoline.get_bounce_attachment_world(), 0.0)
	var outside_res := interactor.request_station_entry(outside_forced_offer)
	_check(outside_landing_offer == null and not outside_res.accepted and outside_res.reason == &"invalid_contact",
		"Out-of-radius contact is rejected with 'invalid_contact'")

	# 9. unsupported_mode: not-yet-integrated station mode
	var unsupported_cap := MockUnsupportedModeCapability.new()
	fixture.add_child(unsupported_cap)
	await _ticks(1)
	var unsupported_contact := interactor.capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, -3.0, false
	)
	var unsupported_offer := unsupported_cap.make_offer(unsupported_contact)
	var unsupported_res := interactor.request_station_entry(unsupported_offer)
	unsupported_cap.queue_free()
	_check(not unsupported_res.accepted and unsupported_res.reason == &"unsupported_mode",
		"Unsupported station mode is rejected with 'unsupported_mode'")

	# 10. already_accepted (duplicate in same physics tick leaves state untouched)
	_reset_bare(character, trampoline.global_position + Vector3.UP * ParkourTrampoline.PAD_TOP)
	interactor.trampoline_cooldown = 0.0
	events.clear()
	var valid_contact := interactor.capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, -6.0, false
	)
	var valid_offer := trampoline.make_landing_offer(valid_contact)
	var first_res := interactor.request_station_entry(valid_offer)
	var committed_phase := interactor.trampoline_phase
	var committed_entered := events.entered.size()
	var dup_res := interactor.request_station_entry(valid_offer)
	_check(first_res.accepted and not dup_res.accepted and dup_res.reason == &"already_accepted",
		"Duplicate request in the same physics frame is rejected with 'already_accepted'")
	_check(interactor.trampoline_phase == committed_phase
		and events.entered.size() == committed_entered,
		"Duplicate same-tick rejection leaves committed actor and station state untouched")

	# 11. wrong_state while compressing (next tick)
	await _ticks(1)
	var ws_contact := interactor.capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, -6.0, false
	)
	var ws_offer := trampoline.make_offer(ws_contact, trampoline.get_bounce_attachment_world(), 0.0)
	var ws_res := interactor.request_station_entry(ws_offer)
	_check(not ws_res.accepted and ws_res.reason == &"wrong_state"
		and interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_TRAMPOLINE_COMPRESS,
		"Offer during TrampolineCompress is rejected with 'wrong_state'")

	# 12. cooldown after launch into AIRBORNE
	for _tick in 25:
		await _ticks(1)
		if interactor.trampoline_phase == InteractorScript.TrampolinePhase.AIRBORNE:
			break
	var cd_contact := interactor.capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, -6.0, false
	)
	var cd_offer := trampoline.make_offer(cd_contact, trampoline.get_bounce_attachment_world(), 0.0)
	var cd_res := interactor.request_station_entry(cd_offer)
	_check(not cd_res.accepted and cd_res.reason == &"cooldown" and interactor.trampoline_cooldown > 0.0,
		"Offer during 0.25s cooldown after launch is rejected with 'cooldown'")
	_check(events.rejected.size() >= 3,
		"Rejected station offers emit station_offer_rejected signal")

	events.disconnect_all()


func _test_bare_roll_buffered_fall(
	character: ShCharacter3D,
	interactor: InteractorScript,
	trampoline: ParkourTrampoline
) -> void:
	var events := _attach_event_log(interactor, trampoline)
	_reset_bare(character, trampoline.global_position + Vector3.UP * 2.55)
	await _ticks(1)
	events.clear()
	var tapped_roll := false
	var released_roll := false
	var peak_y := 0.0
	var bounced_not_rolling := false
	var bounced_standing_capsule := false
	var capsule := (character.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D
	for _tick in 180:
		if not tapped_roll and character.global_position.y <= trampoline.global_position.y + 1.25 \
			and character.velocity.y < -4.0:
			character.set_intent(Vector3.FORWARD, false, true)
			tapped_roll = true
		elif tapped_roll and not released_roll:
			character.set_intent(Vector3.ZERO, false, false)
			released_roll = true
		await _ticks(1)
		if events.bounces == 1:
			peak_y = maxf(peak_y, character.global_position.y)
		if events.entered.size() == 1 and not bounced_not_rolling:
			bounced_not_rolling = not character.snapshot().rolling
			bounced_standing_capsule = capsule != null \
				and absf(capsule.height - character.get_standing_capsule_height()) < 0.005
		if events.released.size() > 0 and character.velocity.y < -1.0:
			break
	character.set_intent(Vector3.ZERO, false, false)
	_check(tapped_roll and events.entered.size() == 1 and events.bounces == 1 and events.released.size() == 1
		and peak_y >= 1.1 and peak_y < 2.0 and bounced_not_rolling and bounced_standing_capsule,
		"Roll-buffered fall onto trampoline compresses and bounces cleanly with standing capsule (peak_y=%.2fm)" % peak_y)
	events.disconnect_all()


func _test_bare_removal_during_compression(
	fixture: Node3D,
	character: ShCharacter3D,
	interactor: InteractorScript
) -> void:
	# Case 1: Disable during active COMPRESSING
	var temp_tramp_disable := TRAMPOLINE_SCENE.instantiate() as ParkourTrampoline
	temp_tramp_disable.name = "TempTrampolineDisable"
	temp_tramp_disable.position = Vector3(-4.0, 0.0, 0.0)
	fixture.add_child(temp_tramp_disable)
	await _ticks(2)

	var events := _attach_event_log(interactor, temp_tramp_disable)
	_reset_bare(character, temp_tramp_disable.global_position + Vector3.UP * 2.35)
	character.set_intent(Vector3.ZERO, true)
	for _tick in 70:
		await _ticks(1)
		if interactor.trampoline_phase == InteractorScript.TrampolinePhase.COMPRESSING \
			and temp_tramp_disable.get_compression_depth() > 0.02:
			break
	var compressing_before_disable := interactor.trampoline_phase == InteractorScript.TrampolinePhase.COMPRESSING \
		and character.is_external_control_active()
	temp_tramp_disable.enabled = false
	await _ticks(2)
	character.set_intent(Vector3.ZERO, false)
	_check(compressing_before_disable
		and events.released.size() == 1
		and events.released[0].reason == &"support_lost"
		and not interactor.has_active_station()
		and not character.is_external_control_active()
		and interactor.trampoline_pump_tier == 0
		and is_zero_approx(temp_tramp_disable.get_compression_depth()),
		"Disabling trampoline during compression releases once ('support_lost'), exits external control, and resets mat")
	events.disconnect_all()
	temp_tramp_disable.queue_free()
	await process_frame
	await _ticks(2)

	# Case 2: Freeing trampoline during active COMPRESSING
	var temp_tramp_free := TRAMPOLINE_SCENE.instantiate() as ParkourTrampoline
	temp_tramp_free.name = "TempTrampolineFree"
	temp_tramp_free.position = Vector3(-8.0, 0.0, 0.0)
	fixture.add_child(temp_tramp_free)
	await _ticks(2)

	events = _attach_event_log(interactor, temp_tramp_free)
	_reset_bare(character, temp_tramp_free.global_position + Vector3.UP * 2.35)
	character.set_intent(Vector3.ZERO, true)
	for _tick in 70:
		await _ticks(1)
		if interactor.trampoline_phase == InteractorScript.TrampolinePhase.COMPRESSING \
			and temp_tramp_free.get_compression_depth() > 0.02:
			break
	var compressing_before_free := interactor.trampoline_phase == InteractorScript.TrampolinePhase.COMPRESSING \
		and character.is_external_control_active()
	temp_tramp_free.queue_free()
	await process_frame
	await _ticks(4)
	character.set_intent(Vector3.ZERO, false)
	_check(compressing_before_free
		and events.released.size() == 1
		and events.released[0].reason == &"support_lost"
		and not interactor.has_active_station()
		and not character.is_external_control_active()
		and interactor.trampoline_pump_tier == 0,
		"Freeing trampoline during compression releases once ('support_lost') and exits external control with no freed-node errors (before=%s rel=%d ext=%s tier=%d)"
		% [str(compressing_before_free), events.released.size(), str(character.is_external_control_active()), interactor.trampoline_pump_tier])
	events.disconnect_all()


func _test_bare_reset_during_compression_and_midair(
	character: ShCharacter3D,
	interactor: InteractorScript,
	trampoline: ParkourTrampoline
) -> void:
	# (a) Reset during COMPRESSING
	var events := _attach_event_log(interactor, trampoline)
	_reset_bare(character, trampoline.global_position + Vector3.UP * 2.35)
	character.set_intent(Vector3.ZERO, true)
	for _tick in 70:
		await _ticks(1)
		if interactor.trampoline_phase == InteractorScript.TrampolinePhase.COMPRESSING \
			and trampoline.get_compression_depth() > 0.02:
			break
	var active_before_reset := interactor.trampoline_phase == InteractorScript.TrampolinePhase.COMPRESSING \
		and character.is_external_control_active()
	character.reset_to(Transform3D(Basis.IDENTITY, trampoline.global_position + Vector3.UP * 2.35))
	var reset_cleared: bool = events.released.size() == 1 \
		and events.released[0].reason == &"reset" \
		and not interactor.has_active_station() \
		and not character.is_external_control_active() \
		and interactor.trampoline_pump_tier == 0 \
		and is_zero_approx(interactor.trampoline_cooldown) \
		and is_zero_approx(trampoline.get_compression_depth())
	_check(active_before_reset and reset_cleared,
		"reset_to during compression releases once ('reset'), restores mat depth, and clears pump tier")

	# (b) Immediate drop re-enters, launches into AIRBORNE, and resets during AIRBORNE
	character.set_intent(Vector3.ZERO, true)
	var reached_airborne := false
	for _tick in 100:
		await _ticks(1)
		if interactor.trampoline_phase == InteractorScript.TrampolinePhase.AIRBORNE:
			reached_airborne = true
			break
	character.reset_to(Transform3D(Basis.IDENTITY, trampoline.global_position + Vector3.UP * 2.35))
	character.set_intent(Vector3.ZERO, false)
	_check(reached_airborne
		and events.entered.size() == 2
		and events.released.size() == 2
		and events.released[1].reason == &"reset"
		and not interactor.has_active_station()
		and interactor.trampoline_pump_tier == 0
		and is_zero_approx(interactor.trampoline_cooldown),
		"Immediate drop after reset launches cleanly and reset_to during midair releases once ('reset')")
	events.disconnect_all()


func _test_bare_interruption(
	fixture: Node3D,
	character: ShCharacter3D,
	interactor: InteractorScript,
	trampoline: ParkourTrampoline
) -> void:
	var mock_body := StaticBody3D.new()
	mock_body.position = Vector3(8.0, 0.0, 0.0)
	var mock_col := CollisionShape3D.new()
	mock_col.shape = BoxShape3D.new()
	mock_body.add_child(mock_col)
	var mock_cap := MockTrampolineCapability.new()
	mock_cap.name = "InterruptMockTrampoline"
	mock_body.add_child(mock_cap)
	fixture.add_child(mock_body)
	await _ticks(2)

	var sequence: Array[StringName] = []
	var on_enter := func(_mode: ParkourStationOffer.Mode, _support: ParkourStationSupport) -> void:
		sequence.append(&"enter")
	var on_release := func(_mode: ParkourStationOffer.Mode, reason: StringName) -> void:
		sequence.append(reason)
	interactor.station_entered.connect(on_enter)
	interactor.station_released.connect(on_release)

	_reset_bare(character, trampoline.global_position + Vector3.UP * 2.35)
	character.set_intent(Vector3.ZERO, true)
	await _ticks(1)
	sequence.clear()
	for _tick in 90:
		await _ticks(1)
		if interactor.trampoline_phase == InteractorScript.TrampolinePhase.AIRBORNE:
			break
	var started_on_tramp := interactor.get_active_support() == trampoline \
		and interactor.trampoline_phase == InteractorScript.TrampolinePhase.AIRBORNE
	await _ticks(1)
	interactor.trampoline_cooldown = 0.0
	var second_contact := interactor.capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, -6.0, false
	)
	var second_offer := mock_cap.make_landing_offer(second_contact)
	var interrupt_res := interactor.request_station_entry(second_offer)
	var expected_sequence: Array[StringName] = [&"enter", &"interrupted", &"enter"]
	_check(started_on_tramp and interrupt_res.accepted
		and interactor.get_active_support() == mock_cap
		and interactor.trampoline_phase == InteractorScript.TrampolinePhase.COMPRESSING
		and sequence == expected_sequence,
		"Second valid offer while airborne releases prior session once ('interrupted') before re-entering (seq=%s)"
		% str(sequence))

	character.set_intent(Vector3.ZERO, false)
	interactor.station_entered.disconnect(on_enter)
	interactor.station_released.disconnect(on_release)
	interactor.release_active_station(&"cancelled")
	mock_body.queue_free()
	await _ticks(2)


func _test_bare_registered_offer_consumer(
	fixture: Node3D,
	character: ShCharacter3D,
	interactor: InteractorScript
) -> void:
	var mock_body := StaticBody3D.new()
	mock_body.position = Vector3(8.0, 0.0, 0.0)
	var mock_col := CollisionShape3D.new()
	mock_col.shape = BoxShape3D.new()
	mock_body.add_child(mock_col)
	var mock_cap := MockTrampolineCapability.new()
	mock_cap.name = "RegisteredOfferTrampoline"
	mock_body.add_child(mock_cap)
	fixture.add_child(mock_body)
	await _ticks(2)

	_reset_bare(character, Vector3(6.0, 2.0, 0.0))
	await _ticks(1)
	var contact := interactor.capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, -5.0, false
	)
	var offer := mock_cap.make_landing_offer(contact)
	var registered := mock_cap.register_offer_for_actor(character, offer)
	await _ticks(1)
	var entered_mock := interactor.get_active_support() == mock_cap \
		and interactor.trampoline_phase == InteractorScript.TrampolinePhase.COMPRESSING
	for _tick in 25:
		await _ticks(1)
		if mock_cap.bounce_count >= 1:
			break
	_check(registered and entered_mock and mock_cap.bounce_count == 1,
		"Internal ParkourStationOfferResolver consumes registered offers and launches after compression (bounces=%d)"
		% mock_cap.bounce_count)
	interactor.release_active_station(&"cancelled")
	mock_body.queue_free()
	await _ticks(2)


func _test_inspector_trampoline_landing(
	fixture: Node3D, character: ShCharacter3D, interactor: InteractorScript
) -> void:
	var body := StaticBody3D.new()
	body.position = Vector3(-4.0, 0.0, 0.0)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0, 1.0, 2.0)
	collision.shape = shape
	body.add_child(collision)
	var capability := ParkourTrampolineCapability.new()
	capability.position.y = 0.5
	body.add_child(capability)
	fixture.add_child(body)
	await _ticks(2)
	var events := _attach_event_log(interactor)
	var bounces: Array[bool] = []
	var on_bounce := func() -> void: bounces.append(true)
	capability.bounce_accepted.connect(on_bounce)
	_reset_bare(character, capability.global_position + Vector3.UP * 2.35)
	character.set_intent(Vector3.ZERO, true)
	var entered := false
	var compressed := false
	for _tick in 120:
		await _ticks(1)
		entered = entered or interactor.get_active_support() == capability
		compressed = compressed or interactor.trampoline_compression_progress > 0.0
		if not events.released.is_empty():
			break
	_check(interactor.get_pose_receiver() == null and capability.resolved_support_body() == body
		and entered and compressed and bounces.size() == 1 and events.entered.size() == 1
		and events.released.size() == 1 and events.released[0].reason == &"completed",
		"Inspector trampoline on plain collision geometry accepts a physical landing without stock root or IK")
	character.set_intent(Vector3.ZERO, false)
	capability.bounce_accepted.disconnect(on_bounce)
	events.disconnect_all()
	body.queue_free()
	await _ticks(2)


func _test_generic_trampoline_actor_isolation(fixture: Node3D) -> void:
	var bodies: Array[StaticBody3D] = []
	var supports: Array[MockTrampolineCapability] = []
	var actors: Array[ShCharacter3D] = []
	var interactors: Array[InteractorScript] = []
	var logs: Array[_EventLog] = []
	for x in [-6.0, -9.0]:
		var body := StaticBody3D.new()
		body.position = Vector3(x, 0.0, 0.0)
		var collision := CollisionShape3D.new()
		collision.shape = BoxShape3D.new()
		body.add_child(collision)
		var support := MockTrampolineCapability.new()
		support.position.y = 0.5
		body.add_child(support)
		fixture.add_child(body)
		var actor := BARE_CHARACTER_SCENE.instantiate() as ShCharacter3D
		actor.collision_layer = 2
		actor.collision_mask = 1
		# Keep the actor clear of the support until the explicit request.
		actor.position = body.position + Vector3(1.5, 4.0, 0.0)
		fixture.add_child(actor)
		var interactor := InteractorScript.new()
		actor.add_child(interactor)
		bodies.append(body)
		supports.append(support)
		actors.append(actor)
		interactors.append(interactor)
		logs.append(_attach_event_log(interactor))
	await _ticks(2)
	for index in 2:
		_reset_bare(actors[index], supports[index].global_position)

	# An invalid launch profile passes offer evaluation but fails entry.
	# The same-frame retry must be possible without partial state or signals.
	supports[0].base_velocity = -1.0
	var contact := interactors[0].capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, -5.0, false
	)
	var offer := supports[0].make_landing_offer(contact)
	var evaluated := interactors[0].evaluate_station_offer(offer)
	var failed := interactors[0].request_station_entry(offer)
	_check(evaluated.accepted and not failed.accepted and failed.reason == &"blocked"
		and not interactors[0].has_active_station() and not actors[0].is_external_control_active()
		and logs[0].entered.is_empty() and logs[0].released.is_empty()
		and supports[0].depth_updates == 0,
		"Failed generic trampoline entry leaves no partial session or support changes")
	supports[0].base_velocity = 9.0
	for index in 2:
		actors[index].set_intent(Vector3.ZERO, true)
		var landing := interactors[index].capture_station_contact(
			ParkourStationContact.Opportunity.LANDING, -5.0, false
		)
		var result := interactors[index].request_station_entry(supports[index].make_landing_offer(landing))
		_check(result.accepted and interactors[index].get_active_support() == supports[index],
			"Actor %d enters its own plain collision body without stock trampoline or IK" % index)
	await _ticks(3)
	var first_depth := supports[0].last_compression_depth
	var second_depth := supports[1].last_compression_depth
	var released := interactors[0].release_active_station(&"cancelled")
	var duplicate := interactors[0].release_active_station(&"cancelled")
	_check(released and not duplicate and logs[0].released.size() == 1
		and logs[1].released.is_empty() and interactors[1].get_active_support() == supports[1]
		and first_depth > 0.0 and second_depth > 0.0
		and is_zero_approx(supports[0].last_compression_depth)
		and is_equal_approx(supports[1].last_compression_depth, second_depth),
		"Releasing one actor clears its target once and preserves the other actor's compression")
	for _tick in 30:
		await _ticks(1)
		if supports[1].bounce_count > 0:
			break
	var cooldown_contact := interactors[1].capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, -5.0, false
	)
	var retry := interactors[1].request_station_entry(supports[1].make_landing_offer(cooldown_contact))
	_check(supports[1].bounce_count == 1 and not retry.accepted and retry.reason == &"cooldown"
		and interactors[1].trampoline_cooldown > 0.0 and interactors[0].trampoline_cooldown == 0.0
		and supports[0].bounce_count == 0,
		"Immediate generic trampoline retry retains only the launching actor's cooldown")
	for _tick in 25:
		if interactors[1].trampoline_cooldown <= 0.0:
			break
		await _ticks(1)
	# A failed replacement must not interrupt the active airborne session.
	supports[0].base_velocity = -1.0
	var replacement_contact := interactors[1].capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, -5.0, false
	)
	var replacement := supports[0].make_landing_offer(replacement_contact)
	var replacement_decision := interactors[1].evaluate_station_offer(replacement)
	var entered_before := logs[1].entered.size()
	var released_before := logs[1].released.size()
	var was_airborne := interactors[1].trampoline_phase == InteractorScript.TrampolinePhase.AIRBORNE
	var failed_replacement := interactors[1].request_station_entry(replacement)
	_check(was_airborne and interactors[1].trampoline_cooldown <= 0.0
		and replacement_decision.accepted and not failed_replacement.accepted
		and failed_replacement.reason == &"blocked"
		and interactors[1].get_active_support() == supports[1]
		and interactors[1].trampoline_phase == InteractorScript.TrampolinePhase.AIRBORNE
		and logs[1].entered.size() == entered_before and logs[1].released.size() == released_before,
		"Invalid replacement velocity preserves the airborne session without a release or entry (air=%s decision=%s result=%s phase=%d active=%s counts=%d/%d -> %d/%d)"
		% [was_airborne, replacement_decision.reason, failed_replacement.reason,
			interactors[1].trampoline_phase, interactors[1].get_active_support() == supports[1],
			entered_before, released_before, logs[1].entered.size(), logs[1].released.size()])
	# Delayed callbacks from an interrupted session cannot release its successor.
	var behavior := interactors[1]._behavior_for_mode(int(ParkourStationOffer.Mode.TRAMPOLINE))
	var old_release := behavior._release_callback
	supports[0].base_velocity = 9.0
	var accepted_replacement := interactors[1].request_station_entry(replacement)
	var new_entered := logs[1].entered.size()
	var new_released := logs[1].released.size()
	if old_release.is_valid():
		old_release.call(&"completed")
	_check(accepted_replacement.accepted and old_release.is_valid()
		and new_entered == entered_before + 1 and new_released == released_before + 1
		and logs[1].released[new_released - 1].reason == &"interrupted"
		and interactors[1].get_active_support() == supports[0]
		and logs[1].entered.size() == new_entered and logs[1].released.size() == new_released,
		"Stale release callback cannot terminate a replacement trampoline session")
	for index in 2:
		logs[index].disconnect_all()
		interactors[index].release_active_station(&"cancelled")
		actors[index].queue_free()
		bodies[index].queue_free()
	await _ticks(2)


func _run_rooftop_gym_suite() -> void:
	var gym := NEW_CHIBI_GYM_SCENE.instantiate() as Node3D
	root.add_child(gym)
	current_scene = gym
	await _ticks(3)

	var player := gym.get_node_or_null("Player") as ChibiPlayer
	var interactor := gym.get_node_or_null("Player/StationInteractor") as InteractorScript
	var trampoline := gym.get_node_or_null("Zone4_AerialCircuit/Trampoline_01") as ParkourTrampoline
	_check(player != null and interactor != null and trampoline != null,
		"rooftop_gym_new_chibi.tscn contains Player, Player/StationInteractor, and Trampoline_01")
	if player == null or interactor == null or trampoline == null:
		gym.queue_free()
		current_scene = null
		await process_frame
		return

	_check(interactor.character == player.chibi,
		"Gym StationInteractor is wired to Player/Chibi")
	var live_receiver := interactor.get_pose_receiver()
	_check(live_receiver != null,
		"Gym StationInteractor discovers ChibiAnimationPresenter.pose_receiver")

	# End-to-end with ShPoseReceiver present
	await _test_gym_trampoline_pass(player, interactor, trampoline, "with ShPoseReceiver")

	# End-to-end with set_pose_receiver(null)
	interactor.set_pose_receiver(null)
	_check(interactor.get_pose_receiver() == null,
		"set_pose_receiver(null) overrides pose_receiver to null on ChibiPlayer")
	await _test_gym_trampoline_pass(player, interactor, trampoline, "with pose_receiver=null")
	interactor.clear_pose_receiver_override()
	_check(interactor.get_pose_receiver() == live_receiver,
		"clear_pose_receiver_override restores ChibiAnimationPresenter.pose_receiver")

	# Player.reset_player() during active trampoline compression
	var events := _attach_event_log(interactor, trampoline)
	player.set_touch_actions(true, false)
	player.travel_to(Transform3D(Basis.IDENTITY, trampoline.global_position + Vector3.UP * 2.35))
	await _ticks(1)
	events.clear()
	player.set_touch_actions(true, false)
	for _tick in 75:
		await _ticks(1)
		if interactor.trampoline_phase == InteractorScript.TrampolinePhase.COMPRESSING \
			and trampoline.get_compression_depth() > 0.02:
			break
	var entered_before_reset := events.entered.size() == 1 \
		and interactor.trampoline_phase == InteractorScript.TrampolinePhase.COMPRESSING
	player.reset_player()
	player.set_touch_actions(false, false)
	await _ticks(2)
	var expected_plaza := Vector3(0.0, 0.1, 6.0)
	_check(entered_before_reset
		and events.released.size() == 1
		and events.released[0].reason == &"reset"
		and not interactor.has_active_station()
		and not player.chibi.is_external_control_active()
		and interactor.trampoline_pump_tier == 0
		and is_zero_approx(trampoline.get_compression_depth())
		and is_zero_approx(interactor.trampoline_cooldown)
		and player.chibi.global_position.distance_to(expected_plaza) < 0.25,
		"Player.reset_player() during compression returns to Plaza, restores mat, and releases once ('reset')")
	events.disconnect_all()

	gym.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _test_gym_trampoline_pass(
	player: ChibiPlayer,
	interactor: InteractorScript,
	trampoline: ParkourTrampoline,
	label: String
) -> void:
	# 1. Passive unpowered drop followed by absorb
	var events := _attach_event_log(interactor, trampoline)
	player.set_touch_actions(false, false)
	player.travel_to(Transform3D(Basis.IDENTITY, trampoline.global_position + Vector3.UP * 2.35))
	await _ticks(1)
	events.clear()
	var peak_passive := 0.0
	var absorbed := false
	for _tick in 260:
		await _ticks(1)
		if events.bounces == 1 and events.entered.size() == 1:
			peak_passive = maxf(peak_passive, player.chibi.global_position.y)
		if events.released.size() >= 2 and events.released[1].reason == &"absorbed":
			absorbed = true
			break
	_check(events.bounces == 1 and peak_passive >= 1.1 and peak_passive < 2.0 and absorbed,
		"Gym Trampoline_01 passive drop + absorb %s succeeds (peak_y=%.2fm)" % [label, peak_passive])
	events.disconnect_all()

	# 2. 3-stage held-Jump pumping clearing TrampolineHighDeck (4.2m) on 3rd super jump
	events = _attach_event_log(interactor, trampoline)
	player.travel_to(Transform3D(Basis.IDENTITY, trampoline.global_position + Vector3.UP * 2.35))
	await _ticks(1)
	events.clear()
	player.set_touch_actions(true, false)

	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var peaks: Array[float] = []
	var holds: Array[float] = []
	var depths: Array[float] = []
	var active_cycle := false
	var saw_airborne := false
	var cycle_peak := 0.0
	var cycle_hold := 0.0
	var cycle_depth := 0.0

	for _tick in 600:
		await _ticks(1)
		if not active_cycle and interactor.trampoline_phase == InteractorScript.TrampolinePhase.COMPRESSING:
			active_cycle = true
			saw_airborne = false
			cycle_peak = player.chibi.global_position.y
			cycle_hold = 0.0
			cycle_depth = 0.0
		if active_cycle:
			if interactor.trampoline_phase == InteractorScript.TrampolinePhase.COMPRESSING:
				cycle_hold += dt
				cycle_depth = maxf(cycle_depth, trampoline.get_compression_depth())
			elif interactor.trampoline_phase == InteractorScript.TrampolinePhase.AIRBORNE:
				saw_airborne = true
				cycle_peak = maxf(cycle_peak, player.chibi.global_position.y)
			elif not interactor.has_active_station() and saw_airborne:
				cycle_peak = maxf(cycle_peak, player.chibi.global_position.y)
				peaks.append(cycle_peak)
				holds.append(cycle_hold)
				depths.append(cycle_depth)
				active_cycle = false
				if peaks.size() >= 3:
					break

	player.set_touch_actions(false, false)
	_check(peaks.size() == 3
		and peaks[0] >= 2.0 and peaks[0] <= 2.6
		and peaks[1] >= 3.1 and peaks[1] <= 3.8
		and peaks[2] >= 4.6
		and holds[1] > holds[0] + 0.05
		and holds[2] > holds[1] + 0.05
		and depths[1] > depths[0]
		and depths[2] > depths[1],
		"Gym Trampoline_01 3-stage pumping %s clears 4.2m deck on Tier 3 (peaks=[%.2f, %.2f, %.2f]m holds=[%.3f, %.3f, %.3f]s)"
		% [
			label,
			peaks[0] if peaks.size() > 0 else 0.0,
			peaks[1] if peaks.size() > 1 else 0.0,
			peaks[2] if peaks.size() > 2 else 0.0,
			holds[0] if holds.size() > 0 else 0.0,
			holds[1] if holds.size() > 1 else 0.0,
			holds[2] if holds.size() > 2 else 0.0,
		])
	events.disconnect_all()


class _EventLog extends RefCounted:
	var entered: Array = []
	var released: Array = []
	var rejected: Array = []
	var bounces: int = 0
	var _interactor: InteractorScript
	var _trampoline: ParkourTrampoline

	func _init(interactor: InteractorScript, trampoline: ParkourTrampoline) -> void:
		_interactor = interactor
		_trampoline = trampoline
		_interactor.station_entered.connect(_on_entered)
		_interactor.station_released.connect(_on_released)
		_interactor.station_offer_rejected.connect(_on_rejected)
		if _trampoline != null:
			_trampoline.bounce_accepted.connect(_on_bounce)

	func clear() -> void:
		entered.clear()
		released.clear()
		rejected.clear()
		bounces = 0

	func disconnect_all() -> void:
		if is_instance_valid(_interactor):
			if _interactor.station_entered.is_connected(_on_entered):
				_interactor.station_entered.disconnect(_on_entered)
			if _interactor.station_released.is_connected(_on_released):
				_interactor.station_released.disconnect(_on_released)
			if _interactor.station_offer_rejected.is_connected(_on_rejected):
				_interactor.station_offer_rejected.disconnect(_on_rejected)
		if is_instance_valid(_trampoline) and _trampoline.bounce_accepted.is_connected(_on_bounce):
			_trampoline.bounce_accepted.disconnect(_on_bounce)

	func _on_entered(mode: ParkourStationOffer.Mode, support: ParkourStationSupport) -> void:
		entered.append({"mode": mode, "support": support})

	func _on_released(mode: ParkourStationOffer.Mode, reason: StringName) -> void:
		released.append({"mode": mode, "reason": reason})

	func _on_rejected(offer: ParkourStationOffer, reason: StringName) -> void:
		rejected.append({"offer": offer, "reason": reason})

	func _on_bounce() -> void:
		bounces += 1


func _attach_event_log(
	interactor: InteractorScript,
	trampoline: ParkourTrampoline = null
) -> _EventLog:
	return _EventLog.new(interactor, trampoline)


func _reset_bare(character: ShCharacter3D, position: Vector3) -> void:
	character.reset_to(Transform3D(Basis.IDENTITY, position))


func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", message)
	else:
		_failures += 1
		printerr("[FAIL] ", message)
