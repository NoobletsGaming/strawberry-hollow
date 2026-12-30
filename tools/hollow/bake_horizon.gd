extends SceneTree
## Rebuild the native outer wood. Only the three tree and two low shrub
## archetypes are on disk. Their placements and lighting stay live.
const CRAFT:=preload("res://tools/hollow/forest/spindle.gd")

func _initialize() -> void:
	call_deferred("_pack")

func _pack() -> void:
	for i in 5:
		var item: ArrayMesh=CRAFT.new().crown(i) if i<3 else CRAFT.new().floor_cover(i)
		var path:="res://features/hollow/art/forest_%d.res"%i
		if item==null or not item.get_aabb().size.is_finite() or item.get_surface_count()!=1:
			quit(1)
			return
		var result:=ResourceSaver.save(item,path,ResourceSaver.FLAG_COMPRESS)
		print(path," ",item.surface_get_array_index_len(0)/3," triangles, ",error_string(result))
		if result!=OK:
			quit(1)
			return
	quit()
