extends Node3D

## "Change can be scary...": Chibi's new bedroom and garden. Solo only.

const HomeShell := preload("res://levels/intro_home/home_shell.gd")
const AdaptivePlayer := preload("res://features/character/chibi_player.tscn")
const HUD := preload("res://ui/hud/touch_controls.gd")
const ITEMS: Array[BuildItemDef] = [
	preload("res://features/building/items/writing_desk/writing_desk.tres"),
	preload("res://features/building/items/milking_stool/milking_stool.tres"),
	preload("res://features/building/items/garden_bench/garden_bench.tres"),
	preload("res://features/building/items/cubby_cabinet/cubby_cabinet.tres"),
	preload("res://features/building/items/moving_crate/moving_crate.tres"),
	preload("res://features/building/items/cloth_book/cloth_book.tres"),
	preload("res://features/building/items/bentwood_tray/bentwood_tray.tres"),
	preload("res://features/building/items/enamel_mug/enamel_mug.tres"),
	preload("res://features/building/items/daisy_vase/daisy_vase.tres"),
	preload("res://features/building/items/mushroom_lamp/mushroom_lamp.tres"),
	preload("res://features/building/items/framed_keepsake/framed_keepsake.tres"),
	preload("res://features/building/items/braided_rug/braided_rug.tres"),
	preload("res://features/building/items/picnic_cushion/picnic_cushion.tres"),
	preload("res://features/building/items/potted_strawberry/potted_strawberry.tres"),
	preload("res://features/building/items/watering_can/watering_can.tres"),
	preload("res://features/building/items/planter_box/planter_box.tres"),
	preload("res://features/building/items/daisy_plug/daisy_plug.tres"),
	preload("res://features/building/items/lavender_plug/lavender_plug.tres"),
]

const SPAWN := Vector3(0.0, 0.02, -2.35)
const DESK_AT := Vector2(1.55, -4.05)
const SAVE_FAILED := "Your room could not be saved. It will try again with your next change."
const FROM_BACKUP := "Your last save was damaged, so the room before it was restored."
const UNREADABLE := "Your saved room could not be read. It has been kept aside."

## The arrangement is the `building` record of the `intro` world scope.
const IN_WORLD_SCOPE := "world"

## Where the arrangement is kept: `IN_WORLD_SCOPE` for the world's own
## record, a file path to keep it there instead (tests), or empty to keep
## nothing. Set before entering the tree.
var save_path := IN_WORLD_SCOPE

## Preview Adaptive on this destination while retaining the legacy route for review.
@export var adaptive_preview := false

## This visit's world session, created in _ready() and freed with the level. Pass it down; never look it up.
var world_session: WorldSession

var layout := BuildLayout.new()
var builder: Builder
## The arrangement's save record, or null when nothing is kept.
var record: BuildRecord

@onready var runner: ParkourController = get_node_or_null("ChibiRunner") as ParkourController
@onready var player: ChibiPlayer = get_node_or_null("ChibiPlayer") as ChibiPlayer
@onready var shell: Node3D = $HomeShell
@onready var arrange_sign: ArrangeSign = $ArrangeSign
@onready var build_view: BuildView = $BuildView
@onready var world_sky: WorldSky = $WorldSky

var _camera_ctrl: ChibiCameraController
var _touch_hud: TouchControlsHUD
var _adaptive := false


func _enter_tree() -> void:
	_adaptive = adaptive_preview or OS.get_cmdline_user_args().has("--adaptive-destinations")
	if not _adaptive:
		return
	# Replace the actor before either controller enters the tree.
	var legacy := get_node_or_null("ChibiRunner")
	if legacy != null:
		legacy.free()
	var player := AdaptivePlayer.instantiate() as ChibiPlayer
	player.name = "ChibiPlayer"
	# The player's reset pose is sampled when it enters the tree.
	(player.get_node("Chibi") as Node3D).transform = Transform3D(Basis(Vector3.UP, PI), SPAWN)
	add_child(player)
	var hud := HUD.new() as TouchControlsHUD
	hud.name = "TouchControlsHUD"
	add_child(hud)


func _ready() -> void:
	var interest: Node3D = player.chibi if _adaptive else runner
	world_session = LivingWorld.open(self, &"intro", interest, true)
	if _adaptive:
		_touch_hud = $TouchControlsHUD
		_touch_hud.bind_adaptive_player(player)
		player.chibi.collision_mask |= HomeShell.BOUNDARY_LAYER
		# The plot barrier blocks the body but must never become a traversal lip
		# or obstruct a clearance query on the adjacent roof.
		var traversal := player.chibi.get_node("TraversalController") as ShTraversalController
		traversal.collision_mask = 1
		traversal.traversal_started.connect(_guard_traversal.bind(traversal))
		world_sky.bind_level(null, _touch_hud.chibi_input, _touch_hud)
	else:
		_camera_ctrl = runner.camera_ctrl
		_touch_hud = runner.touch_hud
		world_sky.bind_level(_camera_ctrl, runner.chibi_input, _touch_hud)
		runner.collision_mask |= HomeShell.BOUNDARY_LAYER
	var active_actor: Node3D = player if _adaptive else runner
	arrange_sign.runner = active_actor
	arrange_sign.activated.connect(build_view.enter)
	build_view.setup(active_actor, _touch_hud, HomeShell.PLOT, shell)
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
	# A rug may lie along the path, but never on the sill, Chibi's start or the pad.
	layout.add_protected(Rect2(-0.6, -2.9, 1.2, 4.65), "Keep the doorway path clear", true)
	layout.add_protected(Rect2(0.35, 0.8, 0.8, 0.9), "Keep the Arrange sign reachable")
	layout.add_protected(Rect2(-0.3, -2.65, 0.6, 0.6), "Keep Chibi's starting spot clear")
	layout.add_protected(Rect2(-0.7, -0.2, 1.4, 0.2), "Keep the doorway sill clear")
	for peg: Array in [[&"north_left", -0.4], [&"north_right", 1.6]]:
		_add_peg(peg[0], peg[1])
	var loaded := SaveLoad.Result.FRESH
	var scope := WorldSaveService.of(world_session).scope if world_session != null else null
	if not save_path.is_empty() and scope != null:
		record = BuildRecord.new(layout)
		if save_path != IN_WORLD_SCOPE:
			record.path_override = save_path
		if scope.register(record):
			loaded = record.load_result
		else:
			record = null
	# A saved room is kept as it is, even with the desk gone.
	if loaded == SaveLoad.Result.FRESH or loaded == SaveLoad.Result.UNREADABLE:
		layout.commit({"id": 0, "def": &"writing_desk", "owner": BuildLayout.LEVEL,
				"surface": &"bedroom_floor", "at": DESK_AT, "yaw": 0.0})
		layout.clear_history()

	var world := BuildWorld.new()
	world.name = "Arrangement"
	add_child(world)
	world.setup(layout)
	builder = Builder.new()
	builder.name = "Builder"
	add_child(builder)
	builder.setup(layout, world, build_view, offered)
	if loaded == SaveLoad.Result.BACKUP:
		builder.warning = FROM_BACKUP
	elif loaded == SaveLoad.Result.UNREADABLE:
		builder.warning = UNREADABLE
	layout.changed.connect(_save)
	build_view.entered.connect(func() -> void: layout.set_visitor(_visitor_position()))
	build_view.leaving.connect(func() -> void: layout.set_visitor(null))
	build_view.leaving.connect(func() -> void:
		if builder.warning == SAVE_FAILED:
			_save())


func _save() -> void:
	if record != null:
		builder.warning = "" if record.save_now() else SAVE_FAILED


## A picture hangs just below its peg, flat to the north wall, facing the room.
func _add_peg(id: StringName, x: float) -> void:
	var peg := BuildSurfaceDef.new()
	peg.id = id
	peg.kind = &"picture_hook"
	peg.label = "picture peg"
	peg.height = 1.36
	peg.area = Rect2(x, -4.97, 0.0, 0.0)
	peg.socket = true
	peg.fixed_facing = true
	layout.add_level_surface(peg)


## Pictures disappear with their wall when it is cut away.
func _process(_delta: float) -> void:
	var shown := (shell.get_node("Walls/North/Full") as Node3D).visible
	for id: StringName in [&"north_left", &"north_right"]:
		layout.set_hidden(id, not shown)


func _add_surface(id: StringName, kind: StringName, label: String, area: Rect2) -> void:
	var surface := BuildSurfaceDef.new()
	surface.id = id
	surface.kind = kind
	surface.label = label
	surface.area = area
	layout.add_level_surface(surface)


func _place_runner_at_spawn() -> void:
	if _adaptive:
		var pose := Transform3D(Basis(Vector3.UP, PI), SPAWN)
		player.travel_to(pose)
		player.orient_camera_to(pose)
		return
	runner.global_position = SPAWN
	runner.rotation.y = PI # Facing south, through the doorway.
	runner.velocity = Vector3.ZERO
	runner.reset_physics_interpolation()
	if is_instance_valid(_camera_ctrl):
		_camera_ctrl.yaw = PI
		_camera_ctrl.reset_after_teleport()


## The boundary should hold; this returns Chibi if a move ever slips past it.
func _physics_process(_delta: float) -> void:
	var at := _visitor_position()
	var inside := Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), HomeShell.OUTLINE)
	if at.y < -2.0 or not inside:
		_place_runner_at_spawn()


func _visitor_position() -> Vector3:
	if _adaptive:
		return player.get_read_view().get_world_position()
	return runner.get_read_view().get_world_position()


## Traversal follows authored target positions directly. Keep its entire route
## inside the plot even when a movable object offers a lip beside the fence.
func _guard_traversal(kind: ShTraversalOffer.Kind, offer: ShTraversalOffer,
		traversal: ShTraversalController) -> void:
	if kind == ShTraversalOffer.Kind.WALL_RUN:
		return
	var start := _visitor_position()
	for step in range(1, 9):
		var point := start.lerp(offer.landing_point_world, float(step) / 8.0)
		var flat := Vector2(point.x, point.z)
		if not Geometry2D.is_point_in_polygon(flat, HomeShell.OUTLINE):
			traversal.cancel_traversal(&"outside_plot")
			return
		for edge in HomeShell.OUTLINE.size():
			var a := HomeShell.OUTLINE[edge]
			var b := HomeShell.OUTLINE[(edge + 1) % HomeShell.OUTLINE.size()]
			if flat.distance_to(Geometry2D.get_closest_point_to_segment(flat, a, b)) < 0.32:
				traversal.cancel_traversal(&"outside_plot")
				return
