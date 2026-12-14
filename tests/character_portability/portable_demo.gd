extends Node3D
## Small standalone course used by the README and clean-project proof.

const PLAYER_SCENE := "res://features/character/chibi_player.tscn"
const BARE_ACTOR_SCENE := "res://features/character/chibi.tscn"


func _ready() -> void:
	_build_environment()
	_build_course()
	_add_actors()


func _build_environment() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("557ca4")
	sky_material.sky_horizon_color = Color("c8d6df")
	sky_material.ground_bottom_color = Color("405345")
	sky_material.ground_horizon_color = Color("a6ae8c")
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.8, 0.84, 0.9)
	environment.ambient_light_energy = 0.85
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -28.0, 0.0)
	sun.light_energy = 1.4
	add_child(sun)


func _build_course() -> void:
	_add_box("Ground", Vector3(0.0, -0.25, 2.5), Vector3(16.0, 0.5, 11.0), Color("6f8e61"))
	_add_box("Ramp", Vector3(-3.0, 0.0, -3.0), Vector3(3.0, 0.4, 6.0), Color("8c9a74"), Vector3(10.0, 0.0, 0.0))
	_add_box("Wall", Vector3(0.0, 1.5, -2.8), Vector3(4.0, 3.0, 0.4), Color("b2a789"))
	_add_box("DropPlatform", Vector3(-3.0, 0.95, -7.0), Vector3(4.0, 0.5, 4.0), Color("a88f6e"))
	_add_box("FarLanding", Vector3(-3.0, -1.5, -13.0), Vector3(4.0, 0.5, 5.0), Color("819c70"))


func _add_actors() -> void:
	var player_scene := load(PLAYER_SCENE) as PackedScene
	if player_scene == null:
		push_error("Portable demo could not load %s." % PLAYER_SCENE)
		return
	var player := player_scene.instantiate()
	player.name = "Player"
	player.position = Vector3(0.0, 0.0, 5.0)
	add_child(player)
	player.call("set_controls_enabled", true)

	var actor_scene := load(BARE_ACTOR_SCENE) as PackedScene
	if actor_scene == null:
		push_error("Portable demo could not load %s." % BARE_ACTOR_SCENE)
		return
	var actor := actor_scene.instantiate()
	actor.name = "BareActor"
	actor.position = Vector3(2.2, 0.0, 1.0)
	add_child(actor)


func _add_box(
	box_name: String,
	position: Vector3,
	size: Vector3,
	color: Color,
	rotation_degrees: Vector3 = Vector3.ZERO
) -> void:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = position
	body.rotation_degrees = rotation_degrees
	add_child(body)

	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)

	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh_instance.material_override = material
	body.add_child(mesh_instance)
