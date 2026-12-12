class_name ShFsmDecision
extends RefCounted

## The decision returned by a guard check. Rejections carry a stable reason
## chosen by the domain owner.

var _allowed: bool = false
var allowed: bool:
	get:
		return _allowed
var _reason: StringName = &""
var reason: StringName:
	get:
		return _reason


func _init(is_allowed: bool = false, rejection_reason: StringName = &"") -> void:
	_allowed = is_allowed
	_reason = rejection_reason


static func allow() -> ShFsmDecision:
	return ShFsmDecision.new(true)


static func reject(rejection_reason: StringName) -> ShFsmDecision:
	return ShFsmDecision.new(false, rejection_reason)
