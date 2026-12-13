class_name ShWorldEditorOperation
extends RefCounted
## Opaque request envelope. The game adapter translates payloads to its edit
## authority; this addon never reads or persists operation data.

enum Kind {
	PREVIEW,
	APPLY,
	CANCEL,
}

var kind: Kind = Kind.PREVIEW
var payload: Variant = null
var cancellation_reason: StringName = &""


func _init(value_kind: Kind = Kind.PREVIEW, value_payload: Variant = null,
		value_reason: StringName = &"") -> void:
	kind = value_kind
	payload = value_payload
	cancellation_reason = value_reason


static func preview(value: Variant) -> ShWorldEditorOperation:
	return ShWorldEditorOperation.new(Kind.PREVIEW, value)


static func apply(value: Variant) -> ShWorldEditorOperation:
	return ShWorldEditorOperation.new(Kind.APPLY, value)


static func cancel(value: Variant = null, reason: StringName = &"cancelled") -> ShWorldEditorOperation:
	return ShWorldEditorOperation.new(Kind.CANCEL, value, reason)
