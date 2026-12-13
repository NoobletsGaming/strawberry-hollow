class_name WorldDesignerEditResult
extends RefCounted

## Game-side outcome returned by the injected authored-world edit port.
## The #162 adapter translates its typed result into this shell-facing shape.

var succeeded := false
var code: StringName = &"unavailable"
var message := ""
var token := -1
var receipt_id := -1
var history_label := ""
var affected_cells: Array[Vector2i] = []


static func success(
	result_message: String = "",
	result_token: int = -1,
	result_receipt_id: int = -1,
	result_history_label: String = "",
	result_affected_cells: Array[Vector2i] = []
) -> WorldDesignerEditResult:
	var result := WorldDesignerEditResult.new()
	result.succeeded = true
	result.code = &"success"
	result.message = result_message
	result.token = result_token
	result.receipt_id = result_receipt_id
	result.history_label = result_history_label
	result.affected_cells = result_affected_cells.duplicate()
	return result


static func failure(result_code: StringName, result_message: String) -> WorldDesignerEditResult:
	var result := WorldDesignerEditResult.new()
	result.code = result_code
	result.message = result_message
	return result
