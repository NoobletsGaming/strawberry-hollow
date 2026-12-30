extends RefCounted
## Only Chibi's spring arm sees this shell. The original walk surface and
## movement limits remain the authority for feet. Do not treat a climbing
## safety wall as a lens obstruction or a tall tree as an invisible wall.
const GROUND := preload("res://features/hollow/glen/land/ground.gd")
const LAYER := 31
const BIT := 1 << (LAYER-1)
const PATHS := ["MossFloor","FernBank/FernBankWalk","LivingRoots","VelvetBanks",
	"FernBank/FernBankMoss","FernBank/FernBankRoot"]
const REGION := AABB(Vector3(31.25,2.17,-47.25),Vector3(39.75,8.67,22.5))
const CHUNK := 13500 # vertex slots, in complete faces
var _faces := PackedVector3Array()
var _index := PackedInt32Array()
var _cursor := 0
var _frame := Transform3D.IDENTITY
var _local := REGION
var _next := 0
var _prior := false
var _arm: SpringArm3D
var _body: StaticBody3D
var _land: Node3D
var _listening := false
var triangles := 0
var _covered := {}

func mount(land: Node3D, arm: SpringArm3D) -> void:
	_land = land
	_arm = arm
	_body = StaticBody3D.new()
	_body.name = "HillCamera"
	_body.collision_layer = 0
	_body.collision_mask = 0
	_body.set_collision_layer_value(LAYER,true)
	_land.add_child(_body)
	# The main walk floor is excluded along with its high safety walls.
	# A low camera-only slab protects the very first frame on entering,
	# before any background geometry has been indexed. It meets Sunrise
	# under the gate and spans the basin below the curved field walk.
	var floor_guard := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(26.8,.19,18.0)
	floor_guard.shape = slab
	floor_guard.name = "JustBeneathTheClover"
	floor_guard.position = Vector3(44.41,2.195,-36.0)
	_body.add_child(floor_guard)
	# The flat gate and raised banks meet at a vertical step on each
	# side. The lens needs a sloping connection across that short join.
	var seam := PackedVector3Array()
	for side: float in [-1,1]:
		var high := -35.4+side*2.10
		var low := -35.4+side*1.50
		for i in 16:
			var x := 31.01+i*.225
			var a := Vector3(x,2.28,low)
			var c := Vector3(x+.225,GROUND.height(x+.225,high)+.149,high)
			var d := Vector3(x,GROUND.height(x,high)+.149,high)
			for pt: Vector3 in [a,a+Vector3.RIGHT*.225,c,a,c,d]:
				seam.append(pt)
	var ramp := CollisionShape3D.new()
	var shell := ConcavePolygonShape3D.new()
	shell.backface_collision = true
	shell.set_faces(seam)
	ramp.shape = shell
	ramp.name = "TwoLipsOfTheGate"
	_body.add_child(ramp)

func advance(feet: Vector3, stage: int) -> void:
	var near := feet.x >= 27.8 and (stage >= 2 or feet.x <= 49.1)
	if _listening != near:
		if near:
			_prior = (_arm.collision_mask & BIT) != 0
			_arm.collision_mask |= BIT
		else:
			_remove()
		_listening = near
	if not near:
		return
	# Spread the work over the approach. A restored high-bank save gets
	# its full shell immediately, before the camera can pass the arch.
	# Split large meshes into independent pieces, too. Filtering the entire
	# woodland in one frame would hitch even if only a small corner is used.
	while _next < PATHS.size():
		_cover_next()
		if feet.x < 51.0:
			return

func _cover_next() -> void:
	if _faces.is_empty():
		var node: MeshInstance3D = _land.get_node_or_null(PATHS[_next])
		if not node or not node.mesh:
			_next += 1
			return
		# All glen sculpt surfaces are indexed. Read their source geometry
		# directly instead of having Godot generate a full triangle cache.
		var arrays := node.mesh.surface_get_arrays(0)
		_faces = arrays[Mesh.ARRAY_VERTEX]
		_index = arrays[Mesh.ARRAY_INDEX]
		_frame = _land.global_transform.affine_inverse()*node.global_transform
		_local = _frame.affine_inverse()*REGION
		# Give the near plane, not just the ray down its centre, room
		# above the visible grass on oblique and uphill views.
		if _next in [0,1]:
			_frame.origin.y += .121
		_cursor = 0
	var end := mini(_cursor+CHUNK,_index.size())
	var shell := PackedVector3Array()
	for n in range(_cursor,end,3):
		var a := _faces[_index[n]]
		var b := _faces[_index[n+1]]
		var c := _faces[_index[n+2]]
		if _local.has_point(a) or _local.has_point(b) or _local.has_point(c):
			shell.append(a)
			shell.append(b)
			shell.append(c)
	_cursor = end
	if _cursor == _index.size():
		_index = PackedInt32Array()
		_next += 1
		_faces = PackedVector3Array()
	if shell.is_empty():
		return
	triangles += shell.size()/3
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(shell)
	var child := CollisionShape3D.new()
	child.name = "Canopy%d" % _body.get_child_count()
	child.transform = _frame
	child.shape = shape
	_body.add_child(child)

## The mossy lips around both pools are created only on the hill.
## Cover the actual surfaces as soon as they enter the walking scene.
func surface(node: MeshInstance3D, lift := .0) -> void:
	if not is_instance_valid(node) or not node.mesh or _covered.has(node.get_instance_id()) or not is_instance_valid(_body):
		return
	var shape := node.mesh.create_trimesh_shape()
	if not shape:
		return
	_covered[node.get_instance_id()] = true
	shape.backface_collision = true
	var child := CollisionShape3D.new()
	child.transform = _land.global_transform.affine_inverse()*node.global_transform
	child.position.y += lift
	child.name = "Below"+node.name
	child.shape = shape
	_body.add_child(child)

## A knitted or planked walkway has real gaps, unlike the ground. The
## lens follows the entire walking span, including the space between leaves.
func cover(span: Node3D, faces: PackedVector3Array, lift: float) -> CollisionShape3D:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var child := CollisionShape3D.new()
	child.transform = _land.global_transform.affine_inverse()*span.global_transform
	child.position.y += lift
	child.name = "Over"+span.name
	child.shape = shape
	_body.add_child(child)
	return child

func _remove() -> void:
	if _listening and is_instance_valid(_arm) and not _prior:
		_arm.collision_mask &= ~BIT

func release() -> void:
	_index = PackedInt32Array()
	_faces = PackedVector3Array()
	_remove()
	_listening = false
	if is_instance_valid(_body):
		_body.queue_free()
	_arm = null
	_land = null
	_body = null
	_covered.clear()
