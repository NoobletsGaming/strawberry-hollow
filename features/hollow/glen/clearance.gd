extends RefCounted
## At waking, part only the old bank foliage intersecting the playable
## floor or its camera. Restore the very same instances before route reset.
var _small: Array = []
var _screen: Array[Node3D] = []
const FLOOR := AABB(Vector3(31.38,1.8,-46.2),Vector3(29.20,7.45,20.3))

func open(route: Node) -> void:
	var origin: Transform3D = route.global_transform.affine_inverse()
	var bank: Node = route.opening.bank
	var woodland: Node = bank.study.get_node("FirstClover")
	var horizon := (route.garden as Node).get_node_or_null("FarHazel")
	var verge := (route.garden as Node).get_node_or_null("AlongTheBanks")
	for tree: Node in [woodland,bank._bank_ground.get_node_or_null("SlipGarden"),horizon,verge]:
		if not tree:
			continue
		for child in tree.get_children():
			if child is MultiMeshInstance3D and child.multimesh and child.multimesh.mesh:
				_trim(child,origin)
	# One ride-scale patch is planted in the middle of the new beds and
	# another one reaches the wild daisy from the brow of the bank.
	for child in route.garden.get_children():
		if child is Node3D and child.visible and child.scene_file_path.ends_with("clover_patch.glb") \
				and child.position.x > 32.0 and child.position.z < -27:
			_screen.append(child)
			child.hide()

	if horizon:
		for child in horizon.get_children():
			if child is Node3D and not child is MultiMeshInstance3D and child.visible \
					and child.position.x > 48.0 and child.position.z < -27 and child.position.z > -44:
				_screen.append(child)
				child.hide()

func _trim(batch: MultiMeshInstance3D, origin: Transform3D) -> void:
	var source := batch.multimesh
	var local := origin * batch.global_transform
	var bounds := source.mesh.get_aabb()
	var kept: Array[int] = []
	for i in source.instance_count:
		if not FLOOR.intersects((local * source.get_instance_transform(i)) * bounds):
			kept.append(i)
	if kept.size() == source.instance_count:
		return
	var subset := MultiMesh.new()
	subset.transform_format = MultiMesh.TRANSFORM_3D
	subset.mesh = source.mesh
	subset.use_colors = source.use_colors
	subset.use_custom_data = source.use_custom_data
	subset.instance_count = kept.size()
	for n in kept.size():
		subset.set_instance_transform(n,source.get_instance_transform(kept[n]))
		if source.use_colors:
			subset.set_instance_color(n,source.get_instance_color(kept[n]))
		if source.use_custom_data:
			subset.set_instance_custom_data(n,source.get_instance_custom_data(kept[n]))
	_small.append([batch,source])
	batch.multimesh = subset

func close() -> void:
	for pair in _small:
		if is_instance_valid(pair[0]):
			pair[0].multimesh = pair[1]
	for patch in _screen:
		if is_instance_valid(patch):
			patch.show()
	_small.clear()
	_screen.clear()
