@tool
extends Node3D

@export_multiline var legend := "":
	set(value):
		legend = value
		_update_legend()


func _ready() -> void:
	_update_legend()


func _update_legend() -> void:
	var label := get_node_or_null("Legend") as Label3D
	if label != null:
		label.text = legend
