extends Node3D

## "Change can be scary...": Chibi's new bedroom and garden. Solo only.

const HomeShell := preload("res://levels/intro_home/home_shell.gd")
const ITEMS: Array[BuildItemDef] = [
	preload("res://features/building/items/writing_desk/writing_desk.tres"),
	preload("res://features/building/items/bentwood_tray/bentwood_tray.tres"),
	preload("res://features/building/items/cloth_book/cloth_book.tres"),
]

const SPAWN := Vector3(0.0, 0.02, -2.35)
const DESK_AT := Vector2(1.55, -4.05)

var layout := BuildLayout.new()
var builder: Builder

@onready var runner: ParkourController = $ChibiRunner
@onready var shell: Node3D = $HomeShell
@onready var arrange_sign: ArrangeSign = $ArrangeSign
@onready var build_view: BuildView = $BuildView


func _ready() -> void:
	runner.collision_mask |= HomeShell.BOUNDARY_LAYER
	arrange_sign.runner = runner
	arrange_sign.activated.connect(build_view.enter)
	build_view.setup(runner, HomeShell.PLOT, shell)
	_set_up_building()
	build_view.entered.connect(func() -> void: arrange_sign.enabled = false)
	build_view.exited.connect(func() -> void: arrange_sign.enabled = true)
	_place_runner_at_spawn()


## What this home offers to arrange, where things may go, and what stays clear.
func _set_up_building() -> void:
	var offered: Array[StringName] = []
	for def in ITEMS:
		layout.add_def(def)
		offered.append(def.id)
	_add_surface(&"bedroom_floor", &"floor", "floor", Rect2(-3.0, -5.0, 6.0, 5.0))
	# Inside the fence, and clear of the south wall's thickness.
	_add_surface(&"garden_ground", &"ground", "grass", Rect2(-3.95, 0.15, 7.9, 5.8))
	layout.add_obstacle("bed", Vector2(-1.9, -3.7), Vector2(1.05, 1.9), 0.84)
	layout.add_obstacle("sign", Vector2(1.45, 1.25), Vector2(0.45, 0.45), 1.1)
	layout.add_obstacle("window sill", Vector2(-2.94, -2.5), Vector2(0.12, 1.32), 0.04, 0.0, 0.88)
	layout.add_protected(Rect2(-0.6, -2.9, 1.2, 4.65), "Keep the doorway path clear")
	layout.add_protected(Rect2(0.35, 0.8, 0.8, 0.9), "Keep the Arrange sign reachable")
	layout.commit({"id": 0, "def": &"writing_desk", "owner": BuildLayout.LEVEL,
			"surface": &"bedroom_floor", "at": DESK_AT, "yaw": 0.0})

	var world := BuildWorld.new()
	world.name = "Arrangement"
	add_child(world)
	world.setup(layout)
	builder = Builder.new()
	builder.name = "Builder"
	add_child(builder)
	builder.setup(layout, world, build_view, offered)


func _add_surface(id: StringName, kind: StringName, label: String, area: Rect2) -> void:
	var surface := BuildSurfaceDef.new()
	surface.id = id
	surface.kind = kind
	surface.label = label
	surface.area = area
	layout.add_level_surface(surface)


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
