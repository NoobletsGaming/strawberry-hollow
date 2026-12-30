extends Node3D
## Wearable travel satchel. The root is in the pouch's centre, with its outer
## flap facing -Z and the wearer's chest toward +Z in model coordinates.
## The owner supplies capacity, contents and opening. This owns presentation.

const ART := preload("res://features/hollow/glen/blooms/satchel_craft.gd")
const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const MAX_TIER := 3
const MAX_SLOTS := 4
const MOUTH := Vector3(0.0, 0.153, 0.0)
const RAISED := 2.67
const HINGE := Vector3(0.0, 0.0, 0.055)
const CLASP := Vector3(0.0, -0.185, -0.155)

var _built := false
var _tier := 0
var _level := 0.0
var _target_open := 0.0
var _open := 0.0
var _items: Array[Dictionary] = []
var _pouch: Node3D
var _hinge: Node3D
var _strap: MeshInstance3D
var _body: MeshInstance3D
var _flap: MeshInstance3D
var _pockets: Array[MeshInstance3D] = []
var _roll: MeshInstance3D
var _slots: Array[MeshInstance3D] = []
var _bone_mount: BoneAttachment3D


func setup(tier := 0) -> void:
	if _built:
		return
	_tier = clampi(tier, 0, MAX_TIER)
	_level = float(_tier)
	_built = true
	_strap = _piece(self, "GrassShoulderStrap", ART.strap())
	_pouch = Node3D.new()
	_pouch.name = "Pouch"
	_pouch.position = MOUTH
	add_child(_pouch)
	_body = _piece(_pouch, "FoldedLeafBody", ART.body())
	_body.position = -MOUTH
	_hinge = Node3D.new()
	_hinge.name = "FlapHinge"
	_hinge.position = HINGE
	_pouch.add_child(_hinge)
	_flap = _piece(_hinge, "EmbroideredLeafFlap", ART.flap())
	for side in [-1.0, 1.0]:
		var pocket := _piece(_pouch, "SidePocket", ART.pocket(side))
		pocket.position = Vector3(side * 0.174, -0.137, 0.0)
		_pockets.append(pocket)
	_roll = _piece(_pouch, "TiedLeafRoll", ART.roll())
	_roll.position = Vector3(0.0, -0.320, 0.0)
	for i in MAX_SLOTS:
		_slots.append(_piece(_pouch, "Supply%d" % i, null))
	_refresh_items()
	_apply()


func set_capacity(tier: int) -> void:
	_tier = clampi(tier, 0, MAX_TIER)
	if not _built:
		_level = float(_tier)


func capacity() -> int:
	return _tier


func set_open(value: bool) -> void:
	_target_open = 1.0 if value else 0.0
	if not _built:
		_open = _target_open


func present(items: Array) -> void:
	## Each visible item is a {kind, code} dictionary. Supported kinds are
	## seed, parcel, gift, moss, bark, leaves and brush. The code is a seed line.
	var valid: Array[Dictionary] = []
	for item in items:
		if not item is Dictionary:
			continue
		var kind := String(item.get("kind", ""))
		if kind not in ART.KINDS:
			continue
		var code := String(item.get("code", "0000"))
		valid.append({"kind": kind, "code": code if BOOK.valid(code) else "0000"})
		if valid.size() == MAX_SLOTS:
			break
	if valid == _items:
		return
	_items = valid
	if _built:
		_refresh_items()
		_apply()


func advance(delta: float, _hour := 12.0) -> void:
	if not _built or not is_finite(delta) or delta < 0.0:
		return
	_level = move_toward(_level, float(_tier), delta * 2.0)
	_open = move_toward(_open, _target_open, delta * 1.9)
	_apply()


func attachment() -> Transform3D:
	## Harness point in satchel space. Mount this point to the torso's rest pose.
	return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.153, 0.095))


static func default_mount() -> Transform3D:
	## Skeleton-space rest location of the harness point on the upper back.
	return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.760, -0.130))


func attach_to(skeleton: Skeleton3D, bone_name: StringName = &"spine_02",
		model_mount := Transform3D.IDENTITY) -> bool:
	## model_mount is the desired attachment() transform in skeleton rest space.
	## Identity selects default_mount(). A missing bone leaves the old mount intact.
	if not is_instance_valid(skeleton):
		return false
	var bone := skeleton.find_bone(String(bone_name))
	if bone < 0:
		return false
	if not _built:
		setup(_tier)
	var mount: Transform3D = default_mount() if model_mount.is_equal_approx(Transform3D.IDENTITY) else model_mount
	var previous := _bone_mount
	var node := BoneAttachment3D.new()
	node.name = "SatchelAttachment"
	node.bone_name = bone_name
	skeleton.add_child(node)
	if get_parent() == null:
		node.add_child(self)
	else:
		reparent(node, false)
	transform = skeleton.get_bone_global_rest(bone).affine_inverse() * mount * attachment().affine_inverse()
	_bone_mount = node
	if is_instance_valid(previous):
		if previous.is_inside_tree():
			previous.queue_free()
		else:
			previous.free()
	return true


func detach_from_bone(destination: Node3D, keep_global := true) -> bool:
	## Move the satchel to a caller-owned parent before removing its attachment.
	if not is_instance_valid(_bone_mount) or not is_instance_valid(destination) \
			or destination == _bone_mount or destination == self or is_ancestor_of(destination):
		return false
	var previous := _bone_mount
	reparent(destination, keep_global)
	_bone_mount = null
	if previous.is_inside_tree():
		previous.queue_free()
	else:
		previous.free()
	return true


func grip() -> Transform3D:
	## The clasp follows the hinged leaf, including while the flap is open.
	var hinge_pose := Transform3D(Basis(Vector3.RIGHT, RAISED * smoothstep(0.0, 1.0, _open)), HINGE)
	var at := _pouch_pose() * hinge_pose * Transform3D(Basis(Vector3.UP, PI), CLASP)
	return Transform3D(at.basis.orthonormalized(), at.origin)


func opening_anchor() -> Transform3D:
	var at := _pouch_pose() * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 0.005, -0.015))
	return Transform3D(at.basis.orthonormalized(), at.origin)


func slot_anchor(index: int) -> Transform3D:
	if index < 0 or index >= _tier + 1 or index >= MAX_SLOTS:
		return Transform3D.IDENTITY
	var at := _pouch_pose() * _slot_pose(index)
	return Transform3D(at.basis.orthonormalized(), at.origin)


func camera_anchor() -> Transform3D:
	var eye := Vector3(0.48, 0.38, -0.74)
	return Transform3D(Basis.looking_at(Vector3(0.0, 0.015, -0.065) - eye, Vector3.UP), eye)


func front_bounds() -> AABB:
	if not _built:
		return AABB()
	var bounds := _strap.transform * _strap.mesh.get_aabb()
	var pouch_pose := _pouch_pose()
	bounds = bounds.merge(pouch_pose * _body.transform * _body.mesh.get_aabb())
	bounds = bounds.merge(pouch_pose * _hinge.transform * _flap.transform * _flap.mesh.get_aabb())
	for pocket in _pockets:
		if pocket.visible:
			bounds = bounds.merge(pouch_pose * pocket.transform * pocket.mesh.get_aabb())
	if _roll.visible:
		bounds = bounds.merge(pouch_pose * _roll.transform * _roll.mesh.get_aabb())
	for slot in _slots:
		if slot.visible and slot.mesh != null:
			bounds = bounds.merge(pouch_pose * slot.transform * slot.mesh.get_aabb())
	return bounds


func _pouch_pose() -> Transform3D:
	var size := Vector3(1.0 + 0.065 * _level, 1.0 + 0.030 * _level, 1.0 + 0.050 * _level)
	return Transform3D(Basis.IDENTITY.scaled(size), MOUTH)


func _slot_pose(index: int) -> Transform3D:
	var count := _tier + 1
	var x := 0.0 if count == 1 else lerpf(-0.113, 0.113, float(index) / float(count - 1))
	var z := -0.010 if index % 2 == 0 else 0.012
	var y := -0.068 + (0.097 if index == 0 else .075) * smoothstep(0.0, 1.0, _open)
	var turn := Basis(Vector3.BACK, (float(index) - float(count - 1) * 0.5) * 0.035)
	return Transform3D((turn * Basis(Vector3.RIGHT, .09)).scaled_local(Vector3.ONE * (1.35 if index == 0 and count <= 2 else 1.035)), Vector3(x, y, z))


func _refresh_items() -> void:
	for i in MAX_SLOTS:
		_slots[i].mesh = ART.supply(_items[i].kind, _items[i].code) if i < _items.size() else null


func _apply() -> void:
	if not _built:
		return
	_pouch.transform = _pouch_pose()
	_hinge.rotation.x = RAISED * smoothstep(0.0, 1.0, _open)
	for i in _pockets.size():
		var amount := smoothstep(float(i) + 0.05, float(i) + 1.0, _level)
		_pockets[i].visible = amount > 0.001
		_pockets[i].scale = Vector3.ONE * maxf(0.001, amount)
	var roll_amount := smoothstep(2.05, 3.0, _level)
	_roll.visible = roll_amount > 0.001
	_roll.scale = Vector3.ONE * maxf(0.001, roll_amount)
	for i in _slots.size():
		_slots[i].visible = i < _items.size() and i <= _tier and _open > 0.08
		_slots[i].transform = _slot_pose(i)


func _piece(parent: Node3D, title: String, mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	node.material_override = ART.material()
	parent.add_child(node)
	return node
