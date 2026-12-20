extends "res://tests/sandboxed_test.gd"

## Guards Rooftop Gym fixtures against coplanar faces that z-fight. The pole
## shaft's top disc and the cap ring's top used to share one plane, the slide
## gate beams sat within 2.5 cm of their posts' faces, and RollDropStep2 was
## exactly as wide as RollDropStep1.

const POLE_SCENE := preload("res://features/stations/perch/parkour_pole.tscn")
const GYM_SCENE := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const EPSILON := 0.001
const MIN_FACE_GAP := 0.05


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

	var gym := GYM_SCENE.instantiate()
	gym.set("legacy_gym", true)
	get_root().add_child(gym)
	await process_frame
	var zone := gym.get_node("Zone1_FlowAndSlides")
	var step1_half := _half_extents(zone.get_node("RollDropStep1/CollisionShape3D"))
	var step2_half := _half_extents(zone.get_node("RollDropStep2/CollisionShape3D"))
	if not _check(absf(step1_half.x - step2_half.x) >= 0.04, "RollDropStep2 must differ in width from RollDropStep1 so their side faces are not coplanar."):
		return
	for gate in 3:
		var beam := _half_extents(zone.get_node("SlideGateBeam_%d/CollisionShape3D" % gate))
		for side in ["L", "R"]:
			var post := _half_extents(zone.get_node("SlideGatePost%s_%d/CollisionShape3D" % [side, gate]))
			if not _check(absf(beam.z - post.z) >= MIN_FACE_GAP, "SlideGateBeam_%d faces must clear SlideGatePost%s_%d faces by %.2f m." % [gate, side, gate, MIN_FACE_GAP]):
				return

	print("test_parkour_pole_geometry passed")
	quit(0)


func _half_extents(shape_node: CollisionShape3D) -> Vector3:
	return (shape_node.shape as BoxShape3D).size * 0.5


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
