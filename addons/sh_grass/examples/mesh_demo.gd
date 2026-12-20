extends "res://addons/sh_grass/examples/response_demo.gd"
## Compare grass with a broadleaf mesh using the same live response settings.

const Broadleaf := preload("res://addons/sh_grass/examples/broadleaf_mesh.gd")
var _settings := GrassPatchSettings.new()
var _leaf_settings := GrassPatchSettings.new()
var _hint := Label.new()


func _ready() -> void:
	_add_lighting()
	_add_box(Vector3(0, -0.23, 0), Vector3(13, 0.3, 7), Color("#34453c"))
	add_child(_renderer)
	_settings.seed = 42
	_settings.density = 24
	_leaf_settings.mesh = Broadleaf.make_mesh()
	_configure()
	_renderer.set_wind(Vector2(1, 0.35), 1.0)
	add_child(_walker)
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
	camera.position = Vector3(8, 12, 15)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 16
	camera.look_at(Vector3.ZERO)
	camera.current = true
	for entry in [[-3.0, "Grass"], [3.0, "Broadleaf"]]:
		var label := Label3D.new()
		label.text = entry[1]
		label.position = Vector3(entry[0], 1.2, 0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		add_child(label)
	var hud := CanvasLayer.new()
	add_child(hud)
	_hint.position = Vector2(20, 16)
	_hint.add_theme_font_size_override("font_size", 20)
	hud.add_child(_hint)
	_update_hint()
	_renderer.set_player_position(_walker.global_position)


func _update_hint() -> void:
	_hint.text = "Move with WASD or arrows   •   1: player %s   •   2: wind %s" % [
		"on" if _settings.responds_to_player_presence else "off",
		"on" if _settings.responds_to_wind else "off",
	]


func _configure() -> void:
	# Both meshes inherit the same settings each time the controls change.
	_leaf_settings.seed = _settings.seed
	_leaf_settings.density = _settings.density
	_leaf_settings.responds_to_player_presence = _settings.responds_to_player_presence
	_leaf_settings.responds_to_wind = _settings.responds_to_wind
	_renderer.configure_patch(&"grass", Rect2(-5.5, -2.5, 5, 5), _settings)
	_renderer.configure_patch(&"broadleaf", Rect2(0.5, -2.5, 5, 5), _leaf_settings)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_1:
			_settings.responds_to_player_presence = not _settings.responds_to_player_presence
		KEY_2:
			_settings.responds_to_wind = not _settings.responds_to_wind
		_:
			return
	_configure()
	_update_hint()
