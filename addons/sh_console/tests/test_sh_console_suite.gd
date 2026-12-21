extends RefCounted
## Shared API suite. Entrypoint: res://addons/sh_console/tests/test_sh_console.gd.

class TestContext extends RefCounted:
	var permitted := true
	var guarded_calls := 0


var _checks := 0
var _failures := 0
var _tree: SceneTree
var _seen_results: Array[ShConsoleResult] = []


func run(tree: SceneTree) -> int:
	_tree = tree
	_checks = 0
	_failures = 0
	_seen_results.clear()
	_check_parser()
	await _check_registry_and_dispatch()
	await _check_panel()
	print("=== SH_CONSOLE API: %d checks, %d failures ===" % [_checks, _failures])
	return 1 if _failures > 0 else 0


func _check_parser() -> void:
	var parsed := ShConsoleParser.parse_line("  /Teleport 12 -8  ")
	_check(parsed.valid and parsed.command_name == &"teleport" and parsed.arguments == PackedStringArray(["12", "-8"]),
		"One leading slash and surrounding whitespace are accepted")

	parsed = ShConsoleParser.parse_line("ECHO \"two berries\" 'and leaves' escaped\\ space")
	_check(parsed.valid and parsed.command_name == &"echo"
		and parsed.arguments == PackedStringArray(["two berries", "and leaves", "escaped space"]),
		"Quoted and escaped arguments preserve their contents")

	parsed = ShConsoleParser.parse_line("echo \"\"")
	_check(parsed.valid and parsed.arguments == PackedStringArray([""]), "An explicitly empty quoted argument is retained")
	_check(not ShConsoleParser.parse_line("//echo hi").valid, "A second leading slash is rejected")
	_check(not ShConsoleParser.parse_line("echo \"unfinished").valid, "An unclosed quote is rejected")
	_check(not ShConsoleParser.parse_line("echo trailing\\").valid, "A trailing escape is rejected")
	_check(not ShConsoleParser.parse_line("/  ").valid, "A slash with no command is rejected")
	_check(not ShConsoleParser.parse_line("has/slash value").valid, "A slash inside the command name is rejected")


func _check_registry_and_dispatch() -> void:
	var registry := ShConsoleRegistry.new(4)
	registry.result_added.connect(_on_result_added)
	var context := TestContext.new()
	_check(registry.register_command(&"echo", _echo), "A permissionless command registers")
	_check(registry.register_command(&"guarded", _guarded, _permission, "/guarded", "Guarded example"),
		"A command with a permission callback registers")
	_check(registry.register_command(&"slow", _slow), "An asynchronous command registers")
	_check(registry.register_command(&"fail", _fail), "A failing command registers")
	_check(not registry.register_command(&"echo", _echo), "Duplicate command names are rejected")
	_check(not registry.register_command(&"Bad Name", _echo), "Invalid command names are rejected")
	var registered_names := registry.command_names()
	_check(registry.has_command(&"echo") and registered_names.size() == 4
		and String(registered_names[0]) == "echo" and String(registered_names[1]) == "fail"
		and String(registered_names[2]) == "guarded" and String(registered_names[3]) == "slow",
		"Commands are discoverable in sorted order: %s" % [registered_names])
	var details := registry.command_details(&"guarded")
	_check(details.get("usage", "") == "/guarded" and details.get("description", "") == "Guarded example",
		"Usage and description are available to a caller-built help view")

	var result := await registry.execute_line("/echo hello", context)
	_check(result.succeeded and result.message == "hello" and result.command_name == &"echo"
		and result.input_line == "/echo hello", "A permissionless command executes and keeps its submission")
	result = await registry.execute_line("/guarded", context)
	_check(result.succeeded and context.guarded_calls == 1, "An allowed command reaches its handler")
	context.permitted = false
	result = await registry.execute_line("/guarded", context)
	_check(not result.succeeded and result.message == "Not allowed in this context."
		and context.guarded_calls == 1, "A denied command reports the permission reason without running")
	context.permitted = true
	result = await registry.execute_line("/slow now", context)
	_check(result.succeeded and result.message == "finished: now", "An asynchronous handler is awaited")
	result = await registry.execute_line("/fail", context)
	_check(not result.succeeded and result.message == "The command chose to fail.", "Handler failures are returned")
	result = await registry.execute_line("/missing", context)
	_check(not result.succeeded and result.message == "Unknown command: missing", "Unknown commands fail with a useful message")
	result = await registry.execute_line("//echo no", context)
	_check(not result.succeeded and result.command_name == &"", "Malformed commands return a parse error")
	_check(_seen_results.size() == 7, "Each submission emits one result")
	_check(registry.get_log().size() == 4 and registry.get_log()[0].input_line == "/slow now"
		and registry.get_log()[3].input_line == "//echo no", "The bounded session log keeps recent results oldest first")
	var detached := registry.get_log()
	detached.clear()
	_check(registry.get_log().size() == 4, "The session log getter returns a detached array")
	_check(registry.unregister_command(&"echo") and not registry.has_command(&"echo"), "Commands can be removed")
	registry.clear_log()
	_check(registry.get_log().is_empty(), "Session results can be cleared")

	var no_history := ShConsoleRegistry.new(0)
	var zero_capacity_result := await no_history.execute_line("unknown")
	_check(not zero_capacity_result.succeeded and no_history.get_log().is_empty(),
		"Zero history capacity still returns and emits outcomes without storing them")


func _check_panel() -> void:
	var panel_scene := load("res://addons/sh_console/sh_console_panel.tscn") as PackedScene
	_check(panel_scene != null, "The optional panel scene loads")
	if panel_scene == null:
		return
	var panel := panel_scene.instantiate() as ShConsolePanel
	_tree.root.add_child(panel)
	var registry := ShConsoleRegistry.new()
	panel.bind_registry(registry)
	await _tree.process_frame
	_check(panel.is_node_ready(), "The panel is a ready Control that can bind a registry")
	panel.queue_free()
	await _tree.process_frame


func _echo(_context: Variant, arguments: PackedStringArray) -> ShConsoleResult:
	return ShConsoleResult.success(" ".join(arguments))


func _permission(context: Variant, _command: StringName, _arguments: PackedStringArray) -> ShConsolePermissionResult:
	var test_context := context as TestContext
	if test_context == null or not test_context.permitted:
		return ShConsolePermissionResult.deny("Not allowed in this context.")
	return ShConsolePermissionResult.allow()


func _guarded(context: Variant, _arguments: PackedStringArray) -> ShConsoleResult:
	var test_context := context as TestContext
	if test_context != null:
		test_context.guarded_calls += 1
	return ShConsoleResult.success("ran")


func _slow(_context: Variant, arguments: PackedStringArray) -> ShConsoleResult:
	await _tree.create_timer(0.01).timeout
	return ShConsoleResult.success("finished: %s" % " ".join(arguments))


func _fail(_context: Variant, _arguments: PackedStringArray) -> ShConsoleResult:
	await _tree.create_timer(0.01).timeout
	return ShConsoleResult.failure("The command chose to fail.")


func _on_result_added(result: ShConsoleResult) -> void:
	_seen_results.append(result)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
