extends Node3D
## Walk through four adjacent patches to compare independent responses.

const PATCH_SIZE := 5.0
const WALK_SPEED := 3.0
const PATCHES := [
	{"id": &"both", "origin": Vector2(-5.25, -5.25), "presence": true, "wind": true, "label": "Player + wind"},
	{"id": &"player", "origin": Vector2(0.25, -5.25), "presence": true, "wind": false, "label": "Player only"},
	{"id": &"wind", "origin": Vector2(-5.25, 0.25), "presence": false, "wind": true, "label": "Wind only"},
	{"id": &"neither", "origin": Vector2(0.25, 0.25), "presence": false, "wind": false, "label": "Neither"},
]

var _renderer := GrassPatchRenderer.new()
var _walker := Node3D.new()


func _ready() -> void:
	_add_lighting()
	_add_box(Vector3(0, -0.23, 0), Vector3(13, 0.3, 13), Color("#34453c"))
	add_child(_renderer)
	for patch in PATCHES:
		var origin: Vector2 = patch.origin
		var center := origin + Vector2.ONE * PATCH_SIZE * 0.5
		_add_box(Vector3(center.x, -0.07, center.y), Vector3(PATCH_SIZE, 0.12, PATCH_SIZE), Color("#50683c"))
		var settings := GrassPatchSettings.new()
		settings.seed = 4321
		settings.density = 28.0
		settings.responds_to_player_presence = patch.presence
		settings.responds_to_wind = patch.wind
		_renderer.configure_patch(patch.id, Rect2(origin, Vector2.ONE * PATCH_SIZE), settings)
		var label := Label3D.new()
		label.text = patch.label
		label.font_size = 38
		label.pixel_size = 0.006
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.position = Vector3(center.x, 1.35, center.y)
		add_child(label)
	_renderer.set_wind(Vector2(1, 0.35), 1.0)
	add_child(_walker)
	_walker.position = Vector3(0, 0, 0)
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.19
	capsule.height = 0.9
	body.mesh = capsule
	body.material_override = _material(Color("#ffba63"))
	body.position.y = 0.45
	_walker.add_child(body)
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3(10, 13, 16)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 19.0
	camera.look_at(Vector3(0, 0, 0))
	camera.current = true
	var hud := CanvasLayer.new()
	add_child(hud)
	var hint := Label.new()
	hint.text = "Grass responses    •    Move with WASD or arrow keys"
	hint.position = Vector2(20, 16)
	hint.add_theme_font_size_override("font_size", 20)
	hud.add_child(hint)
	_renderer.set_player_position(_walker.global_position)


func _process(delta: float) -> void:
	var direction := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		direction.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		direction.x += 1
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		direction.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		direction.y += 1
	var next := _walker.position + Vector3(direction.normalized().x, 0, direction.normalized().y) * WALK_SPEED * delta
	next.x = clampf(next.x, -5.1, 5.1)
	next.z = clampf(next.z, -5.1, 5.1)
	_walker.position = next
	_renderer.set_player_position(_walker.global_position)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material


func _add_box(at: Vector3, size: Vector3, color: Color) -> void:
	var instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	instance.mesh = box
	instance.material_override = _material(color)
	instance.position = at
	add_child(instance)


func _add_lighting() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#24352f")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#e1edff")
	environment.ambient_light_energy = 0.8
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)
