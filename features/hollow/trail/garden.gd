extends Node3D
## One seat-relative layer over the existing miniature bank. Route collision,
## the moving vine, branch and stream all remain with the traversal owner.

const TERRACES := preload("res://features/hollow/trail/scenery/terraces.gd")
const PLANTING := preload("res://features/hollow/trail/scenery/cached_planting.gd")
const OAK := preload("res://features/hollow/trail/scenery/heartwood.gd")
const GRAIN := preload("res://features/hollow/trail/scenery/grain.gdshader")
const ARCH := preload("res://assets/environment/woodland/valley_root/moss_root_arch.glb")
const CLIFF := preload("res://assets/environment/woodland/valley_cliffs/moss_cliff_shelf.glb")
const STONE := preload("res://assets/environment/woodland/valley_cliffs/moss_creek_boulder.glb")
const MOSS := preload("res://assets/environment/woodland/valley_understory/moss_pillow.glb")

const SCREEN := preload("res://assets/environment/woodland/forest/twisted_root_wall.glb")
const THICKET := preload("res://assets/environment/woodland/forest/clover_patch.glb")
const PINKS := preload("res://assets/environment/woodland/forest/flower_cluster.glb")
const ELM := preload("res://assets/environment/woodland/life_oak/distant_trunk_b.glb")

var _runner: Node3D
var _terraces: TERRACES
var _oak: OAK
const WOODS:=preload("res://features/hollow/trail/scenery/far_wood.gd")
var hills: WOODS
var _beds: Array[PLANTING] = []
var _patches: Array[MultiMeshInstance3D] = []
var _originals: Array[MultiMesh] = []
var _roof: Node3D
var _was_visible := true
var _far_grass: MeshInstance3D
var _upper_branches: Node3D

# Only this garden can wake its builders. No SceneTree callback will
# survive replay or the removal of the opening.
signal next_batch
var _until := 0
var _prepared := false
var _palette: Node3D

func prepare(opening: Node, delta: float) -> void:
	if _prepared:
		return
	var pending := _until != 0
	_until = Time.get_ticks_usec() + clampi(roundi(delta * 160000.0), 1400, 20000)
	if pending:
		next_batch.emit()
	else:
		global_transform = Transform3D(Basis.IDENTITY, opening.meeting._seat)
		if DisplayServer.get_name() != "headless":
			_palette = preload("res://features/hollow/trail/scenery/palette.gd").new()
			add_child(_palette)
			_palette.prepare()
		_grow(opening.bank.study.get_node("FirstClover"))

func batch_due() -> bool:
	return _until != 0 and Time.get_ticks_usec() >= _until

func setup(opening: Node) -> void:
	global_transform = Transform3D(Basis.IDENTITY, opening.meeting._seat)
	_runner = opening.runner
	var woodland: Node3D = opening.bank.study.get_node("FirstClover")
	# The distant bank's single coarse ground-cover batch renders each
	# blade as a triangle. Its spikes pierce this section of the creek.
	# During this walk the closer First Clover foliage takes its place.
	for item in opening.bank._bank_ground.get_children():
		var patch := item as MeshInstance3D
		if not patch or not patch.visible:
			continue
		var material := patch.material_override as StandardMaterial3D
		if material and material.vertex_color_use_as_albedo and patch.mesh is ArrayMesh:
			_far_grass = patch
			_far_grass.hide()
			break
	_open_path(woodland,opening.bank._bank_ground.get_node_or_null("SlipGarden"))
	# Direct restore and large review steps may arrive before a single
	# render frame. With no deadline the very same builders run to completion.
	if not _prepared:
		if _until != 0:
			_until = 0
			next_batch.emit()
		else:
			_grow(woodland)
	if is_instance_valid(hills) and hills.ready_to_show:
		var branches := opening.bank._bank_ground.get_node_or_null("HighBranches") as Node3D
		if is_instance_valid(branches) and branches.visible:
			_upper_branches = branches
			branches.hide()
	if is_instance_valid(_palette):
		_palette.free()
		_palette = null
	advance(0.0)
	show()

func _grow(woodland: Node3D) -> void:
	_terraces = TERRACES.new()
	add_child(_terraces)
	_terraces.setup(woodland.earth)
	if batch_due():
		await next_batch
	for height: float in [0.02, 2.20]:
		var bed := PLANTING.new()
		bed.name = "Gathering" if height > 1.0 else "AlongTheBanks"
		add_child(bed)
		await bed.plant(woodland, height, self)
		_beds.append(bed)
		if batch_due():
			await next_batch
	_frame()
	_fallen_leaves()
	_frame_door()
	if batch_due():
		await next_batch
	var horizon := preload("res://features/hollow/trail/scenery/horizon.gd").new()
	horizon.name = "FarHazel"
	add_child(horizon)
	horizon.setup(woodland, _beds[0].pigment)
	if DisplayServer.get_name()!="headless":
		hills=WOODS.new()
		add_child(hills)
		hills.plant()
	_oak = OAK.new()
	add_child(_oak)
	_oak.grow()
	_prepared = true
	_until = 0

func _open_path(woodland: Node3D, slope: Node3D) -> void:
	# The follow lens passes through the listening canopy. Leave the old
	# floor and bank untouched. Filter only clumps entering the new route.
	_roof = woodland.get_node("ClearingRoof") as Node3D
	_was_visible = _roof.visible
	_roof.hide()
	var path := AABB(Vector3(-2.28, 0.12, -6.65), Vector3(4.56, 4.50, 7.6))
	var bridge := AABB(Vector3(-4.70, 0.10, -19.0), Vector3(9.50, 6.35, 12.35))
	var crossing := AABB(Vector3(-5.0, 0.12, -35.0), Vector3(10.0, 7.0, 16.0))
	var east := AABB(Vector3(3.30, 0.3, -47.6), Vector3(30.65, 7.0, 21.2))
	# On a full ride the earlier bank is dressed with another foliage
	# layer at twenty times Chibi's scale. A fern rooted off the path can
	# cover the swing, the council and the workroom. Use its actual bounds
	# in seat coordinates, and leave the trunks, soil and lights intact.
	var clumps := woodland.get_children()
	if slope:
		clumps.append_array(slope.get_children())
	for child in clumps:
		var patch := child as MultiMeshInstance3D
		if not patch or not patch.multimesh:
			continue
		var source := patch.multimesh
		var local := global_transform.affine_inverse() * patch.global_transform
		var aabb := source.mesh.get_aabb()
		var keep: Array[Transform3D] = []
		for i in source.instance_count:
			var t := source.get_instance_transform(i)
			var bounds := (local * t) * aabb
			if not (bounds.intersects(path) or bounds.intersects(bridge) or bounds.intersects(crossing) or bounds.intersects(east)):
				keep.append(t)
		if keep.size() == source.instance_count:
			continue
		_patches.append(patch)
		_originals.append(source)
		var trimmed := MultiMesh.new()
		trimmed.transform_format = MultiMesh.TRANSFORM_3D
		trimmed.mesh = source.mesh
		trimmed.instance_count = keep.size()
		for i in keep.size():
			trimmed.set_instance_transform(i, keep[i])
		patch.multimesh = trimmed

func _frame() -> void:
	# The arch has a 2.85 m soffit at the center of the authored mesh.
	# Scale about that contact, leaving the east abutment beyond the ramp.
	var arch := ARCH.instantiate() as Node3D
	arch.position = Vector3(0, 0, -22.45)
	arch.scale = Vector3(1.93, 1.86, 1.14)
	add_child(arch)
	var bark := ShaderMaterial.new()
	bark.shader = GRAIN
	for wood in arch.find_children("*", "MeshInstance3D", true, false):
		(wood as MeshInstance3D).set_surface_override_material(0, bark)
	for mark in [[-2.04, 5.41, 0.67, 0.70], [-1.87, 8.48, 0.61, 1.41],
			[4.25, 8.26, 0.43, 1.35], [-1.87, 17.18, 0.71, 1.41],
			[-2.38, 28.64, 0.80, 1.40], [2.38, 28.64, 0.78, 1.39],
			[5.55, 35.48, 0.7, 1.23], [-4.88, 33.36, 1.19, 1.44]]:
		var side := signf(mark[0])
		_place(CLIFF, Vector3(mark[0], 0.0, -float(mark[1])), Vector3(mark[2], mark[3], 0.53), side * PI * 0.5)
	for place: Vector3 in [Vector3(-3.06, 0.05, -18.9), Vector3(-4.68, 0.11, -20.04),
			Vector3(-4.47, 0.18, -22.27), Vector3(-4.16, 0.12, -25.61),
			Vector3(4.85, 0.16, -24.65), Vector3(3.48, 0.08, -26.97),
			Vector3(-2.88, 0.14, -26.96), Vector3(3.57, -0.12, -28.38)]:
		_place(STONE, place, Vector3(1.31, 1.47, 1.64), place.z * 1.71)
	# Small ruptures in the front lips leave the middle run-up clear.
	for lip: Vector3 in [Vector3(1.97, 1.10, -4.0), Vector3(1.52, 2.20, -7.0),
			Vector3(1.52, 2.20, -15.55), Vector3(1.58, 2.20, -19.0), Vector3(2.09, 2.20, -26.75)]:
		for side: float in [-1.0, 1.0]:
			_place(MOSS, Vector3(lip.x * side, lip.y - 0.065, lip.z),
				Vector3(0.92, 0.99, 0.71), side * 0.43)

func _place(scene: PackedScene, at: Vector3, size: Vector3, yaw: float) -> void:
	var plant := scene.instantiate() as Node3D
	if scene == ELM:
		var bark := preload("res://features/hollow/trail/scenery/horizon.gd").timber()
		for part in plant.find_children("*","MeshInstance3D",true,false):
			part.material_override = bark
	elif scene == SCREEN:
		OAK.dress_root_wall(plant)
	plant.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), at)
	add_child(plant)

func _frame_door() -> void:
	# A lower storey between the high clover and the distant trunks.
	# Leave a clear gap for the door and every orbit on the player path.
	for mark in [Vector4(35.9,-45.5,13.2,1.8),Vector4(27.9,-51.0,17.7,2.16),
			Vector4(21.2,-48.9,11.8,0.65),Vector4(38.8,-34.3,19.1,3.55),
			Vector4(33.12,-23.80,14.3,1.61),Vector4(24.68,-24.2,12.5,0.35)]:
		_place(THICKET,Vector3(mark.x,0.21,mark.y), Vector3.ONE*mark.z,mark.w)
	# Behind the bellflower and the bench. The orbit of a child on the
	# west verge reaches z=-33.90, including at the height of her face.
	_place(SCREEN, Vector3(21.45, 2.10, -37.41), Vector3(1.12,1.42,1.13), 0.0)
	_place(STONE, Vector3(22.42,0.20,-33.28), Vector3(1.86,3.85,1.89), 0.0)
	_place(ELM, Vector3(30.1,0,-49), Vector3.ONE * 0.77, 0.0)
	_place(ELM, Vector3(19.3,0,-45), Vector3.ONE * 0.63, 1.14)
	# A clear approach to the little doorstep parcel, even with a wide camera.
	_place(PINKS, Vector3(23.05,2.20,-40.10), Vector3.ONE * 0.84, -0.27)
	_place(PINKS, Vector3(29.25,2.20,-39.01), Vector3.ONE * 0.62, 1.3)
	for place in [Vector3(28.96,2.20,-39.31),Vector3(30.13,2.20,-40.82),
			Vector3(23.82,2.19,-37.19),Vector3(19.17,2.19,-32.42),Vector3(22.05,2.20,-29.59)]:
		_place(MOSS, place, Vector3(0.99,0.85,1.09), place.x)

func _fallen_leaves() -> void:
	# A pair of loose fans converges at the lip. Two leaves of the same
	# tree have blown across the creek and caught on the far bank.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for mark: Vector4 in [
			Vector4(-0.84, 18.26, 0.92, 0.32), Vector4(-0.56, 18.47, 0.41, 0.24),
			Vector4(-0.43, 18.67, 0.64, 0.38), Vector4(0.77, 18.29, -0.46, 0.28),
			Vector4(0.69, 18.46, -0.93, 0.31), Vector4(0.45, 18.68, -0.64, 0.36),
			Vector4(-0.58, 27.01, 0.97, 0.26), Vector4(0.52, 27.13, -0.35, 0.20)]:
		var base := Vector3(mark.x, 2.213, -mark.y)
		var axis := Vector3(sin(mark.z), 0, -cos(mark.z)) * mark.w
		var across := Vector3(-axis.z, 0, axis.x)
		for side: float in [-1.0, 1.0]:
			var lip := base
			var ridge := base
			for j in range(1, 8):
				var t := j / 7.0
				var bow := sin(t * PI)
				var mid := base + axis * t + across * 0.09 * bow + Vector3.UP * (0.029 * bow + 0.022 * t * t)
				var edge := mid + (side * across * 0.255 - Vector3.UP * 0.024) * bow
				var tint := Color("d88721") if side > 0 else Color("f9c840")
				if mark.y > 18.64 and mark.y < 19.0:
					tint = Color("ffaf19") if side > 0 else Color("ffdf3c")
				for vertex: Vector3 in [ridge, lip, edge, ridge, edge, mid]:
					var vein := vertex == mid or vertex == ridge
					st.set_color((Color("fff3a4") if vein else tint).srgb_to_linear())
					st.add_vertex(vertex)
				lip = edge
				ridge = mid
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.75
	mat.emission_enabled = true
	mat.emission = Color("a66011")
	mat.emission_energy_multiplier = 0.28
	st.set_material(mat)
	st.generate_normals()
	var leaves := MeshInstance3D.new()
	leaves.name = "AcrossTheBrook"
	leaves.mesh = st.commit()
	add_child(leaves)

func advance(delta: float) -> void:
	if not is_instance_valid(_runner):
		return
	_terraces.follow(to_local(_runner.global_position))
	for bed in _beds:
		bed.follow(_runner.global_position)
	_oak.advance(delta)

func reset() -> void:
	if is_instance_valid(_upper_branches):
		_upper_branches.show()
	_upper_branches = null
	if is_instance_valid(_far_grass):
		_far_grass.show()
	_far_grass = null
	for i in _patches.size():
		if is_instance_valid(_patches[i]):
			_patches[i].multimesh = _originals[i]
	if is_instance_valid(_roof):
		_roof.visible = _was_visible
	_patches.clear()
	_originals.clear()
	_beds.clear()
	_roof = null
	_runner = null
