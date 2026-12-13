class_name ShWorldEditorFocusResult
extends RefCounted
## Describes whether the host found an interaction-ready world focus point.

enum Status {
	HIT,
	NOT_READY,
	MISS,
}

var status: Status = Status.MISS
var world_position: Vector3 = Vector3.ZERO
var reason: String = ""


func _init(value_status: Status = Status.MISS, value_position: Vector3 = Vector3.ZERO,
		value_reason: String = "") -> void:
	status = value_status
	world_position = value_position
	reason = value_reason


static func hit(position: Vector3) -> ShWorldEditorFocusResult:
	return ShWorldEditorFocusResult.new(Status.HIT, position)


static func not_ready(reason_text: String = "World data is still loading.") -> ShWorldEditorFocusResult:
	return ShWorldEditorFocusResult.new(Status.NOT_READY, Vector3.ZERO, reason_text)


static func miss(reason_text: String = "No ready world surface was found.") -> ShWorldEditorFocusResult:
	return ShWorldEditorFocusResult.new(Status.MISS, Vector3.ZERO, reason_text)
