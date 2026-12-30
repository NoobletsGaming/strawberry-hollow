extends Node3D
## A small, stationary carving. The origin is its contact with the soil.
## The bill points along +X. Both sides have a wing and an inset eye.

const ART := preload("res://features/hollow/homemaking/wren_art_mesh.gd")

static var _meshes: Dictionary = {}
var _built := false


func _ready() -> void:
	setup()


## Safe before or after parenting. All instances share the finished meshes.
func setup() -> void:
	if _built:
		return
	_built = true
	if _meshes.is_empty():
		_meshes = ART.new().build()
	for part: String in ["Moss", "Carving", "Eyes"]:
		var piece := MeshInstance3D.new()
		piece.name = part
		piece.mesh = _meshes[part]
		add_child(piece)
