extends "res://tests/sandboxed_test.gd"
## Normal play hides LAN. The title's developer setting enables it for this session.

const Options := preload("res://ui/menu/options/options.tscn")
const Journal := preload("res://ui/menu/journal/pause_journal.gd")
const Atlas := preload("res://ui/menu/atlas/atlas_preview.tscn")
var _failures := 0

func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, description: String) -> void:
	if condition:
		print("[PASS] ", description)
	else:
		_failures += 1
		printerr("[FAIL] ", description)


func _run() -> void:
	var policy := root.get_node("DeveloperConsolePolicy")
	var lan := root.get_node("ColonyLan")
	_check(not bool(policy.call("is_lan_enabled")), "LAN starts disabled")
	_check(not bool(policy.call("set_lan_enabled", true)), "Developer unlock is required")
	_check(int(lan.call("host")) == ERR_UNAVAILABLE, "Hosting is denied when LAN is disabled")
	_check(int(lan.call("join_by_ip", "127.0.0.1")) == ERR_UNAVAILABLE, "Joining is denied when LAN is disabled")
	_check(int(lan.call("open_to_lan")) == ERR_UNAVAILABLE, "Opening a level to LAN is denied")
	for compact in [false, true]:
		root.size = Vector2i(844, 390) if compact else Vector2i(1280, 720)
		var options = Options.instantiate()
		options.compact = compact
		root.add_child(options)
		await process_frame
		_check(options.find_child("DeveloperSectionButton", true, false) == null,
			"Developer settings stay hidden before unlock")
		options.queue_free()
		await process_frame
	for _press in 3:
		policy.call("record_title_berry_press")
	_check(not bool(policy.call("is_lan_enabled")), "Developer unlock leaves LAN off")
	for compact in [false, true]:
		root.size = Vector2i(844, 390) if compact else Vector2i(1280, 720)
		var options = Options.instantiate()
		options.compact = compact
		root.add_child(options)
		await process_frame
		await process_frame
		var tab := options.find_child("DeveloperSectionButton", true, false) as Button
		var toggle := options.find_child("LanEnabledToggle", true, false) as Button
		_check(tab != null and toggle != null and not toggle.button_pressed, "Title offers an off-by-default LAN toggle")
		if tab != null and toggle != null:
			await _click_control(tab, compact)
			_check(toggle.is_visible_in_tree(), "Developer tab opens the LAN page")
			await _click_control(toggle, compact)
			_check(bool(policy.call("is_lan_enabled")), "Title toggle enables LAN")
			var journal := Journal.new()
			journal.configure(compact)
			root.add_child(journal)
			journal.set_colony_lan_details({"role": &"solo", "available": true, "region_name": "Rooftop Gym"})
			var hosting := journal.find_child("LanAccessButton", true, false) as Button
			_check(hosting != null and hosting.visible, "Hosting is available after LAN opt-in")
			journal.queue_free()
			await process_frame
			var atlas := Atlas.instantiate() as Control
			root.add_child(atlas)
			await process_frame
			var join := atlas.find_child("JoinByIPButton", true, false) as Button
			_check(join != null and join.visible, "Atlas shows Join by IP after LAN opt-in")
			atlas.queue_free()
			await process_frame
			await _click_control(toggle, compact)
			_check(not bool(policy.call("is_lan_enabled")), "Title toggle disables LAN")
		options.queue_free()
		await process_frame
		var pause = preload("res://ui/menu/options/options_content.gd").new()
		pause.host = preload("res://ui/menu/options/options_content.gd").Host.PAUSE
		pause.compact = compact
		root.add_child(pause)
		_check(pause.find_child("LanEnabledToggle", true, false) == null, "Pause settings omit the LAN toggle")
		pause.queue_free()
		var journal := Journal.new()
		journal.configure(compact)
		root.add_child(journal)
		journal.set_colony_lan_details({"role": &"solo", "available": true, "region_name": "Rooftop Gym"})
		var hosting := journal.find_child("LanAccessButton", true, false) as Button
		_check(hosting != null and not hosting.visible, "Normal journal hides hosting")
		journal.queue_free()
		var atlas := Atlas.instantiate() as Control
		root.add_child(atlas)
		await process_frame
		var join := atlas.find_child("JoinByIPButton", true, false) as Button
		_check(join != null and not join.visible, "Normal Atlas hides Join by IP")
		atlas.queue_free()
		await process_frame
	print("LAN developer gate: %d failures" % _failures)
	quit(1 if _failures else 0)


func _click_control(control: Control, touch: bool) -> void:
	var position := control.get_global_transform_with_canvas() * (control.size * 0.5)
	_check(control.is_visible_in_tree() and root.get_visible_rect().has_point(position),
		"Control is visible within the viewport: " + control.name)
	if touch:
		for pressed in [true, false]:
			var event := InputEventScreenTouch.new()
			event.index = 1
			event.position = position
			event.pressed = pressed
			root.push_input(event, true)
	else:
		for pressed in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
			event.position = position
			event.global_position = position
			event.pressed = pressed
			root.push_input(event, true)
	await process_frame
