extends Node
class_name ReactiveGrassInteraction

const ENTER_RADIUS := 9.0
const EXIT_RADIUS := 11.0
const GRASS_INTERACTION_LAYER := ChibiCameraController.GRASS_INTERACTION_LAYER

@export var runner: ParkourController
@export var grass_sources: Array[Node] = []

var response_enabled := true
var _grass_system: Node
var _grass_proxy: MeshInstance3D
var _grass_active := false
var _render_interaction := false


func _ready() -> void:
	process_priority = -1
	if runner != null:
		bind_runner(runner, grass_sources)


func bind_runner(target_runner: ParkourController, sources: Array[Node]) -> void:
	if _grass_active:
		_deactivate_sources()
		_set_global_interaction(false)
	_grass_active = false
	set_process(false)
	if is_instance_valid(_grass_proxy):
		_grass_proxy.visible = false
	if is_instance_valid(_grass_proxy) and _grass_proxy.get_parent() != target_runner:
		_grass_proxy.queue_free()
		_grass_proxy = null
	runner = target_runner
	grass_sources = sources.duplicate()
	response_enabled = not OS.get_cmdline_user_args().has("--vegetation-response=off")
	_setup_runtime()


func _setup_runtime() -> void:
	if not is_inside_tree() or not is_instance_valid(runner):
		return
	_grass_system = get_tree().root.get_node_or_null("SimpleGrass")
	if not is_instance_valid(_grass_system):
		set_process(false)
		return
	_grass_system.set_process(true)
	_render_interaction = response_enabled and DisplayServer.get_name() != "headless"
	if _render_interaction:
		_ensure_proxy()
	set_process(_render_interaction)
	if not _render_interaction:
		_deactivate_sources()
		_set_global_interaction(false)


func _ensure_proxy() -> void:
	if is_instance_valid(_grass_proxy) and _grass_proxy.get_parent() == runner:
		return
	var sphere := SphereMesh.new()
	sphere.radius = 0.37
	sphere.height = 0.74
	_grass_proxy = MeshInstance3D.new()
	_grass_proxy.name = "GrassInteractionProxy"
	_grass_proxy.mesh = sphere
	_grass_proxy.layers = 1 << (GRASS_INTERACTION_LAYER - 1)
	_grass_proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grass_proxy.position.y = 0.24
	_grass_proxy.visible = false
	runner.add_child(_grass_proxy)


func _process(_delta: float) -> void:
	if not _render_interaction or not is_instance_valid(runner) or not is_instance_valid(_grass_system):
		return
	var player := runner.get_global_transform_interpolated().origin
	var active_radius := EXIT_RADIUS if _grass_active else ENTER_RADIUS
	var near_grass := false
	for source in grass_sources:
		if not is_instance_valid(source) or not source.has_method("update_grass_interaction"):
			continue
		near_grass = bool(source.call("update_grass_interaction", player, active_radius)) or near_grass
	if near_grass:
		_grass_system.call("set_player_position", player)
	if near_grass != _grass_active:
		_grass_active = near_grass
		_grass_proxy.visible = near_grass
		_set_global_interaction(near_grass)


func _deactivate_sources() -> void:
	for source in grass_sources:
		if is_instance_valid(source) and source.has_method("deactivate_interaction"):
			source.call("deactivate_interaction")


func _set_global_interaction(active: bool) -> void:
	if is_instance_valid(_grass_system):
		_grass_system.call("set_interactive", active)


func _exit_tree() -> void:
	_deactivate_sources()
	_set_global_interaction(false)
	if is_instance_valid(_grass_system):
		_grass_system.set_process(false)
	if is_instance_valid(_grass_proxy):
		_grass_proxy.visible = false
		_grass_proxy.queue_free()
	_grass_proxy = null
	_grass_active = false
