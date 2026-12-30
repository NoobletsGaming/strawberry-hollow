extends Node3D
## A portable cradle for one or two pots. +Z points away from the carrier.
## The owner mounts this node, transfers plants and decides when to carry it.

const ART := preload("res://features/hollow/glen/blooms/river_yoke_craft.gd")
const ARMS := preload("res://features/hollow/glen/carried.gd")
const POT_SCALE := 0.30
const SOIL_LEVEL := 0.165
const MAX_PLANT_SCALE := 0.26
const SEAT_Z := 0.038
const SEAT_X := 0.109
const PALM_X := 0.150
const PALM_Y := -0.036
const PALM_Z := -0.050

static var _tray_meshes: Dictionary = {}
static var _pot_mesh: ArrayMesh

var _built := false
var _count := 0
var _tray: MeshInstance3D
var _pot_nodes: Array[Node3D] = []
var _hands: ARMS

func setup(count := 1) -> void:
	if not _built:
		_built = true
		_tray = MeshInstance3D.new()
		_tray.name = "BoundTwigTray"
		add_child(_tray)
		if _pot_mesh == null:
			_pot_mesh = ART.pot()
		for i in range(2):
			var frame := Node3D.new()
			frame.name = "RemovablePot%d" % i
			add_child(frame)
			var pottery := MeshInstance3D.new()
			pottery.name = "CoirLinedPot"
			pottery.mesh = _pot_mesh
			frame.add_child(pottery)
			_pot_nodes.append(frame)
		hide()
	pots(count)

## Change the number of pots without replacing their nodes or the hand rig.
func pots(count: int) -> void:
	if not _built:
		setup(count)
		return
	var n := clampi(count, 1, 2)
	if n == _count:
		return
	_count = n
	var seats: Array[Vector3] = []
	for i in range(_count):
		seats.append(_seat(i))
	if not _tray_meshes.has(_count):
		_tray_meshes[_count] = ART.tray(_count, seats)
	_tray.mesh = _tray_meshes[_count]
	for i in range(2):
		_pot_nodes[i].visible = i < _count
		if i < _count:
			_pot_nodes[i].transform = pot_mount(i)

func _seat(index: int) -> Vector3:
	var x := 0.0 if _count == 1 else (-SEAT_X if index == 0 else SEAT_X)
	return Vector3(x, 0.0, SEAT_Z)

func pot_count() -> int:
	return _count

## The pot frame includes the real pottery scale. The caller may hide an
## individual pot while transferring it. The yoke retains ownership of nodes.
func pot_node(index: int) -> Node3D:
	return _pot_nodes[index] if index >= 0 and index < _count else null

func pot_mount(index: int) -> Transform3D:
	if index < 0 or index >= _count:
		return Transform3D.IDENTITY
	return Transform3D(Basis.from_scale(Vector3.ONE * POT_SCALE), _seat(index))

## Plant origin is the earth surface. Limit the display size while carried so
## the leaves stay ahead of the face. This is local to the yoke, not the pot.
func plant_mount(index: int, display_size := 0.30) -> Transform3D:
	if index < 0 or index >= _count:
		return Transform3D.IDENTITY
	var size := clampf(display_size, 0.01, MAX_PLANT_SCALE) if is_finite(display_size) else MAX_PLANT_SCALE
	var soil := pot_mount(index) * Vector3(0, SOIL_LEVEL, 0)
	return Transform3D(Basis.from_scale(Vector3.ONE * size), soil)

## The order matches carried.gd's right hand, then left hand.
func palm_points() -> Array[Vector3]:
	return [Vector3(-PALM_X, PALM_Y, PALM_Z), Vector3(PALM_X, PALM_Y, PALM_Z)]

## Bind the same gait-preserving modifier used for the river board. The
## meeting supplies the existing torso turn helper. Call held() to engage it.
func begin(skeleton: Skeleton3D, meeting: Node, count := 1) -> bool:
	if not is_instance_valid(skeleton) or not is_instance_valid(meeting) or not meeting.has_method("_turn"):
		return false
	for bone: String in ["upperarm_l", "lowerarm_l", "hand_l", "upperarm_r", "lowerarm_r", "hand_r"]:
		if skeleton.find_bone(bone) < 0:
			return false
	setup(count)
	if is_instance_valid(_hands) and _hands.get_parent() == skeleton and _hands.meeting == meeting:
		return true
	release()
	_hands = ARMS.new()
	_hands.name = "CarryNurseryPots"
	_hands.active = false
	_hands.meeting = meeting
	_hands.bundle = self
	skeleton.add_child(_hands)
	return true

## Engage gradually while the owner keeps calling this during the hold.
func held(delta: float) -> bool:
	if not is_instance_valid(_hands) or not is_finite(delta) or delta < 0.0:
		return false
	_hands.strength = move_toward(_hands.strength, 1.0, delta * 6.0)
	_hands.active = true
	show()
	return true

## Stow immediately without destroying the hand modifier. The owner handles
## any visible transfer before calling this.
func stow() -> void:
	if is_instance_valid(_hands):
		_hands.active = false
		_hands.strength = 0.0
	hide()

## Detach the modifier and hide the tray. The owner can reuse the art later.
func release() -> void:
	stow()
	if is_instance_valid(_hands):
		_hands.queue_free()
	_hands = null

func end() -> void:
	release()
