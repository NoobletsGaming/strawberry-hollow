class_name ShWorldEditorCommandResult
extends RefCounted
## Presentation result returned by the host after it checks policy and asks its
## command authority. The addon owns no command history or persistence.

enum Code {
	SUCCESS,
	DENIED,
	STALE,
	UNAVAILABLE,
	CANCELLED,
}

var code: Code = Code.UNAVAILABLE
var message: String = ""
var history_label: String = ""

var succeeded: bool:
	get:
		return code == Code.SUCCESS


func _init(value_code: Code = Code.UNAVAILABLE, value_message: String = "",
		value_history_label: String = "") -> void:
	code = value_code
	message = value_message
	history_label = value_history_label


static func success(message_text: String = "", history_text: String = "") -> ShWorldEditorCommandResult:
	return ShWorldEditorCommandResult.new(Code.SUCCESS, message_text, history_text)


static func failure(value_code: Code, message_text: String) -> ShWorldEditorCommandResult:
	return ShWorldEditorCommandResult.new(value_code, message_text)
