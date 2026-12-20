extends "res://tests/sandboxed_test.gd"
## Verify the runner's session-local ImpactsGrass component and waist sphere.

const Impact := preload("res://features/vegetation/grass_impact/runner_grass_impact.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var session := WorldSession.new()
	var simulation := SimService.new(4)
	session.add_service(simulation)
	root.add_child(session)
	session.start()
	simulation.world.spawn({&"test_plant": {&"age": 3}})
	var saved_before := SimSave.encode(simulation.world)
	var runner := preload("res://features/character/chibi_player.tscn").instantiate() as ChibiPlayer
	runner.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(runner)
	runner.position = Vector3(3, 1, -2)
	var impact := Impact.new()
	root.add_child(impact)
	impact.position = Vector3(-4, 2, 5)
	impact.bind_actor(runner.get_read_view())
	var entity := impact.runner_entity
	_check(impact.world.has_component(entity, Impact.IMPACTS_GRASS), "Runner has the component")
	var sphere := impact.get_node("ImpactSphere") as MeshInstance3D
	_check(sphere != null and not sphere.visible, "Sphere is hidden during normal play")
	_check(sphere.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Sphere casts no shadow")
	var material := sphere.material_override as StandardMaterial3D
	_check(material != null and material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
		and material.albedo_color.is_equal_approx(Color.WHITE), "Diagnostic sphere is white and unlit")
	_check(impact.find_children("*", "CollisionObject3D", true, false).is_empty(), "Sphere has no collision object")
	var sample := impact.sample_impact()
	_check(not sample.is_empty(), "Bound runner produces an impact")
	_check((sample.center as Vector3).is_equal_approx(runner.global_position + Vector3.UP * Impact.DEFAULT_WAIST_OFFSET),
		"Impact follows the waist anchor")
	_check(is_equal_approx(float(sample.radius), 0.37) and is_equal_approx(float(sample.strength), 1.0),
		"Impact uses the configured radius and strength")
	var sphere_mesh := sphere.mesh as SphereMesh
	_check(not sphere.visible and sphere.global_position.is_equal_approx(sample.center),
		"Hidden sphere follows the waist and supplies the contact center")
	_check(sphere_mesh != null and is_equal_approx(sphere_mesh.radius * sphere.global_basis.x.length(), sample.radius),
		"Contact radius comes from the hidden sphere's world shape")
	runner.position += Vector3(2, 0, 1)
	sample = impact.sample_impact()
	_check((sample.center as Vector3).is_equal_approx(runner.global_position + Vector3.UP * Impact.DEFAULT_WAIST_OFFSET),
		"Impact follows runner movement")
	_check(not sphere.visible and sphere.global_position.is_equal_approx(sample.center),
		"Hidden sphere moves with the runner")
	impact.world.set_field(entity, Impact.IMPACTS_GRASS, &"radius", 0.5)
	impact.world.set_field(entity, Impact.IMPACTS_GRASS, &"waist_offset", 0.7)
	sample = impact.sample_impact()
	_check(is_equal_approx(sphere_mesh.radius, 0.5) and is_equal_approx(float(sample.radius), 0.5)
		and is_equal_approx(sphere_mesh.height, 1.0), "Hidden sphere updates its radius")
	_check(sphere.global_position.is_equal_approx(runner.global_position + Vector3.UP * 0.7)
		and sphere.global_position.is_equal_approx(sample.center), "Hidden sphere updates its waist offset")
	impact.world.set_field(entity, Impact.IMPACTS_GRASS, &"strength", 0.25)
	sample = impact.sample_impact()
	_check(is_equal_approx(float(sample.strength), 0.25), "Component strength reaches the sample")
	_check(impact.remove_impact(), "Remove component")
	_check(impact.sample_impact().is_empty() and not sphere.visible, "Removed component ends contact")
	_check(not impact.remove_impact(), "Removing twice is safe")
	_check(impact.restore_impact() and not impact.sample_impact().is_empty(), "Restore component")
	impact.unbind_runner()
	_check(not impact.world.is_alive(entity) and impact.sample_impact().is_empty(), "Unbinding despawns the entity")
	impact.bind_actor(runner.get_read_view())
	entity = impact.runner_entity
	root.remove_child(impact)
	_check(not impact.world.is_alive(entity), "Leaving the tree despawns the session entity")
	_check(SimSave.encode(simulation.world) == saved_before, "The saved world remains unchanged by grass contact")
	impact.free()
	runner.queue_free()
	session.queue_free()
	await process_frame
	print("=== GRASS IMPACT: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL " + message)
