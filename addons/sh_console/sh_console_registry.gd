class_name ShConsoleRegistry
extends RefCounted
## Registers commands and owns their bounded, in-memory session results.

signal result_added(result: ShConsoleResult)
signal log_cleared

const VERSION := "0.1.0"

var _commands: Dictionary = {}
var _history: Array[ShConsoleResult] = []
var _history_capacity: int


func _init(history_capacity: int = 64) -> void:
	_history_capacity = maxi(0, history_capacity)


func register_command(
	name: StringName,
	handler: Callable,
	permission: Callable = Callable(),
	usage: String = "",
	description: String = ""
) -> bool:
	var command_text := String(name)
	var pattern := RegEx.create_from_string("^[a-z][a-z0-9_-]*$")
	if pattern.search(command_text) == null or not handler.is_valid():
		return false
	var has_permission := not permission.is_null()
	if has_permission and not permission.is_valid():
		return false
	if _commands.has(name):
		return false
	_commands[name] = {
		"handler": handler,
		"permission": permission,
		"has_permission": has_permission,
		"usage": usage,
		"description": description,
	}
	return true


func unregister_command(name: StringName) -> bool:
	if not _commands.has(name):
		return false
	_commands.erase(name)
	return true


func has_command(name: StringName) -> bool:
	return _commands.has(name)


func command_names() -> Array[StringName]:
	var names: Array[StringName] = []
	for key in _commands.keys():
		names.append(key)
	names.sort_custom(_name_before)
	return names


func command_details(name: StringName) -> Dictionary:
	if not _commands.has(name):
		return {}
	var definition: Dictionary = _commands[name]
	return {
		"usage": definition["usage"],
		"description": definition["description"],
	}


func get_log() -> Array[ShConsoleResult]:
	return _history.duplicate()


func clear_log() -> void:
	_history.clear()
	log_cleared.emit()


func execute_line(line: String, context: Variant = null) -> ShConsoleResult:
	var parsed := ShConsoleParser.parse_line(line)
	if not parsed.valid:
		return _record(ShConsoleResult.failure(parsed.error).with_submission(&"", line))
	if not _commands.has(parsed.command_name):
		var missing := ShConsoleResult.failure("Unknown command: %s" % String(parsed.command_name))
		return _record(missing.with_submission(parsed.command_name, line))

	var definition: Dictionary = _commands[parsed.command_name]
	var permission: Callable = definition["permission"]
	if definition["has_permission"]:
		if not permission.is_valid():
			return _record(ShConsoleResult.failure("Permission check is no longer available.")
				.with_submission(parsed.command_name, line))
		var decision: Variant = permission.call(context, parsed.command_name, parsed.arguments)
		if not decision is ShConsolePermissionResult:
			var invalid_permission := ShConsoleResult.failure("Permission check returned an invalid decision.")
			return _record(invalid_permission.with_submission(parsed.command_name, line))
		var permission_result := decision as ShConsolePermissionResult
		if not permission_result.allowed:
			var reason := permission_result.reason
			if reason.is_empty():
				reason = "Permission denied."
			return _record(ShConsoleResult.failure(reason).with_submission(parsed.command_name, line))

	var handler: Callable = definition["handler"]
	if not handler.is_valid():
		return _record(ShConsoleResult.failure("Command handler is no longer available.")
			.with_submission(parsed.command_name, line))
	var returned: Variant = await handler.call(context, parsed.arguments)
	if not returned is ShConsoleResult:
		return _record(ShConsoleResult.failure("Command handler returned an invalid result.")
			.with_submission(parsed.command_name, line))
	var handler_result := returned as ShConsoleResult
	return _record(handler_result.with_submission(parsed.command_name, line))


func _record(result: ShConsoleResult) -> ShConsoleResult:
	if _history_capacity > 0:
		while _history.size() >= _history_capacity:
			_history.pop_front()
		_history.append(result)
	result_added.emit(result)
	return result


static func _name_before(left: StringName, right: StringName) -> bool:
	return String(left) < String(right)
