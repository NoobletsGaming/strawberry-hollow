extends RefCounted
## Renders the saved appearance once so scrolling the picker needs no live cameras.

const Wardrobe := preload("res://features/runner/appearance/runner_appearance.gd")
const FITTING_MODEL := "res://assets/hollow/wardrobe/portrait_rig.glb"
const REQUEST := &"wardrobe_thumbnail"
const CACHE_LIMIT := 40
enum View { STANDING, PORTRAIT, FACE_COMPARISON, EYEWEAR_COMPARISON, SCARF_COMPARISON }

static var _cache: Dictionary = {}
static var _rig: PackedScene


## The map and debug HUD load this script even before a clean project's
## first art import. Wait for a real portrait or fitting request.
static func fitting_model() -> Node3D:
	if _rig == null:
		_rig = load(FITTING_MODEL) as PackedScene
	if _rig == null:
		return null
	return _rig.instantiate() as Node3D


static func load_into(target: TextureRect, record: Dictionary, face_only := false) -> void:
	_load(target, record, View.PORTRAIT if face_only else View.STANDING)


static func load_face_comparison_into(target: TextureRect, face_style: String, hair_style: String, hair_color: String) -> void:
	_load(target, {
		"base": "chibi",
		"styles": {"face": face_style, "hair": hair_style},
		"colors": {"hair": hair_color} if not hair_color.is_empty() else {},
	}, View.FACE_COMPARISON)


static func load_accessory_comparison_into(
	target: TextureRect, look: Dictionary, colors: Dictionary, slot: String, style: String
) -> void:
	var compare_scarves := slot == "scarf"
	var styles := {"face": look["face"], "hair": look["hair"], "eyewear": style}
	var visible_colors := ["skin", "eyes", "hair", "eyewear"]
	if compare_scarves:
		styles["eyewear"] = look["eyewear"]
		styles["top"] = look["top"]
		styles["scarf"] = style
		visible_colors.append_array(["top", "top.accent", "scarf"])
	var tints := {}
	for channel in visible_colors:
		if colors.has(channel):
			tints[channel] = colors[channel]
	_load(target, {"base": "chibi", "styles": styles, "colors": tints},
		View.SCARF_COMPARISON if compare_scarves else View.EYEWEAR_COMPARISON)


static func load_clothing_comparison_into(
	target: TextureRect, look: Dictionary, colors: Dictionary, slot: String, style: String
) -> void:
	var styles := look.duplicate()
	styles.erase("label")
	styles[slot] = style
	_load(target, {"base": "chibi", "styles": styles, "colors": colors}, View.STANDING)


static func _load(target: TextureRect, record: Dictionary, view: View) -> void:
	if DisplayServer.get_name() == "headless" or not target.is_inside_tree():
		return
	var key := str([record.get("base"), record.get("styles"), record.get("colors"), view])
	if _cache.has(key):
		target.set_meta(REQUEST, key)
		target.texture = _cache[key]
		return
	if target.has_meta(REQUEST) and target.get_meta(REQUEST) == key:
		return
	var model := fitting_model()
	if model == null:
		return
	target.set_meta(REQUEST, key)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(220, 270) if view == View.STANDING else Vector2i(192, 192)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	target.add_child(viewport)
	viewport.add_child(model)
	var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var appearance := Wardrobe.apply(model, skeleton, record["base"], record.get("styles", {}), record.get("colors", {}))
	if appearance == null:
		viewport.queue_free()
		return
	var visible_slots: Array[String] = []
	match view:
		View.FACE_COMPARISON:
			visible_slots.assign(["face", "hair"])
		View.EYEWEAR_COMPARISON:
			visible_slots.assign(["face", "hair", "eyewear"])
		View.SCARF_COMPARISON:
			visible_slots.assign(["face", "hair", "eyewear", "top", "scarf"])
	if not visible_slots.is_empty():
		for part: MeshInstance3D in appearance.get_children():
			part.visible = part.visible and visible_slots.has(part.get_meta("wardrobe_slot"))

	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#ffeddc")
	environment.environment.ambient_light_energy = 0.66
	viewport.add_child(environment)
	var light := DirectionalLight3D.new()
	viewport.add_child(light)
	light.position = Vector3(-1.6, 2.5, 2.9)
	light.look_at(Vector3.ZERO)
	light.light_color = Color("#fff1e3")
	light.light_energy = 0.86

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	viewport.add_child(camera)
	var center := Vector3(0.0, 0.86, 0.0)
	var camera_offset := Vector3(0.0, 0.06, 2.7)
	match view:
		View.STANDING:
			camera.size = 1.31
			center.y = 0.60
			camera_offset.x = 0.31
		View.PORTRAIT:
			camera.size = 0.68
		View.FACE_COMPARISON, View.EYEWEAR_COMPARISON:
			# Use the same head framing for every card, including Jade's longer hair.
			camera.size = 0.94
			center.y = 0.77
			camera_offset.y = 0.0
		View.SCARF_COMPARISON:
			camera.size = 1.02
			center.y = 0.73
			camera_offset.y = 0.0
	camera.position = center + camera_offset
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
	if _cache.size() >= CACHE_LIMIT:
		_cache.erase(_cache.keys()[0])
	_cache[key] = texture
	if is_instance_valid(target) and target.get_meta(REQUEST, "") == key:
		target.texture = texture
