extends "res://tests/sandboxed_test.gd"

const VIEW_SCRIPT = preload("res://ui/menu/atlas/my_worlds/my_worlds_view.gd")
const VIEW_SCENE = preload("res://ui/menu/atlas/my_worlds/my_worlds_view.tscn")
const MENU_TOUCH_POINTER = preload("res://ui/hud/menu_touch_pointer.gd")

const WORLD_A := "5a79e249-d06d-4dfd-9754-e4d8db04b05f"
const WORLD_B := "94a38c56-c848-4f4b-b1a4-9ed74a47a6ed"
const WORLD_C := "25cf3996-49d4-48e0-9b4d-81b3f99477e8"

var _failures := 0
var _open_requests: Array[String] = []
var _rename_requests: Array[Dictionary] = []
var _create_requests: Array[Dictionary] = []
var _back_requests := 0
var _retry_requests := 0
var _touch_pointer := MENU_TOUCH_POINTER.new()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var view := VIEW_SCENE.instantiate() as Control
	root.add_child(view)
	await process_frame
	view.create_world_requested.connect(_on_create_requested)
	view.rename_world_requested.connect(_on_rename_requested)
	view.open_world_requested.connect(_on_open_requested)
	view.back_requested.connect(_on_back_requested)
	view.retry_requested.connect(_on_retry_requested)

	var options: Array[Dictionary] = [
		{
			"id": 0,
			"label": "Small",
			"description": "A quieter starter area.",
			"width_m": 64,
			"depth_m": 64,
			"is_default": true,
		},
		{
			"id": 1,
			"label": "Standard",
			"description": "More room to wander.",
			"width_m": 128,
			"depth_m": 128,
			"is_default": false,
		},
	]
	view.set_template_options(options)
	var entry_a: VIEW_SCRIPT.EntrySummary = _entry(WORLD_A, "Willow Bend", "64 × 64 m", "Woodland", "", true, true)
	var entry_b: VIEW_SCRIPT.EntrySummary = _entry(WORLD_B, "Old Orchard", "128 × 128 m", "Woodland", "", true, true)
	var entry_c: VIEW_SCRIPT.EntrySummary = _entry(
		WORLD_C, "Damaged Map", "", "", "This world uses an unsupported format.", false, true
	)
	var entries: Array[VIEW_SCRIPT.EntrySummary] = [entry_a, entry_b, entry_c]
	view.set_world_entries(entries)
	await process_frame
	_check(view.library_state == VIEW_SCRIPT.LibraryState.READY, "The view should show a ready local library.")
	_check(view.selected_world_id == WORLD_A, "The first local world should become the initial selection.")
	_check(view.find_child("PreviewUnavailable", true, false) != null,
		"An unavailable environment should use a neutral preview tile.")
	_check(view.find_child("WorldStatus", true, false) != null,
		"An unavailable world should explain its compatibility status.")
	_check(view.get_node("LibraryPanel/LibraryShell/Header/CreateWorldButton").visible,
		"A non-empty library should offer Create in its header.")

	view.focus_stable_key("entry:%s:play" % WORLD_B)
	await process_frame
	_check(_focused_key() == "entry:%s:play" % WORLD_B,
		"The view should expose stable focus keys for world actions.")
	_check(view.selected_world_id == WORLD_B, "Focusing a world action should select its UUID.")
	var reordered: Array[VIEW_SCRIPT.EntrySummary] = [entry_c, entry_b, entry_a]
	view.set_world_entries(reordered)
	await process_frame
	_check(view.selected_world_id == WORLD_B, "Selection should stay with the same UUID after entries reorder.")
	_check(_focused_key() == "entry:%s:play" % WORLD_B,
		"Focus should stay on the same UUID and action after entries reorder.")
	_check(_entry_button(view, WORLD_C, "play").disabled,
		"An incompatible world must not expose an enabled Play action.")
	_check(_entry_button(view, WORLD_C, "rename").disabled == false,
		"A readable local name may still be renamed when Play is unavailable.")

	_entry_button(view, WORLD_B, "play").emit_signal("pressed")
	await process_frame
	_check(_open_requests == [WORLD_B], "Play should dispatch only the selected stable world UUID.")
	_check(view.find_child("Preview", true, false) != null,
		"A valid world with no saved image should use the bundled Woodland preview.")

	view.set_discovery_unavailable("The local library could not be read.")
	await process_frame
	_check(view.library_state == VIEW_SCRIPT.LibraryState.UNAVAILABLE,
		"The view should expose an unavailable discovery state.")
	_check(view.get_node("LibraryPanel/LibraryShell/LibraryStatus").text.contains("could not be read"),
		"The unavailable state should explain the problem in the shared status label.")
	var retry := view.find_child("RetryButton", true, false) as Button
	_check(retry != null and retry.visible, "An unavailable library should offer Retry.")
	if retry != null:
		retry.emit_signal("pressed")
	_check(_retry_requests == 1, "Retry should dispatch to the host.")
	view.set_library_loading("Scanning local worlds…")
	await process_frame
	_check(view.get_node("LibraryPanel/LibraryShell/LibraryStatus").text == "Scanning local worlds…",
		"Discovery should use the same status label without accumulating cards.")
	_check(view.find_child("DiscoveringWorlds", true, false) == null,
		"Discovery should not create duplicate status panels.")

	view.set_world_entries(reordered)
	await process_frame
	var rename_b := _entry_button(view, WORLD_B, "rename")
	rename_b.grab_focus()
	await process_frame
	rename_b.emit_signal("pressed")
	await process_frame
	var dialog := view.get_node("NameDialog") as Control
	var name_edit := dialog.find_child("WorldNameInput", true, false) as LineEdit
	var submit := dialog.find_child("SubmitButton", true, false) as Button
	var cancel := dialog.find_child("CancelButton", true, false) as Button
	_check(dialog.visible and name_edit != null and name_edit.has_focus(),
		"Rename should open with the name input focused.")
	_check(dialog.find_child("TemplateChoiceSection", true, false).visible == false,
		"Rename should not offer template creation choices.")
	if name_edit != null and submit != null:
		name_edit.text = "   "
		submit.emit_signal("pressed")
		await process_frame
		_check(_rename_requests.is_empty(), "A whitespace-only name must stay in the form for correction.")
		_check(name_edit.has_focus(), "Name validation should return focus to the input.")
		_check(dialog.find_child("FormStatus", true, false).text.contains("Enter a name"),
			"The form should explain its local empty-name check.")
		name_edit.text = "Old Orchard Lane"
		submit.emit_signal("pressed")
		await process_frame
		_check(_rename_requests.size() == 1 and _rename_requests[0]["world_id"] == WORLD_B,
			"Rename should dispatch the stable UUID and trimmed name.")
		_check(_rename_requests[0]["name"] == "Old Orchard Lane",
			"Rename should trim the entered display name before dispatch.")
		_check(dialog.find_child("FormStatus", true, false).text == "Saving…",
			"A pending name operation should show its busy state.")
		_check(submit.disabled and cancel.disabled,
			"A pending operation should block resubmission and cancellation buttons.")
		var cancel_event := InputEventAction.new()
		cancel_event.action = &"ui_cancel"
		cancel_event.pressed = true
		view.call("_unhandled_input", cancel_event)
		_check(dialog.visible, "Escape must not dismiss a pending form submission.")
		view.set_name_submission_state(false, "The world changed. Refresh and try again.")
		await process_frame
		_check(not submit.disabled, "A validation response should allow the form to be resubmitted.")
		_check(dialog.find_child("FormStatus", true, false).text == "The world changed. Refresh and try again.",
			"The form should show the host validation message.")
		name_edit.text = "Old Orchard Path"
		submit.emit_signal("pressed")
		await process_frame
		_check(_rename_requests.size() == 2 and _rename_requests[1]["world_id"] == WORLD_B,
			"The same UUID should be submitted again after correcting a validation error.")
		view.complete_name_submission(WORLD_B)
		await process_frame
		_check(not dialog.visible, "A completed rename should close the form.")
		_check(_focused_key() == "entry:%s:play" % WORLD_B,
			"A completed rename should return focus to the same world's Play action.")
	else:
		_check(false, "The rename form should expose its input and actions.")

	entry_b.display_name = "Old Orchard Path"
	view.set_world_entries(reordered)
	await process_frame
	rename_b = _entry_button(view, WORLD_B, "rename")
	rename_b.grab_focus()
	await process_frame
	rename_b.emit_signal("pressed")
	await process_frame
	view.call("_on_back_pressed")
	await process_frame
	_check(not dialog.visible, "Back should cancel an open form.")
	_check(_focused_key() == "entry:%s:rename" % WORLD_B,
		"Cancelling should restore focus to the rename action that opened the form.")

	var back := view.find_child("BackButton", true, false) as Button
	if back != null:
		back.emit_signal("pressed")
	_check(_back_requests == 1, "Back from the library should return to the Atlas host.")

	var no_entries: Array[VIEW_SCRIPT.EntrySummary] = []
	view.set_world_entries(no_entries)
	await process_frame
	var header_create := view.get_node("LibraryPanel/LibraryShell/Header/CreateWorldButton") as Button
	var empty_create := view.find_child("EmptyCreateButton", true, false) as Button
	_check(not header_create.visible and empty_create != null and empty_create.visible,
		"The empty library should show one Create action in its empty state.")
	_check(view.find_child("EmptyTitle", true, false).text == "Your local atlas is ready.",
		"The empty state should be distinct from discovery failure.")

	root.size = Vector2i(844, 390)
	await process_frame
	if empty_create != null:
		await _tap_with_raw_touch(root, empty_create)
	_check(dialog.visible, "A raw landscape touch should open the create form through the menu pointer adapter.")
	var template_0 := dialog.find_child("TemplateSize_0", true, false) as Button
	var template_1 := dialog.find_child("TemplateSize_1", true, false) as Button
	var description := dialog.find_child("TemplateDescription", true, false) as Label
	_check(dialog.find_child("DialogTitle", true, false).text == "Create a world",
		"The creation form should show its action title.")
	_check(dialog.find_child("TemplateName", true, false).text == "Woodland Starter",
		"The starter form should identify the approved template.")
	_check(template_0 != null and template_1 != null,
		"Template metadata should produce two independently selectable starter sizes.")
	if description != null:
		_check(description.text.contains("64 × 64 m"),
			"The default size description should render template-provided dimensions.")
	if template_1 != null:
		await _tap_with_raw_touch(root, template_1)
		_check(description.text.contains("128 × 128 m"),
			"Selecting the standard size should show its template-provided dimensions.")
	if name_edit != null and submit != null:
		name_edit.text = "Willow Creek"
		await _tap_with_raw_touch(root, submit)
		_check(_create_requests.size() == 1 and _create_requests[0]["size_id"] == 1,
			"Creation should dispatch the selected template ID, never a guessed scene path.")
		_check(_create_requests[0]["name"] == "Willow Creek",
			"Creation should dispatch its trimmed display name.")
		_check(dialog.find_child("FormStatus", true, false).text == "Saving…",
			"Creation should visibly report its pending save.")
		_check(submit.disabled and cancel.disabled,
			"A pending create should disable repeat submit and cancel.")
		view.set_name_submission_state(false, "The world changed. Refresh and try again.")
		await process_frame
		name_edit.text = "Willow Creek Two"
		submit.emit_signal("pressed")
		await process_frame
		_check(_create_requests.size() == 2 and _create_requests[1]["size_id"] == 1,
			"Creation should be resubmittable after host validation without changing the selected size.")
		view.complete_name_submission(WORLD_C)
		await process_frame
		var created := _entry(WORLD_C, "Willow Creek Two", "128 × 128 m", "Woodland", "", true, true)
		var created_entries: Array[VIEW_SCRIPT.EntrySummary] = [created, entry_b, entry_a]
		view.set_world_entries(created_entries)
		await process_frame
		_check(_focused_key() == "entry:%s:play" % WORLD_C,
			"The created UUID should receive focus when its summary arrives later.")
		_check(empty_create.size.y >= 68 and submit.size.y >= 68,
			"Create and submit tap targets should stay comfortably tall on compact landscape.")
	else:
		_check(false, "The create form should expose its input and actions.")

	view.free()
	await process_frame
	if _failures > 0:
		quit(1)
	else:
		print("PASS: My Worlds discovery, template choices, local entry states, stable focus, validation, retry, and raw touch form flow")
		quit(0)


func _entry(
	world_id: String,
	name: String,
	bounds: String,
	environment: String,
	status: String,
	can_open: bool,
	can_rename: bool
) -> VIEW_SCRIPT.EntrySummary:
	var entry := VIEW_SCRIPT.EntrySummary.new()
	entry.world_id = world_id
	entry.display_name = name
	entry.bounds_text = bounds
	entry.environment_text = environment
	entry.status_text = status
	entry.can_open = can_open
	entry.can_rename = can_rename
	return entry


func _entry_button(view: Control, world_id: String, action: String) -> Button:
	var rows: Dictionary = view.get("_row_controls")
	if not rows.has(world_id):
		return null
	var controls: Dictionary = rows[world_id]
	return controls.get(action) as Button


func _focused_key() -> String:
	var owner := root.gui_get_focus_owner()
	if owner == null or not owner.has_meta("my_worlds_focus_key"):
		return ""
	return str(owner.get_meta("my_worlds_focus_key"))


func _tap_with_raw_touch(viewport: Viewport, control: Control) -> void:
	var position := control.get_global_rect().get_center()
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.position = position
	press.pressed = true
	_touch_pointer.forward(viewport, press)
	await process_frame
	var release := InputEventScreenTouch.new()
	release.index = 0
	release.position = position
	release.pressed = false
	_touch_pointer.forward(viewport, release)
	await process_frame


func _on_create_requested(world_name: String, size_id: int) -> void:
	_create_requests.append({"name": world_name, "size_id": size_id})


func _on_rename_requested(world_id: String, world_name: String) -> void:
	_rename_requests.append({"world_id": world_id, "name": world_name})


func _on_open_requested(world_id: String) -> void:
	_open_requests.append(world_id)


func _on_back_requested() -> void:
	_back_requests += 1


func _on_retry_requested() -> void:
	_retry_requests += 1


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAIL: %s" % message)
