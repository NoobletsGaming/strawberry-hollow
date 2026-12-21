extends Node3D
## Opt-in lighting trial for the playable Chibi. The world keeps its own lights.
## The reserved layer lets these lights affect only the actor's meshes.

const ACTOR_LIGHT_LAYER := 1 << 19
var _meshes: Array[Dictionary] = []
var _world_lights: Array[Dictionary] = []
var _shadow_proxies: Array[MeshInstance3D] = []


func bind_actor(actor: Node3D, reverse_key: bool = false) -> void:
	# Preserve the world lighting and exclude the trial actor from its direct
	# contribution. Shadow-only copies still cast onto the actual floor.
	for child in get_parent().find_children("*", "Light3D", true, false):
		var light := child as Light3D
		_world_lights.append({"light": light, "mask": light.light_cull_mask})
		light.light_cull_mask &= ~ACTOR_LIGHT_LAYER
	for child in actor.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh.layers != 0:
			_meshes.append({"mesh": mesh, "layers": mesh.layers})
			if mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				var proxy := MeshInstance3D.new()
				proxy.name = "ReviewShadow"
				proxy.mesh = mesh.mesh
				proxy.skin = mesh.skin
				proxy.skeleton = mesh.skeleton
				proxy.material_override = mesh.material_override
				proxy.transform = mesh.transform
				proxy.visible = mesh.visible
				proxy.layers = mesh.layers
				proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				mesh.get_parent().add_child(proxy)
				_shadow_proxies.append(proxy)
			mesh.layers = ACTOR_LIGHT_LAYER
	_add_light("SoftKey", Vector3(-36, 38 if reverse_key else -38, 0),
		Color(1.0, 0.94, 0.87), 0.60, true)
	_add_light("Fill", Vector3(-12, -52 if reverse_key else 52, 0),
		Color(0.78, 0.87, 1.0), 0.16, false)


func unbind_actor() -> void:
	for entry in _meshes:
		if is_instance_valid(entry.mesh):
			(entry.mesh as MeshInstance3D).layers = entry.layers
	for entry in _world_lights:
		if is_instance_valid(entry.light):
			(entry.light as Light3D).light_cull_mask = entry.mask
	for proxy in _shadow_proxies:
		if is_instance_valid(proxy):
			proxy.queue_free()
	_meshes.clear()
	_world_lights.clear()
	_shadow_proxies.clear()


func _add_light(light_name: String, angles: Vector3, tint: Color,
		energy: float, shadows: bool) -> void:
	var light := DirectionalLight3D.new()
	light.name = light_name
	light.rotation_degrees = angles
	light.light_color = tint
	light.light_energy = energy
	light.light_cull_mask = ACTOR_LIGHT_LAYER
	light.shadow_enabled = shadows
	light.directional_shadow_max_distance = 12.0
	add_child(light)
