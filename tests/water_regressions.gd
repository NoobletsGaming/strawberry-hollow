extends RefCounted

const BASIN := "res://features/water/examples/rocky_basin.tscn"
const BODY_SCENE := "res://features/water/water_body_3d.tscn"
const RECEIVER_SHADER := preload("res://features/water/shaders/water_caustic_receiver.gdshader")

func run(tree: SceneTree, check: Callable) -> void:
	var basin := (load(BASIN) as PackedScene).instantiate() as Node3D
	tree.root.add_child(basin)
	for _tick in 8:
		await tree.physics_frame
	var player := basin.get_node("ChibiPlayer") as ChibiPlayer
	var water := basin.get_node("WaterBody3D") as WaterBody3D
	var adapter := basin.get_node("WaterAdapter") as ChibiWaterAdapter
	_test_caustic_receivers(water, check)
	var surface := water.get_surface_height()
	check.call(water.outline.size() > 4 and not water.contains_horizontal(Vector3(0.5, surface, 5.98)),
		"Rocky basin water follows its irregular outline and inward notch")
	player.travel_to(Transform3D(Basis.IDENTITY, Vector3(0.3, surface + 0.4, 4.2)))
	for _tick in 12:
		await tree.physics_frame
	check.call(adapter.get_active_water() == water and not adapter.get_water_state().get("swimming", false),
		"Rocky shallows support wading")
	player.travel_to(Transform3D(Basis.IDENTITY, Vector3(0.0, surface - 1.5, 0.0)))
	for _tick in 45:
		await tree.physics_frame
	var presenter := player.chibi.get_node("AnimationPresenter") as ChibiAnimationPresenter
	check.call(adapter.get_active_water() == water and adapter.get_water_state().get("swimming", false)
		and presenter.dive_gear.progress > 0.98, "Rocky basin swimming deploys dive gear")
	player.set_touch_actions(false, true)
	var start_y := player.chibi.global_position.y
	for _tick in 25:
		await tree.physics_frame
	var dive_y := player.chibi.global_position.y
	player.set_touch_actions(true, false)
	for _tick in 50:
		await tree.physics_frame
	player.set_touch_actions(false, false)
	check.call(dive_y < start_y - 0.15 and player.chibi.global_position.y > dive_y + 0.15,
		"Rocky basin supports diving and rising")
	player.reset_player()
	for _tick in 45:
		await tree.physics_frame
	check.call(adapter.get_active_water() == null and presenter.dive_gear.progress < 0.05,
		"Returning to dry ground stows the dive gear")
	basin.queue_free()
	await tree.process_frame


func _test_caustic_receivers(water: WaterBody3D, check: Callable) -> void:
	var inline_receiver_shader := Shader.new()
	inline_receiver_shader.code = RECEIVER_SHADER.code
	var receiver := ShaderMaterial.new()
	receiver.shader = inline_receiver_shader
	receiver.set_shader_parameter("base_color", Color("d28ac2"))
	water.register_caustic_receiver(receiver)
	check.call(receiver.get_shader_parameter("water_outline_count") == water.outline.size()
		and is_equal_approx(float(receiver.get_shader_parameter("water_plane_y")), water.get_volume_ceiling_height())
		and receiver.get_shader_parameter("base_color").is_equal_approx(Color("d28ac2")),
		"Explicit registration updates inline custom receivers and preserves their own surface settings")
	var standard_surface := StandardMaterial3D.new()
	standard_surface.albedo_color = Color("bf8c73")
	standard_surface.roughness = 0.61
	var standard_mesh := MeshInstance3D.new()
	standard_mesh.material_override = standard_surface
	water.configure_caustic_receiver(standard_mesh)
	var converted_surface := standard_mesh.material_override as ShaderMaterial
	check.call(converted_surface != null and converted_surface.shader == RECEIVER_SHADER
		and converted_surface.get_shader_parameter("base_color").is_equal_approx(standard_surface.albedo_color)
		and is_equal_approx(float(converted_surface.get_shader_parameter("roughness")), standard_surface.roughness),
		"Legacy receiver setup converts standard surfaces and preserves their appearance")
	var generic_source := ShaderMaterial.new()
	generic_source.shader = RECEIVER_SHADER
	var generic_mesh := MeshInstance3D.new()
	generic_mesh.material_override = generic_source
	water.configure_caustic_receiver(generic_mesh)
	check.call(generic_mesh.material_override is ShaderMaterial and generic_mesh.material_override != generic_source
		and (generic_mesh.material_override as ShaderMaterial).shader == RECEIVER_SHADER,
		"Legacy receiver setup duplicates the generic shader material")
	var blank_mesh := MeshInstance3D.new()
	water.configure_caustic_receiver(blank_mesh)
	check.call(blank_mesh.material_override is ShaderMaterial
		and (blank_mesh.material_override as ShaderMaterial).shader == RECEIVER_SHADER,
		"Legacy receiver setup supplies a shared shader for a mesh without a material")
	standard_mesh.free()
	generic_mesh.free()
	blank_mesh.free()
