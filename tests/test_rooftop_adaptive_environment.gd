extends "res://tests/sandboxed_test.gd"
## Exercise the normal Gym's Adaptive environment using the live motor.

const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var gym := GYM.instantiate() as RooftopGymController
	root.add_child(gym)
	current_scene = gym
	await _ticks(20)
	var session := gym.get_node_or_null("AdaptiveSession")
	var env := gym.find_child("RooftopAdaptiveEnvironment", true, false)
	var player := gym.get_node_or_null("Player") as ChibiPlayer
	_check(session != null and env != null and player != null, "Adaptive environment starts in the normal Gym")
	if env == null or player == null:
		quit(1)
		return
	var plants := env.get_node_or_null("PlantProximityResponse") as PlantProximityResponse
	var moss := env.get_node_or_null("BoulderMossResponse") as BoulderMossResponse
	var breeze := env.get_node_or_null("AmbientBreeze") as WoodlandAmbientBreeze
	var trail := env.get_node_or_null("FootprintTrail")
	_check(plants != null and plants.get_registered_plant_count() > 0, "Rooted plants register")
	_check(moss != null and moss.get_registered_moss_surface_count() > 0, "Moss surfaces register")
	_check(breeze != null and breeze.get_foliage_material_count() > 0, "Breeze binds foliage")
	var impact := gym.get_node_or_null("RaisedMeadow/GrassPatch/GrassImpact")
	_check(impact != null, "Meadow grass receives actor impact")
	if impact != null:
		var sample: Dictionary = impact.call("sample_impact")
		_check(not sample.is_empty() and Vector3(sample.center).distance_to(player.chibi.global_position) < 1.0,
			"Grass samples the active actor's position")
	var plant := gym.get_node_or_null("RaisedMeadow/SmallBellflowers") as Node3D
	if plant != null and plants != null:
		_check(plants.is_plant_registered(plant), "Meadow flower is registered for Adaptive contact")
		player.travel_to(Transform3D(Basis.IDENTITY, plant.global_position + Vector3(-0.35, 0.1, 0.0)))
		var bend := 0.0
		for i in 24:
			await physics_frame
			for node in plant.find_children("*", "MeshInstance3D", true, false):
				var value: Variant = (node as MeshInstance3D).get_instance_shader_parameter("creek_contact_bend")
				if value is Vector3:
					bend = maxf(bend, (value as Vector3).length())
		_check(bend > 0.008, "Adaptive actor bends the meadow flower (%.4f)" % bend)
	player.travel_to(Transform3D(Basis.IDENTITY, Vector3(4.0, 0.06, 21.0)))
	await _ticks(12)
	player.set_touch_move(Vector2(0.0, -1.0))
	var peak := 0
	for i in 90:
		await physics_frame
		peak = maxi(peak, int(trail.get("_count")) if trail != null else 0)
	player.set_touch_move(Vector2.ZERO)
	_check(peak >= 2, "Measured planted feet leave a deck trail (%d)" % peak)
	env.call("clear_footprints")
	_check(trail != null and int(trail.get("_count")) == 0, "Reset clears the trail")
	var platform := gym.get_node("Zone1_FlowAndSlides/RollDropTower") as StaticBody3D
	var cap := platform.get_node("RouteCap") as MeshInstance3D
	var shape := (platform.get_node("CollisionShape3D") as CollisionShape3D).shape as BoxShape3D
	var previous_overlay := cap.material_overlay
	player.travel_to(Transform3D(platform.global_basis.orthonormalized(),
		platform.to_global(Vector3(0.0, shape.size.y * 0.5 + 0.09, 0.0))))
	player.orient_camera_to(platform.global_transform)
	await _ticks(12)
	player.set_touch_move(Vector2(0.0, -1.0))
	var overlay_seen := false
	for i in 24:
		await physics_frame
		overlay_seen = overlay_seen or cap.material_overlay != previous_overlay
	player.set_touch_move(Vector2.ZERO)
	_check(overlay_seen, "Measured planted feet mark the platform cap")
	env.call("clear_footprints")
	_check(cap.material_overlay == previous_overlay, "Reset restores the platform overlay")
	await _check_moss_contact(moss, player)
	await _ticks(18)
	gym.queue_free()
	await process_frame
	await process_frame
	quit(1 if _failures > 0 else 0)


func _check_moss_contact(moss: BoulderMossResponse, player: ChibiPlayer) -> void:
	var receivers: Dictionary = moss.get("_receivers") if moss != null else {}
	var space := player.get_world_3d().direct_space_state
	for surfaces in receivers.values():
		for surface in surfaces:
			var support: CollisionObject3D = surface.support
			var mesh: MeshInstance3D = surface.mesh
			if support == null or mesh == null:
				continue
			var center: Vector3 = mesh.to_global(surface.local_bounds.get_center())
			var query := PhysicsRayQueryParameters3D.create(center + Vector3.UP * 3.0,
				center - Vector3.UP * 3.0, player.chibi.collision_mask, [player.chibi.get_rid()])
			var hit := space.intersect_ray(query)
			if hit.get("collider") != support or Vector3(hit.normal).y < 0.55:
				continue
			player.travel_to(Transform3D(Basis.IDENTITY, Vector3(hit.position) + Vector3.UP * 0.08))
			var peak := 0.0
			for i in 24:
				await physics_frame
				var contacts: PackedVector4Array = surface.contacts
				for sample in contacts:
					peak = maxf(peak, sample.w)
			_check(peak > 0.02, "Adaptive feet compress supported moss (%.3f)" % peak)
			return
	_check(false, "A supported moss surface is available for contact verification")


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		push_error("FAIL: " + label)
	else:
		print("PASS: " + label)
