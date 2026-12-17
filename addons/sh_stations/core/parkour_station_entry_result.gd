class_name ParkourStationEntryResult
extends RefCounted

## The explicit outcome of a station entry request.

enum Decision { ACCEPTED, REJECTED }

var decision: Decision = Decision.REJECTED
var reason: StringName = &"invalid_offer"

var accepted: bool:
	get:
		return decision == Decision.ACCEPTED


func _init(decision_value: Decision = Decision.REJECTED, reason_value: StringName = &"invalid_offer") -> void:
	decision = decision_value
	reason = reason_value


static func accept() -> ParkourStationEntryResult:
	return ParkourStationEntryResult.new(Decision.ACCEPTED, &"accepted")


static func reject(reason_value: StringName) -> ParkourStationEntryResult:
	return ParkourStationEntryResult.new(Decision.REJECTED, reason_value)
