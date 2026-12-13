extends Node3D

const PlacementPreviewScript := preload("res://addons/sh_placement/scripts/sh_placement_preview.gd")
const PlacementSelectionScript := preload("res://addons/sh_placement/scripts/sh_placement_selection.gd")
const PlacementTransformScript := preload("res://addons/sh_placement/scripts/sh_placement_transform.gd")


func _ready() -> void:
	var selection = PlacementSelectionScript.new()
	selection.select(&"example-placement")
	var cube := Node3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	cube.add_child(mesh)
	var packed := PackedScene.new()
	packed.pack(cube)
	cube.free()
	var preview = PlacementPreviewScript.new()
	add_child(preview)
	var transform := Transform3D(Basis.IDENTITY,
		PlacementTransformScript.snap_position(Vector3(1.1, 0.0, -0.9), Vector3.ONE))
	preview.show_scene(packed, transform)
