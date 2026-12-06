extends Resource
class_name LevelMapGeometry

## Static, generated map geometry. Mesh positions and landmarks use level-root
## local coordinates; map projection keeps -Z at the top of the map.
@export var mesh: ArrayMesh
@export var bounds_xz: Rect2 = Rect2(Vector2.ZERO, Vector2.ONE)
@export var area_name: String = ""
@export var landmarks: Array[Dictionary] = []


static func path_for_scene(scene_path: String) -> String:
	return scene_path.get_basename() + ".journal_map.res"


static func load_for_scene(scene_path: String) -> LevelMapGeometry:
	var resource_path := path_for_scene(scene_path)
	if not ResourceLoader.exists(resource_path):
		return null
	return load(resource_path) as LevelMapGeometry
