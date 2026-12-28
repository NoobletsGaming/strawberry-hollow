extends RefCounted
## Render the single Rooftop Chibi once per view for cards and map markers.

const VISUAL_SCENE := preload("res://features/character/chibi_visual.tscn")
const REQUEST := &"wardrobe_thumbnail"
enum View { STANDING, PORTRAIT }
static var _cache: Dictionary = {}


static func visual_model() -> Node3D:
	return VISUAL_SCENE.instantiate() as Node3D


## Settle the same idle pose used in the preview before taking a still image.
static func pose_visual(model: Node3D, freeze: bool = false) -> void:
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	var player := players[0] as AnimationPlayer
	if player.has_animation("Anim_Chibi_Idle"):
		player.speed_scale = 0.58
		player.play("Anim_Chibi_Idle")
		player.advance(0.4)
		if freeze:
			player.pause()


static func load_into(target: TextureRect, _record: Dictionary, face_only := false) -> void:
	if not target.is_inside_tree():
		return
	var view := View.PORTRAIT if face_only else View.STANDING
	var key := str([VISUAL_SCENE.resource_path, view])
	if target.has_meta(REQUEST) and target.get_meta(REQUEST) == key:
		return
	target.set_meta(REQUEST, key)
	target.texture = null
	if _cache.has(key):
		target.texture = _cache[key]
		return
	if DisplayServer.get_name() == "headless":
		return
	var model := visual_model()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(440, 540) if view == View.STANDING else Vector2i(384, 384)
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	target.add_child(viewport)
	viewport.add_child(model)
	model.rotation_degrees.y = -8.0
	pose_visual(model, true)

	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#ffeddc")
	environment.environment.ambient_light_energy = 0.72
	viewport.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-34, -26, 0)
	light.light_color = Color("#fff1e3")
	light.light_energy = 1.05
	viewport.add_child(light)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	viewport.add_child(camera)
	var center := Vector3(0.0, 0.61, 0.0) if view == View.STANDING else Vector3(0.0, 0.90, 0.0)
	camera.size = 1.46 if view == View.STANDING else 0.76
	camera.position = center + Vector3(0.15 if view == View.STANDING else 0.0, 0.03, 2.7)
	camera.look_at(center)
	camera.make_current()
	await RenderingServer.frame_post_draw
	if not is_instance_valid(viewport):
		return
	var image := viewport.get_texture().get_image()
	viewport.queue_free()
	if image == null or image.is_empty():
		return
	var texture := ImageTexture.create_from_image(image)
	_cache[key] = texture
	if is_instance_valid(target) and target.get_meta(REQUEST, "") == key:
		target.texture = texture
