extends SceneTree
## Deterministic static set. Re-run headless via tools/launch.gd after
## changing glade_model.gd or its leaf profiles. No player data needed.
const GL := preload("res://features/hollow/art/glade_model.gd")
const OUTPUT := "res://features/hollow/art/bower.scn"

func _initialize() -> void:
	var before := Time.get_ticks_msec()
	var scene := GL.new().build()
	var out := PackedScene.new()
	var code := out.pack(scene)
	if code == OK:
		code = ResourceSaver.save(out,OUTPUT,ResourceSaver.FLAG_COMPRESS)
	for node in scene.get_children():
		print(node.name," vertices ",node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size())
	scene.free()
	print("Built bower in ",Time.get_ticks_msec()-before," ms. ",error_string(code))
	quit(code)
