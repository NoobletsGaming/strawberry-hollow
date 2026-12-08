extends Node3D

## A stand-in model sized to catalogue dimensions, for use inside an item scene.
## Replacing the art means replacing this node with the real model.

@export var model: PackedScene
## Width, height, depth in metres.
@export var size := Vector3.ONE
## Rotation about X before sizing, for art that was modelled standing up.
@export var tilt := 0.0

var _built := false


func _notification(what: int) -> void:
	# Parenting happens after the scene has set the properties above.
	if what == NOTIFICATION_PARENTED and not _built and model != null:
		_built = true
		add_child(ModelFit.fitted(model, size, 0.0, tilt))
