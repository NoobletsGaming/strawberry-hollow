extends Node3D
## A cancellable sewing gesture. The caller owns the mode, camera, input lock
## and inventory change. advance() reports the final needle contact once.

const BAG := preload("res://features/hollow/glen/blooms/satchel.gd")
const HANDS := preload("res://features/hollow/glen/blooms/stitch_hands.gd")
const THREAD := preload("res://features/hollow/glen/blooms/stitch_thread.gd")

var _glen: Node3D
var _rig: Skeleton3D
var _meeting: Node
var _bag: BAG
var _hands: HANDS
var _thread: THREAD
var _strap: Node3D
var _strap_rest := Transform3D.IDENTITY
var _strap_visible := true
var _mount_bone := &"spine_02"
var _mount_rest := Transform3D.IDENTITY
var _bag_visible := true
var _time := 0.0
var _active := false
var _contacted := false


func setup(glen: Node3D) -> void:
	if _active:
		finish()
	_glen = glen
	if not is_instance_valid(glen):
		return
	_rig = glen.opening.player_skeleton()
	_meeting = glen.route.meeting
	if _thread == null:
		_thread = THREAD.new()
		_thread.name = "NeedleAndFlax"
		add_child(_thread)
		_thread.setup()


func begin(bag: BAG) -> bool:
	if _active or not is_instance_valid(_glen) or not is_instance_valid(_rig) \
			or not is_instance_valid(_meeting) or not is_instance_valid(bag):
		return false
	for bone: String in ["spine_02", "upperarm_l", "lowerarm_l", "hand_l", "upperarm_r", "lowerarm_r", "hand_r"]:
		if _rig.find_bone(bone) < 0:
			return false
	var attachment := bag.get_parent() as BoneAttachment3D
	if not is_instance_valid(attachment):
		return false
	# Capture the real attachment before moving it. A failed detach leaves the
	# original bag and the caller's state untouched.
	var start := _rig.global_transform.affine_inverse() * bag.global_transform
	_bag_visible = bag.visible
	_mount_bone = StringName(attachment.bone_name)
	_mount_rest = bag.transform
	if not bag.detach_from_bone(self, true):
		return false
	_bag = bag
	_bag.visible = true
	_bag.set_open(false)
	_bag.advance(1.0)
	_strap = _bag.get_node_or_null("GrassShoulderStrap") as Node3D
	if is_instance_valid(_strap):
		_strap_rest = _strap.transform
		_strap_visible = _strap.visible
	_hands = HANDS.new()
	_hands.active = false
	_hands.name = "SatchelSewingHands"
	_hands.meeting = _meeting
	_hands.bag = _bag
	_hands.thread = _thread
	_hands.strap = _strap
	_hands.strap_rest = _strap_rest
	_hands.origin = start
	_rig.add_child(_hands)
	_time = 0.0
	_contacted = false
	_active = true
	return true


func advance(delta: float) -> bool:
	if not _active or not is_finite(delta) or delta <= 0.0:
		return false
	_time = minf(HANDS.TOTAL, _time + delta)
	if is_instance_valid(_hands):
		_hands.elapsed = _time
		_hands.sew_now()
	if not _contacted and _time >= HANDS.CONTACT:
		_contacted = true
		return true
	return false


func done() -> bool:
	return _active and _time >= HANDS.TOTAL


func palm_errors() -> Vector2:
	return _hands.palm_error if is_instance_valid(_hands) else Vector2.INF


func shot() -> Dictionary:
	if not is_instance_valid(_rig) or not is_instance_valid(_glen):
		return {"eye": Vector3.ZERO, "aim": Vector3.ZERO, "fov": 43.0}
	var viewport_size := get_viewport().get_visible_rect().size
	var portrait := viewport_size.x < viewport_size.y * 0.90
	# Look back across the sewing hand. Keep the knot above the captions
	# and leave air above the petals in both orientations.
	var eye := Vector3(-.766, 1.005, 1.729)
	var aim := Vector3(.342, .602, .322)
	if portrait:
		eye = Vector3(-.93, 1.03, 1.53)
		aim = Vector3(-.026, .536, .16)
	return {"eye": _glen.to_local(_rig.to_global(eye)), "aim": _glen.to_local(_rig.to_global(aim)),
		"fov": 47.0 if portrait else 46.0}


func finish() -> void:
	if is_instance_valid(_hands):
		_hands.active = false
		_hands.queue_free()
	_hands = null
	if is_instance_valid(_thread):
		_thread.hide()
	if is_instance_valid(_strap):
		_strap.transform = _strap_rest
		_strap.visible = _strap_visible
	if is_instance_valid(_bag):
		_bag.set_open(false)
		if is_instance_valid(_rig) and _bag.attach_to(_rig, _mount_bone):
			_bag.transform = _mount_rest
			_bag.visible = _bag_visible
		else:
			_bag.hide()
	_bag = null
	_strap = null
	_active = false
	_contacted = false
	_time = 0.0
