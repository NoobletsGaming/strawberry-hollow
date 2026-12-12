class_name ShConsoleResult
extends RefCounted
## Immutable outcome of one console submission or command handler.

var _succeeded: bool
var _message: String
var _command_name: StringName
var _input_line: String

var succeeded: bool:
	get:
		return _succeeded

var message: String:
	get:
		return _message

var command_name: StringName:
	get:
		return _command_name

var input_line: String:
	get:
		return _input_line


func _init(
	was_successful: bool = false,
	result_message: String = "",
	registered_command: StringName = &"",
	submitted_line: String = ""
) -> void:
	_succeeded = was_successful
	_message = result_message
	_command_name = registered_command
	_input_line = submitted_line


static func success(message: String = "") -> ShConsoleResult:
	return ShConsoleResult.new(true, message)


static func failure(message: String) -> ShConsoleResult:
	return ShConsoleResult.new(false, message)


func with_submission(command: StringName, line: String) -> ShConsoleResult:
	return ShConsoleResult.new(succeeded, message, command, line)
