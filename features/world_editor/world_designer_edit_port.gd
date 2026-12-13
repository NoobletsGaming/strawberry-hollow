class_name WorldDesignerEditPort
extends RefCounted

## Narrow game boundary for the #162 transaction API. The shared world
## composition supplies an adapter after the repository and loader land.


func workspace_stamp() -> Variant:
	return null


func preview(_intent: Variant, _expected: Variant, _authority: RefCounted) -> WorldDesignerEditResult:
	return WorldDesignerEditResult.failure(&"unavailable", "World editing is unavailable.")


func prepare_preview(_token: int, _authority: RefCounted) -> WorldDesignerEditResult:
	return WorldDesignerEditResult.failure(&"unavailable", "World editing is unavailable.")


func apply(
	_token: int, _expected: Variant, _authority: RefCounted
) -> WorldDesignerEditResult:
	return WorldDesignerEditResult.failure(&"unavailable", "World editing is unavailable.")


func cancel_preview(_token: int, _authority: RefCounted) -> void:
	pass


func apply_inverse(
	_receipt_id: int, _expected: Variant, _authority: RefCounted
) -> WorldDesignerEditResult:
	return WorldDesignerEditResult.failure(&"unavailable", "World editing is unavailable.")
