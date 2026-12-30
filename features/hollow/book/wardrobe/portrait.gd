extends Control
## A small, independently lit portrait of the same model worn in play.
## The viewport sleeps whenever the book is closed.

const CHIBI := preload("res://features/character/chibi_visual.tscn")
const OUTFIT := preload("res://features/act_opening/chibi_outfit.gd")
const IDLE := &"Anim_Chibi_Idle"
signal turned(back: bool)

var _view: SubViewport
var _picture: TextureRect
var _camera: Camera3D
var _model: Node3D
var _parts := {}
var _wear := {}
var _back := false
var _yaw := -0.14
var _turning := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE

func _ready() -> void:
	_view = SubViewport.new()
	_view.name = "PortraitWorld"
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_2X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_picture = TextureRect.new()
	_picture.name = "Portrait"
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_SCALE
	_picture.texture = _view.get_texture()
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var world := Node3D.new()
	_view.add_child(world)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("fff1da")
	environment.ambient_light_energy = 0.76
	var sky := WorldEnvironment.new()
	sky.environment = environment
	world.add_child(sky)
	_light(world, Color("ffe3bc"), 1.08, Vector3(-37, -29, 0))
	_light(world, Color("e1eaf9"), 0.43, Vector3(-18, 140, 0))
	_camera = Camera3D.new()
	_camera.fov = 34.0
	_camera.near = 0.05
	_camera.far = 20.0
	world.add_child(_camera)
	_camera.make_current()
	_model = CHIBI.instantiate() as Node3D
	world.add_child(_model)
	for kind in [OUTFIT.TRAINERS, OUTFIT.SCARF, OUTFIT.GOGGLES]:
		_parts[kind] = OUTFIT.parts_for(_model, kind)
	for player in _model.find_children("*", "AnimationPlayer", true, false):
		if player.has_animation(IDLE):
			player.speed_scale = 0.55
			player.play(IDLE)
			break
	_apply()
	resized.connect(_fit)
	visibility_changed.connect(_visibility)
	_fit()
	_visibility()

func _light(world: Node3D, tint: Color, power: float, angles: Vector3) -> void:
	var sun := DirectionalLight3D.new()
	sun.light_color = tint
	sun.light_energy = power
	sun.rotation_degrees = angles
	world.add_child(sun)

func present(wear: Dictionary) -> void:
	_wear = wear.duplicate()
	if is_instance_valid(_model):
		_apply()

func _apply() -> void:
	if _wear.is_empty():
		return
	OUTFIT.set_parts_visible(_parts[OUTFIT.TRAINERS], bool(_wear.get("trainers", false)))
	OUTFIT.set_parts_visible(_parts[OUTFIT.SCARF], bool(_wear.get("scarf", false)))
	OUTFIT.set_parts_visible(_parts[OUTFIT.GOGGLES], bool(_wear.get("goggles", false)))

func set_back(back: bool) -> void:
	_back = back
	_turning = true

func is_turning() -> bool:
	return _turning

func _process(delta: float) -> void:
	if not is_instance_valid(_model) or not is_visible_in_tree():
		return
	var target := PI - 0.14 if _back else -0.14
	_yaw = lerp_angle(_yaw, target, 1.0 - exp(-9.0 * delta))
	if _turning and absf(angle_difference(_yaw, target)) < 0.012:
		_yaw = target
		_turning = false
		turned.emit(_back)
	_model.rotation.y = _yaw

func _fit() -> void:
	if not is_instance_valid(_view) or not is_instance_valid(_camera) or size.x < 1 or size.y < 1:
		return
	var factor := minf(1.5, 640.0 / maxf(size.x, size.y))
	_view.size = Vector2i(maxi(2, roundi(size.x * factor)), maxi(2, roundi(size.y * factor)))
	var aspect := float(_view.size.x) / float(_view.size.y)
	var half_height := tan(deg_to_rad(_camera.fov * 0.5))
	var distance := maxf(1.36 / (2.0 * half_height), 0.82 / (2.0 * half_height * aspect))
	var aim := Vector3(0, 0.63, 0)
	_camera.position = aim + Vector3(0.10, 0.035, distance)
	_camera.look_at(aim, Vector3.UP)

func _visibility() -> void:
	if is_instance_valid(_view):
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	set_process(is_visible_in_tree())

func _draw() -> void:
	if size.x < 1 or size.y < 1:
		return
	# A lightly drawn portrait mount, with room for the character’s sprout.
	var c := size * Vector2(0.5, 0.51)
	var r := minf(size.x * 0.44, size.y * 0.44)
	var ink := Color("a77b5e88")
	draw_arc(c, r, -2.85, -0.38, 40, ink, 1.2, true)
	draw_arc(c, r, 0.38, 2.85, 40, ink, 1.2, true)
	draw_arc(c, r + 3.0, -2.80, -0.45, 36, Color(ink, 0.38), 0.8, true)
	draw_arc(c, r + 3.0, 0.45, 2.80, 36, Color(ink, 0.38), 0.8, true)
