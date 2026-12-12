class_name ShConsoleParseResult
extends RefCounted
## Read-only result returned by ShConsoleParser.parse_line().

var _valid: bool
var _command_name: StringName
var _arguments: PackedStringArray
var _error: String

var valid: bool:
	get:
		return _valid

var command_name: StringName:
	get:
		return _command_name

var arguments: PackedStringArray:
	get:
		return _arguments.duplicate()

var error: String:
	get:
		return _error


func _init(
	is_valid: bool = false,
	parsed_command: StringName = &"",
	parsed_arguments: PackedStringArray = PackedStringArray(),
	error_message: String = ""
) -> void:
	_valid = is_valid
	_command_name = parsed_command
	_arguments = parsed_arguments.duplicate()
	_error = error_message
