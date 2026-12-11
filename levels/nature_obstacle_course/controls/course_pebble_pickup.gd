extends "res://features/items/scripts/pickup_item.gd"
## Reversible, visit-local adapter for the production pebble pickup behavior.

const COURSE_RESETTABLE_GROUP: StringName = &"nature_course_resettable"

@onready var _authored_quantity: int = quantity


func _enter_tree() -> void:
	super._enter_tree()
	add_to_group(COURSE_RESETTABLE_GROUP)


func take(picker: PhysicsBody3D, origin: Vector3) -> void:
	if _taken or item_definition == null or quantity <= 0:
		return
	if not picker.has_method("accept_pickup") or not is_reachable(picker, origin):
		return
	_taken = true
	var accepted_count := int(picker.call("accept_pickup", item_definition, quantity))
	if accepted_count <= 0:
		_taken = false
		return
	accepted_count = mini(accepted_count, quantity)
	quantity -= accepted_count
	if quantity <= 0:
		_taken = true
		hide()
	else:
		_taken = false
	picked_up.emit(picker, item_definition.id, accepted_count)


func reset_fixture() -> void:
	_taken = false
	quantity = _authored_quantity
	show()
