extends SceneTree
## Bake the two cherry silhouettes in native Godot meshes.
const CHERRY := preload("res://tools/hollow/street/cherry.gd")

func _initialize() -> void:
	call_deferred("_pack")

func _save(plant: Node3D, target: String) -> Error:
	var scn := PackedScene.new()
	var err := scn.pack(plant)
	if err==OK:
		err=ResourceSaver.save(scn,"res://features/hollow/art/"+target+".scn",ResourceSaver.FLAG_COMPRESS)
	plant.free()
	return err

func _pack() -> void:
	var err := _save(CHERRY.new().tree(),"cherry")
	if err==OK:
		err=_save(CHERRY.new().overhang(),"bough")
	print("Cherry at the bend ",error_string(err))
	quit(err)
