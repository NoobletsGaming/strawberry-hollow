class_name ShConsolePermissionResult
extends RefCounted
## A synchronous permission decision with an optional user-facing denial.

var _allowed: bool
var _reason: String

var allowed: bool:
	get:
		return _allowed

var reason: String:
	get:
		return _reason


func _init(is_allowed: bool = false, denial_reason: String = "") -> void:
	_allowed = is_allowed
	_reason = denial_reason


static func allow() -> ShConsolePermissionResult:
	return ShConsolePermissionResult.new(true)


static func deny(reason: String) -> ShConsolePermissionResult:
	return ShConsolePermissionResult.new(false, reason)
