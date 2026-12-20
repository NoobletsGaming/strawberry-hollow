class_name RunnerGrassImpact
extends Node3D

## Session-local grass contact for a runner. This world is never registered
## with SaveHub or the living world's simulation service.
const IMPACTS_GRASS := &"ImpactsGrass"
const DEFAULT_RADIUS := 0.37
# The runner's ribbon anchor sits at 0.55 m above its feet.
const DEFAULT_WAIST_OFFSET := 0.55
const DEFAULT_STRENGTH := 1.0

var world := SimWorld.new()
var runner_entity := -1

var _read_view: ChibiRunnerReadView
var _actor_view: ChibiActorReadView
var _sphere: MeshInstance3D
var _sphere_mesh: SphereMesh
var _show_sphere := false


func _ready() -> void:
	_show_sphere = OS.get_cmdline_user_args().has("--show-grass-impact")
	_sphere_mesh = SphereMesh.new()
	_sphere_mesh.radius = DEFAULT_RADIUS
	_sphere_mesh.height = DEFAULT_RADIUS * 2.0
	var white := StandardMaterial3D.new()
	white.albedo_color = Color.WHITE
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sphere = MeshInstance3D.new()
	_sphere.name = "ImpactSphere"
	_sphere.mesh = _sphere_mesh
	_sphere.material_override = white
	_sphere.top_level = true
	_sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sphere.visible = false
	add_child(_sphere)


## Bind one runner to this session. Rebinding removes the previous entity.
func bind_runner(runner: ParkourController) -> void:
	unbind_runner()
	if not is_instance_valid(runner):
		return
	_read_view = runner.get_read_view()
	_spawn_impact()


## Bind the Adaptive actor without depending on the legacy runner.
func bind_actor(view: ChibiActorReadView) -> void:
	unbind_runner()
	if view == null or not view.is_available():
		return
	_actor_view = view
	_spawn_impact()


func _spawn_impact() -> void:
	runner_entity = world.spawn({
		IMPACTS_GRASS: {
			&"radius": DEFAULT_RADIUS,
			&"waist_offset": DEFAULT_WAIST_OFFSET,
			&"strength": DEFAULT_STRENGTH,
		}
	})


func unbind_runner() -> void:
	if runner_entity >= 0:
		world.despawn(runner_entity)
	runner_entity = -1
	_read_view = null
	_actor_view = null
	if is_instance_valid(_sphere):
		_sphere.visible = false


## Removing the component stops contact at the next sample.
func remove_impact() -> bool:
	var removed := world.remove_component(runner_entity, IMPACTS_GRASS)
	if is_instance_valid(_sphere):
		_sphere.visible = false
	return removed


func restore_impact() -> bool:
	return world.add_component(runner_entity, IMPACTS_GRASS, {
		&"radius": DEFAULT_RADIUS,
		&"waist_offset": DEFAULT_WAIST_OFFSET,
		&"strength": DEFAULT_STRENGTH,
	})


## Update the waist sphere from the component and interpolated runner
## transform, then read its world-space shape for contact.
func sample_impact() -> Dictionary:
	var source_available := (_read_view != null and _read_view.is_available()) or (_actor_view != null and _actor_view.is_available())
	if not source_available or not world.has_component(runner_entity, IMPACTS_GRASS) \
			or not is_instance_valid(_sphere) or not _sphere.is_inside_tree():
		if is_instance_valid(_sphere):
			_sphere.visible = false
		return {}
	var radius := maxf(float(world.get_field(runner_entity, IMPACTS_GRASS, &"radius", DEFAULT_RADIUS)), 0.001)
	var offset := float(world.get_field(runner_entity, IMPACTS_GRASS, &"waist_offset", DEFAULT_WAIST_OFFSET))
	var strength := clampf(float(world.get_field(runner_entity, IMPACTS_GRASS, &"strength", DEFAULT_STRENGTH)), 0.0, 1.0)
	var runner_transform: Transform3D = _actor_view.get_interpolated_world_transform() if _actor_view != null else _read_view.get_interpolated_world_transform()
	_sphere.global_position = runner_transform * Vector3(0.0, offset, 0.0)
	if not is_equal_approx(_sphere_mesh.radius, radius):
		_sphere_mesh.radius = radius
		_sphere_mesh.height = radius * 2.0
	_sphere.visible = _show_sphere
	var world_radius := _sphere_mesh.radius * _sphere.global_basis.x.length()
	return {"center": _sphere.global_position, "radius": world_radius, "strength": strength}


func _exit_tree() -> void:
	unbind_runner()
