class_name ShFsmBuildResult
extends RefCounted

## Builder outcome. A failed result has a null definition and ordered errors.

var _definition: ShFsmDefinition
var _errors: Array[String] = []

var definition: ShFsmDefinition:
	get:
		return _definition
var errors: Array[String]:
	get:
		return _errors


func _init(definition: ShFsmDefinition, errors: Array[String] = []) -> void:
	_definition = definition
	_errors.assign(errors)
	_errors.make_read_only()
