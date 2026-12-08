extends Node3D

## "Change can be scary...": Chibi's new bedroom and garden. Solo only.

const HomeShell := preload("res://levels/intro_home/home_shell.gd")
const DESK := preload("res://assets/temp_placeholder/handoff_starter/writing_desk.glb")

const SPAWN := Vector3(0.0, 0.02, -2.35)
const DESK_POSITION := Vector3(1.55, 0.0, -4.05)

@onready var runner: ParkourController = $ChibiRunner
@onready var shell: Node3D = $HomeShell
@onready var arrange_sign: ArrangeSign = $ArrangeSign
@onready var build_view: BuildView = $BuildView


func _ready() -> void:
	runner.collision_mask |= HomeShell.BOUNDARY_LAYER
	_add_starting_desk()
	arrange_sign.runner = runner
	arrange_sign.activated.connect(build_view.enter)
	build_view.setup(runner, HomeShell.PLOT, shell)
	build_view.entered.connect(func() -> void: arrange_sign.enabled = false)
	build_view.exited.connect(func() -> void: arrange_sign.enabled = true)
	_place_runner_at_spawn()


## Stand-in until the layout data owns the desk.
func _add_starting_desk() -> void:
	var desk := DESK.instantiate() as Node3D
	desk.name = "StartingDesk"
	desk.position = DESK_POSITION
	add_child(desk)
	var body := StaticBody3D.new()
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.30, 0.70, 0.65)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = 0.35
	body.add_child(collision)
	desk.add_child(body)


func _place_runner_at_spawn() -> void:
	runner.global_position = SPAWN
	runner.rotation.y = PI # Facing south, through the doorway.
	runner.velocity = Vector3.ZERO
	runner.reset_physics_interpolation()
	if runner.camera_ctrl != null:
		runner.camera_ctrl.yaw = PI
		runner.camera_ctrl.reset_after_teleport()


## The boundary should hold; this returns Chibi if a move ever slips past it.
func _physics_process(_delta: float) -> void:
	var at := runner.global_position
	var inside := Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), HomeShell.OUTLINE)
	if at.y < -2.0 or not inside:
		_place_runner_at_spawn()
