extends "res://tests/sandboxed_test.gd"

## Exercises Chibi's game-owned editor adapter against the real portable shell
## and test doubles for the loader and authored edit authority seams.

const WorldClockScript := preload("res://features/world_time/world_clock.gd")

var _passed := 0
var _failed := 0


class FakeEditPort:
	extends WorldDesignerEditPort

	signal release_prepare
	signal release_inverse
	signal release_plan
	signal plan_started

	var hold_prepare := false
	var hold_inverse := false
	var hold_plan := false
	var revision := 1
	var next_token := 1
	var next_receipt := 100
	var preview_tokens: Array[int] = []
	var prepared_tokens: Array[int] = []
	var applied_tokens: Array[int] = []
	var cancelled_tokens: Array[int] = []
	var inverse_receipts: Array[int] = []
	var planning_intents: Array[Variant] = []


	func workspace_stamp() -> WorldAuthoringEdits.Stamp:
		return WorldAuthoringEdits.Stamp.new(&"fixture-world", 1, &"fixture-base", revision)


	func preview(
		_intent: WorldAuthoringEdits.MovePlacement,
		expected: WorldAuthoringEdits.Stamp,
		_authority: RefCounted
	) -> WorldDesignerEditResult:
		if expected.sequence != revision:
			return WorldDesignerEditResult.failure(&"stale", "Workspace stamp changed.")
		var token := next_token
		next_token += 1
		preview_tokens.append(token)
		return WorldDesignerEditResult.success("Preview accepted.", token, -1, "Move placement")


	func prepare_preview(token: int, _authority: RefCounted) -> WorldDesignerEditResult:
		prepared_tokens.append(token)
		if hold_prepare:
			await release_prepare
		return WorldDesignerEditResult.success("Preview is ready.", token)


	func preview_intent_async(
		intent: Variant,
		_expected: WorldAuthoringEdits.Stamp,
		_authority: RefCounted
	) -> WorldDesignerEditResult:
		planning_intents.append(intent)
		if hold_plan:
			plan_started.emit()
			await release_plan
		var token := next_token
		next_token += 1
		preview_tokens.append(token)
		return WorldDesignerEditResult.success("Preview accepted.", token, -1, "Water edit")


	func apply(
		token: int, expected: WorldAuthoringEdits.Stamp, _authority: RefCounted
	) -> WorldDesignerEditResult:
		if expected.sequence != revision:
			return WorldDesignerEditResult.failure(&"stale", "Workspace stamp changed.")
		applied_tokens.append(token)
		revision += 1
		var receipt := next_receipt
		next_receipt += 1
		return WorldDesignerEditResult.success("Placement moved.", -1, receipt, "Move placement")


	func cancel_preview(token: int, _authority: RefCounted) -> void:
		cancelled_tokens.append(token)


	func apply_inverse(
		receipt_id: int, expected: WorldAuthoringEdits.Stamp, _authority: RefCounted
	) -> WorldDesignerEditResult:
		if hold_inverse:
			await release_inverse
		if expected.sequence != revision:
			return WorldDesignerEditResult.failure(&"stale", "Workspace stamp changed.")
		inverse_receipts.append(receipt_id)
		revision += 1
		var inverse := next_receipt
		next_receipt += 1
		return WorldDesignerEditResult.success("History operation applied.", -1, inverse, "Move placement")


class FakeTool:
	extends ShWorldEditorTool

	func start_preview(payload: WorldAuthoringEdits.MovePlacement) -> void:
		request_operation(ShWorldEditorOperation.preview(payload))


	func start_apply() -> void:
		request_operation(ShWorldEditorOperation.apply(null))


	func start_typed_preview(payload: Variant) -> void:
		request_operation(ShWorldEditorOperation.preview(payload))


class FakeHUD:
	extends Node

	var designer_entry: Callable

	func bind_world_designer_entry(entry: Callable) -> void:
		designer_entry = entry


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("[PASS] ", description)
	else:
		_failed += 1
		printerr("[FAIL] ", description)


func _run() -> void:
	var clock := root.get_node_or_null(^"WorldClock") as WorldClockScript
	if clock == null:
		_check(false, "WorldClock autoload is available")
		quit(1)
		return

	var old_scene := current_scene
	var old_clock := {
		"running": clock.running,
		"minutes": clock.world_minutes,
		"moon": clock.moon_phase,
		"day_length": clock.day_length_minutes,
		"presentation_hour": clock.presentation_time_of_day,
		"presentation_phase": clock.presentation_moon_phase,
		"presentation_frozen": clock.is_presentation_time_frozen(),
		"presentation_multiplayer": clock._presentation_multiplayer_active,
	}
	clock.set_presentation_multiplayer_active(false)
	clock.running = false
	clock.world_minutes = 720.0
	clock.day_length_minutes = 16.0
	clock.moon_phase = 0.25
	clock.reset_presentation_overrides()
	clock.set_presentation_time(23.5)
	clock.set_presentation_moon_phase(0.75)

	var events: Array[String] = []
	var streamed_focus: Array[Vector3] = []
	var state := {
		"entry_reason": "",
		"active_reason": "",
		"write_reason": "",
		"modal": false,
		"handles_back": false,
		"focus_result": ShWorldEditorFocusResult.hit(Vector3(4.0, 1.5, 4.0)),
	}

	var world_root := Node3D.new()
	world_root.name = "DesignerAdapterTestWorld"
	world_root.add_to_group(WorldClockScript.LEVEL_GROUP)
	root.add_child(world_root)
	current_scene = world_root

	var runner := Node3D.new()
	runner.name = "Chibi"
	runner.position = Vector3(4.0, 1.5, 4.0)
	world_root.add_child(runner)
	var gameplay_camera := Camera3D.new()
	gameplay_camera.name = "GameplayCamera"
	runner.add_child(gameplay_camera)
	gameplay_camera.make_current()

	var sky := WorldSky.new()
	sky.follow_world_clock = true
	world_root.add_child(sky)

	var hud_layer := CanvasLayer.new()
	root.add_child(hud_layer)
	var hud_root := Control.new()
	hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_layer.add_child(hud_root)
	var focus_button := Button.new()
	focus_button.text = "Gameplay HUD Focus"
	focus_button.focus_mode = Control.FOCUS_ALL
	hud_root.add_child(focus_button)
	focus_button.grab_focus()
	await process_frame

	var context := WorldDesignerContext.new()
	context.world_root = world_root
	context.runner = runner
	context.sky = sky
	context.focus_query = func(_screen_position: Vector2) -> ShWorldEditorFocusResult:
		return state["focus_result"] as ShWorldEditorFocusResult
	context.runner_position_query = func() -> Vector3:
		return runner.global_position
	context.set_streaming_focus = func(position: Vector3) -> void:
		streamed_focus.append(position)
		events.append("focus_runner" if position.is_equal_approx(runner.global_position) else "focus_far")
	context.restore_runner_streaming_focus = func() -> void:
		streamed_focus.append(runner.global_position)
		events.append("focus_runner")
	context.retain_runner_support = func(position: Vector3) -> Variant:
		events.append("retain_support")
		return &"runner_cell"
	context.release_runner_support = func(_lease: Variant) -> void:
		events.append("release_support")
	context.entry_denial_reason = func() -> String:
		return str(state["entry_reason"])
	context.active_denial_reason = func() -> String:
		return str(state["active_reason"])
	context.write_denial_reason = func(_action: StringName) -> String:
		return str(state["write_reason"])
	context.set_world_modal = func(active: bool, handles_system_back: bool) -> void:
		state["modal"] = active
		state["handles_back"] = handles_system_back
		events.append("modal_on" if active else "modal_off")
		hud_root.visible = not active
		if not active:
			focus_button.grab_focus.call_deferred()
	context.guard_system_back = func() -> void:
		events.append("back_guard")
	context.clear_gameplay_input = func() -> void:
		events.append("clear_input")

	var host := WorldDesignerHost.new()
	host.name = "WorldDesignerHost"
	world_root.add_child(host)
	host.bind(context)
	var fake_hud := FakeHUD.new()
	root.add_child(fake_hud)
	_check(host.bind_hud(fake_hud) and fake_hud.designer_entry.is_valid(),
		"The host binds its console entry through the HUD handoff")

	state["entry_reason"] = "Enable developer mode first."
	var denied_entry: ShConsoleResult = await fake_hud.designer_entry.call()
	_check(not denied_entry.succeeded and not bool(state["modal"]),
		"Entry rechecks world policy and leaves the HUD untouched when denied")
	state["entry_reason"] = ""

	var initial_clock_minutes := clock.world_minutes
	var initial_world_presentation := clock.presentation_time_of_day
	var initial_phase_presentation := clock.presentation_moon_phase
	var open_result: ShConsoleResult = await fake_hud.designer_entry.call()
	var editor := world_root.get_node_or_null(^"ShWorldEditorSession") as ShWorldEditorSession
	_check(open_result.succeeded and editor != null and editor.is_open,
		"The read-only curated preview opens the real editor shell")
	_check(bool(state["modal"]) and bool(state["handles_back"])
		and gameplay_camera.current == false and editor.camera.current,
		"The editor takes camera and modal input after saving gameplay state")
	_check(is_equal_approx(sky.displayed_hour(), initial_world_presentation),
		"Lighting preview starts from the current WorldClock presentation hour")
	_check(is_equal_approx(clock.presentation_moon_phase, initial_phase_presentation),
		"Lighting preview keeps the current presentation moon phase available")

	var readonly_tool := FakeTool.new()
	_check(not editor.set_active_tool(readonly_tool),
		"A curated preview rejects a write tool when no authority is bound")

	var rig := editor.get_node(^"CameraRig") as ShWorldEditorCameraRig
	var runner_position := runner.global_position
	state["focus_result"] = ShWorldEditorFocusResult.miss("No ready surface.")
	var miss := editor.focus_at_screen_position(Vector2(640.0, 360.0))
	_check(miss.status == ShWorldEditorFocusResult.Status.MISS
		and rig.focus_point.is_equal_approx(runner_position),
		"A focus miss leaves the editor camera pivot unchanged")
	var far_focus := Vector3(145.25, 8.4, -12.5)
	state["focus_result"] = ShWorldEditorFocusResult.hit(far_focus)
	var hit := editor.focus_at_screen_position(Vector2(640.0, 360.0))
	_check(hit.status == ShWorldEditorFocusResult.Status.HIT
		and streamed_focus.back().is_equal_approx(far_focus),
		"A ready camera focus changes world streaming interest")
	_check(runner.global_position.is_equal_approx(runner_position),
		"Camera navigation never moves Chibi")
	_check(editor.toggle_top_view() and editor.toggle_top_view() == false,
		"Top view toggles and restores the preceding orbit")
	_check(editor.return_to_runner() and rig.focus_point.is_equal_approx(runner_position),
		"Return to Chibi focuses the camera without moving the actor")

	var sky_hour_before_slider := sky.displayed_hour()
	editor.lighting_hour_changed.emit(22.25)
	_check(is_equal_approx(sky.displayed_hour(), 22.25),
		"The slider updates only the local WorldSky preview")
	var minutes_before_preview_advance := clock.world_minutes
	editor.lighting_playback_changed.emit(true)
	host._advance_lighting_preview(40.0)
	_check(is_equal_approx(sky.displayed_hour(), 23.25)
		and is_equal_approx(clock.world_minutes, minutes_before_preview_advance),
		"Play advances local preview time without mutating simulation minutes")
	editor.lighting_playback_changed.emit(false)
	var paused_hour := sky.displayed_hour()
	host._advance_lighting_preview(40.0)
	_check(is_equal_approx(sky.displayed_hour(), paused_hour),
		"Pause holds the local preview hour")
	_check(is_equal_approx(clock.presentation_time_of_day, initial_world_presentation)
		and is_equal_approx(clock.presentation_moon_phase, initial_phase_presentation),
		"Slider, Play and Pause preserve the underlying presentation override")
	clock.running = true
	await create_timer(0.2).timeout
	_check(clock.world_minutes > initial_clock_minutes,
		"The authoritative world clock continues ticking during a lighting preview")
	var day_events: Array[int] = []
	clock.day_started.connect(func(day: int) -> void: day_events.append(day))
	var close_begin := events.size()
	editor.close(&"system_back")
	await process_frame
	var close_events: Array[String] = events.slice(close_begin)
	_check(not host.is_open() and not bool(state["modal"]),
		"Back closes Designer and restores the modal HUD")
	_check(close_events.find("focus_runner") < close_events.find("release_support")
		and close_events.find("release_support") < close_events.find("clear_input")
		and close_events.find("clear_input") < close_events.find("modal_off"),
		"Exit restores runner interest before releasing support and input guards")
	_check(close_events.find("back_guard") >= 0
		and close_events.find("back_guard") < close_events.find("modal_off"),
		"Native Back arms the duplicate guard before releasing the modal")
	_check(gameplay_camera.current and root.get_viewport().gui_get_focus_owner() == focus_button,
		"Exit restores gameplay camera and HUD focus")
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE,
		"Exit restores the pointer mode captured at entry")
	_check(is_equal_approx(sky.displayed_hour(), clock.presentation_time_of_day)
		and is_equal_approx(clock.presentation_moon_phase, initial_phase_presentation),
		"Exit reveals the current underlying WorldClock presentation")
	_check(day_events.is_empty(), "Lighting preview causes no authoritative day event")

	var port := FakeEditPort.new()
	context.edit_port = port
	context.authority_context = RefCounted.new()
	state["write_reason"] = ""
	var prepared_feedback := {"count": 0, "before_apply": false, "token": -1}
	host.edit_preview_ready.connect(func(result: WorldDesignerEditResult) -> void:
		if int(prepared_feedback.count) == 0:
			prepared_feedback.before_apply = port.applied_tokens.is_empty()
			prepared_feedback.token = result.token
		prepared_feedback.count = int(prepared_feedback.count) + 1
	)
	var writable_entry: ShConsoleResult = await fake_hud.designer_entry.call()
	editor = world_root.get_node(^"ShWorldEditorSession") as ShWorldEditorSession
	_check(writable_entry.succeeded and editor != null and editor.is_open,
		"A new authorized working copy opens with the same scene-scoped shell")
	var tool := FakeTool.new()
	_check(editor.set_active_tool(tool), "The host enables tools when policy and authority are present")

	port.hold_prepare = true
	tool.start_preview(WorldAuthoringEdits.MovePlacement.new(&"fixture-placement", Vector3.ZERO))
	await process_frame
	var fast_token: int = int(port.preview_tokens.back())
	tool.start_apply()
	_check(port.applied_tokens.is_empty(),
		"Release during prepare queues Apply without committing before readiness")
	port.hold_prepare = false
	port.release_prepare.emit()
	await _wait_frames(3)
	_check(port.applied_tokens == [fast_token],
		"The queued Apply consumes the same token after prepare completes")
	_check(int(prepared_feedback.count) == 1 and bool(prepared_feedback.before_apply)
		and int(prepared_feedback.token) == fast_token,
		"Prepared preview feedback emits once with its token before queued Apply")
	_check(not editor.toolbar.undo_button.disabled,
		"A committed transaction enables host history")

	var first_receipt := port.next_receipt - 1
	editor.undo_requested.emit()
	await _wait_frames(3)
	_check(not port.inverse_receipts.is_empty() and port.inverse_receipts.back() == first_receipt,
		"Undo sends the committed receipt to the injected authority")
	_check(not editor.toolbar.redo_button.disabled,
		"Undo enables redo from the authority's inverse receipt")
	var inverse_receipt := port.next_receipt - 1
	editor.redo_requested.emit()
	await _wait_frames(3)
	_check(port.inverse_receipts.back() == inverse_receipt,
		"Redo applies the receipt returned by Undo")

	port.hold_inverse = true
	var inverse_count_before_cancel := port.inverse_receipts.size()
	editor.undo_requested.emit()
	await process_frame
	var history_generation := host._edit_generation
	tool.request_operation(ShWorldEditorOperation.cancel(null, &"cancel_without_preview"))
	await process_frame
	_check(host._edit_stage == &"history" and host._edit_generation == history_generation,
		"A tokenless tool Cancel leaves an in-flight inverse transaction alone")
	port.hold_inverse = false
	port.release_inverse.emit()
	await _wait_frames(3)
	_check(port.inverse_receipts.size() == inverse_count_before_cancel + 1,
		"The inverse transaction completes after a tokenless tool Cancel")

	port.hold_prepare = true
	tool.start_preview(WorldAuthoringEdits.MovePlacement.new(&"cancel-before-ready", Vector3.ZERO))
	await process_frame
	var cancelled_token: int = int(port.preview_tokens.back())
	var applies_before_cancel := port.applied_tokens.size()
	tool.cancel(&"multitouch")
	_check(port.cancelled_tokens.has(cancelled_token),
		"Two-finger interruption cancels the authority preview immediately")
	port.hold_prepare = false
	port.release_prepare.emit()
	await _wait_frames(3)
	_check(port.applied_tokens.size() == applies_before_cancel,
		"A cancelled prepare cannot apply after its async wait returns")

	port.hold_plan = true
	var token_count_before_plan := port.preview_tokens.size()
	var plan_started_state := {"started": false}
	port.plan_started.connect(func() -> void:
		plan_started_state.started = true
	)
	tool.start_typed_preview(RefCounted.new())
	await _wait_frames(1)
	_check(bool(plan_started_state.started),
		"The typed edit plan yields before workspace preview registration")
	tool.cancel(&"tool_switched")
	port.hold_plan = false
	port.release_plan.emit()
	await _wait_frames(3)
	var stale_plan_token := int(port.preview_tokens.back()) \
		if port.preview_tokens.size() > token_count_before_plan else -1
	_check(stale_plan_token >= 0 and port.cancelled_tokens.has(stale_plan_token)
		and host._active_preview_token < 0 and host._edit_stage == &"",
		"A late plan token is disposed when a tool switch supersedes planning")

	tool.start_preview(WorldAuthoringEdits.MovePlacement.new(&"revoked-before-apply", Vector3.ZERO))
	await _wait_frames(3)
	var revoked_token: int = int(port.preview_tokens.back())
	state["write_reason"] = "Write access was revoked."
	tool.start_apply()
	_check(not port.applied_tokens.has(revoked_token)
		and port.cancelled_tokens.has(revoked_token),
		"Apply rechecks write permission and cancels a revoked preview")
	state["write_reason"] = ""

	port.hold_prepare = true
	tool.start_preview(WorldAuthoringEdits.MovePlacement.new(&"close-before-ready", Vector3.ZERO))
	await process_frame
	var closing_token: int = int(port.preview_tokens.back())
	var result_count := {"count": 0}
	host.edit_result.connect(func(_result: WorldDesignerEditResult) -> void:
		result_count["count"] = int(result_count["count"]) + 1
	)
	var results_before_close := int(result_count["count"])
	var active_editor := editor
	active_editor.close(&"requested")
	_check(port.cancelled_tokens.has(closing_token),
		"Closing while prepare waits cancels its active token")
	port.hold_prepare = false
	port.release_prepare.emit()
	await _wait_frames(3)
	_check(int(result_count["count"]) == results_before_close and not host.is_open(),
		"Late prepare results cannot update a closed editor")

	state["active_reason"] = ""
	var takeover_entry: ShConsoleResult = await fake_hud.designer_entry.call()
	var takeover_editor := world_root.get_node(^"ShWorldEditorSession") as ShWorldEditorSession
	_check(takeover_entry.succeeded and takeover_editor != null and takeover_editor.is_open,
		"A new live session can open before a permission change")
	state["active_reason"] = "The authored world session ended."
	await process_frame
	_check(not host.is_open() and not bool(state["modal"]),
		"Losing active world access closes the editor and restores the HUD")
	_check(gameplay_camera.current,
		"Permission takeover restores the gameplay camera")
	var denied_after_world_loss: ShConsoleResult = await fake_hud.designer_entry.call()
	_check(not denied_after_world_loss.succeeded,
		"The HUD entry callback refuses a changed or unavailable world")

	state["active_reason"] = ""
	var replacement_entry: ShConsoleResult = await fake_hud.designer_entry.call()
	var replacement_editor := host.get_editor_session()
	var replacement_tool := FakeTool.new()
	_check(replacement_entry.succeeded and replacement_editor != null
		and replacement_editor.set_active_tool(replacement_tool),
		"A fresh editor can start before the workspace changes")
	replacement_tool.start_preview(WorldAuthoringEdits.MovePlacement.new(
		&"workspace-replacement-commit", Vector3.ZERO))
	await _wait_frames(3)
	replacement_tool.start_apply()
	await _wait_frames(3)
	_check(not host._undo_receipts.is_empty(),
		"A committed edit creates session-scoped history before replacement")
	port.hold_prepare = true
	replacement_tool.start_preview(WorldAuthoringEdits.MovePlacement.new(
		&"workspace-replacement-pending", Vector3.ZERO))
	await process_frame
	var replacement_pending_token: int = int(port.preview_tokens.back())
	var replacement_port := FakeEditPort.new()
	var replacement_authority := RefCounted.new()
	host.update_edit_binding(replacement_port, replacement_authority)
	_check(port.cancelled_tokens.has(replacement_pending_token)
		and host._edit_stage == &""
		and host._undo_receipts.is_empty() and host._redo_receipts.is_empty(),
		"Workspace replacement cancels its preview and clears stale history")
	port.hold_prepare = false
	port.release_prepare.emit()
	await _wait_frames(3)
	_check(host._undo_receipts.is_empty() and host.get_edit_port() == replacement_port,
		"A late result from the replaced workspace cannot restore old history")
	if replacement_editor != null:
		replacement_editor.close(&"requested")

	await _restore_test_state(
		clock, old_clock, old_scene, world_root, hud_layer, fake_hud
	)
	await process_frame
	await process_frame
	print("=== WORLD DESIGNER ADAPTER: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _wait_frames(count: int) -> void:
	for _frame in count:
		await process_frame


func _restore_test_state(
	clock: WorldClockScript,
	old_clock: Dictionary,
	old_scene: Node,
	world_root: Node3D,
	hud_layer: CanvasLayer,
	fake_hud: FakeHUD
) -> void:
	clock.running = false
	clock.world_minutes = float(old_clock.minutes)
	clock.moon_phase = float(old_clock.moon)
	clock.day_length_minutes = float(old_clock.day_length)
	clock.reset_presentation_overrides()
	if not bool(old_clock.presentation_multiplayer):
		if not is_equal_approx(float(old_clock.presentation_hour), clock.time_of_day):
			clock.set_presentation_time(float(old_clock.presentation_hour))
		if not is_equal_approx(float(old_clock.presentation_phase), clock.moon_phase):
			clock.set_presentation_moon_phase(float(old_clock.presentation_phase))
		if bool(old_clock.presentation_frozen):
			clock.freeze_presentation_time()
	clock.set_presentation_multiplayer_active(bool(old_clock.presentation_multiplayer))
	clock.running = bool(old_clock.running)
	current_scene = old_scene
	if is_instance_valid(fake_hud):
		fake_hud.queue_free()
	if is_instance_valid(hud_layer):
		hud_layer.queue_free()
	if is_instance_valid(world_root):
		world_root.queue_free()
