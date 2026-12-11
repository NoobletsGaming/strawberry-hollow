extends SceneTree

## Guards the perch pole against coplanar top faces. The shaft's top disc and
## the cap ring's top used to share one plane and z-fought between colors.

const POLE_SCENE := preload("res://features/stations/pole/parkour_pole.tscn")
const EPSILON := 0.001


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var pole := POLE_SCENE.instantiate() as ParkourPole
	get_root().add_child(pole)
	await process_frame

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(pole, meshes)
	if not _check(meshes.size() == 2, "A pole should have a shaft and a cap mesh, found %d." % meshes.size()):
		return

	var tops: Array[float] = []
	for mesh_instance in meshes:
		tops.append(mesh_instance.position.y + mesh_instance.mesh.get_aabb().size.y * 0.5)
	tops.sort()
	if not _check(absf(tops[1] - pole.pole_height) < EPSILON, "The cap top should stay at the pole height so perching is unchanged."):
		return
	if not _check(tops[1] - tops[0] > 0.01, "The shaft top (%.3f) must sit below the cap top (%.3f) so the two never share a plane." % [tops[0], tops[1]]):
		return

	print("test_parkour_pole_geometry passed")
	quit(0)


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node)
	for child in node.get_children():
		_collect_meshes(child, out)


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error(message)
	quit(1)
	return false
