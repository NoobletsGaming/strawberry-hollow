extends Node3D
## This is the board from the wrack bed, held across both arms. Reuse
## the leaf-bundle motor so that travelling at any speed keeps the palms
## on the grain. The board never goes into the small-things satchel.
const ARMS := preload("res://features/hollow/glen/carried.gd")
const DRIFT := preload("res://features/hollow/glen/land/stormfall.gd")
const FIX := preload("res://features/hollow/glen/land/bridge_repair.gd")
var hands: ARMS
var board: MeshInstance3D
var board_frame := Transform3D(Basis(Vector3.UP,PI*.5),Vector3.ZERO)

func setup(shore: Node3D) -> void:
	hide()
	board = MeshInstance3D.new()
	board.mesh = shore.storm.item_node().mesh
	board.transform = board_frame
	add_child(board)
	hands = ARMS.new()
	hands.name = "CarryAcrossBothArms"
	hands.active = false
	hands.meeting = shore.glen.opening.meeting
	hands.bundle = self
	shore.glen.opening.player_skeleton().add_child(hands)

func release() -> void:
	stow()
	if is_instance_valid(hands):
		hands.queue_free()
	hands = null

func palm_points() -> Array[Vector3]:
	return [Vector3(-.14,-.024,-.048),Vector3(.14,-.024,-.048)]

func stow() -> void:
	if is_instance_valid(hands):
		hands.active = false
	hide()

func held(delta: float) -> void:
	hands.strength = move_toward(hands.strength,1.0,delta*6.0)
	hands.active = true
	show()

func lay_out() -> void:
	hands.active = false
	transform = FIX._board_pose(0,0.0)*board_frame.affine_inverse()
	show()

func lift(task: Node, storm: DRIFT) -> void:
	hands.active = false
	task._seed.hide()
	var start := DRIFT.item_pose()*board_frame.affine_inverse()
	hands.transfer(task,true,storm.global_transform*start)
	storm.item_node().visible = not visible and not storm._taken
	if task.progress > .60:
		hands.strength = 1.0
