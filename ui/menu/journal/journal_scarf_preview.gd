class_name JournalScarfPreview
extends Control

## Renders the in-game Chibi model as a transparent journal portrait. The peach
## scarf is the actual M_Chibi_ScarfPeach surface on the skinned runner mesh.

const CHIBI_MODEL: PackedScene = preload("res://assets/characters/chibi_runner.glb")
const IDLE_ANIMATION: StringName = &"Anim_Chibi_Idle"
const SWIM_ANIMATION: StringName = &"Anim_Chibi_Swim"
const DIVE_GEAR_SCRIPT: Script = preload("res://features/character/chibi_dive_gear.gd")
const CAST_SHADOW_SHADER: Shader = preload("res://ui/menu/journal/journal_gear_shadow.gdshader")

const PREVIEW_MARGIN := 1.24
const MIN_PREVIEW_SIZE := Vector2(140.0, 190.0)
const CAMERA_FOV_DEGREES := 34.0
const MODEL_YAW_DEGREES := -8.0
const SWIM_YAW_OFFSET := -52.0
const PREVIEW_RENDER_SCALE := 2.0
const PREVIEW_MAX_RENDER_DIMENSION := 1024
const SHADOW_RECEIVER_LAYER := 1 << 1
const CAST_SHADOW_DIRECTION := Vector3(0.16, -0.70, -0.71)

var _preview_container: TextureRect
var _preview_viewport: SubViewport
var _preview_camera: Camera3D
var _chibi_model: Node3D
var _dive_gear: ChibiDiveGear
var _animation_player: AnimationPlayer
var _glider: ChibiScarfGlider
var _scarf_spring: SpringBoneSimulator3D
var _ahoge_spring: SpringBoneSimulator3D
var _gliding := false
var _shadow: GradientTexture2D
var _dragging := false
var _touch_index := -1
var _lantern_attachment: BoneAttachment3D
var _lantern_preview: Node3D
var _selected_item := 0
var _model_width := 0.64
var _model_height := 1.2
var _model_center_y := 0.62
var _preview_render_scale := Vector2.ONE


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	custom_minimum_size = MIN_PREVIEW_SIZE
	_create_shadow()
	_create_preview_viewport()
	_create_preview_world()
	_create_chibi()
	resized.connect(_sync_preview_size)
	visibility_changed.connect(_sync_render_mode)
	_sync_preview_size()
	_sync_render_mode()
	set_selected_item(_selected_item)


func _create_preview_viewport() -> void:
	_preview_container = TextureRect.new()
	_preview_container.name = "TransparentPreview"
	_preview_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_container.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_container.stretch_mode = TextureRect.STRETCH_SCALE
	_preview_container.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_preview_container)
	_preview_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_preview_viewport = SubViewport.new()
	_preview_viewport.name = "ChibiViewport"
	_preview_viewport.transparent_bg = true
	_preview_viewport.own_world_3d = true
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_preview_viewport.msaa_3d = Viewport.MSAA_2X
	add_child(_preview_viewport)
	_preview_container.texture = _preview_viewport.get_texture()


func _create_preview_world() -> void:
	var world_root := Node3D.new()
	world_root.name = "PreviewWorld"
	_preview_viewport.add_child(world_root)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.0, 0.0, 0.0, 0.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#fff0df")
	environment.ambient_light_energy = 0.72
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	world_root.add_child(world_environment)

	var key_light := DirectionalLight3D.new()
	key_light.name = "WarmKeyLight"
	key_light.light_color = Color("#fff0df")
	key_light.light_energy = 1.05
	key_light.rotation_degrees = Vector3(-34.0, -26.0, 0.0)
	key_light.light_cull_mask &= ~SHADOW_RECEIVER_LAYER
	key_light.shadow_enabled = false
	world_root.add_child(key_light)

	var fill_light := DirectionalLight3D.new()
	fill_light.name = "PeachFillLight"
	fill_light.light_color = Color("#dfeefa")
	fill_light.light_energy = 0.42
	fill_light.rotation_degrees = Vector3(-15.0, 145.0, 0.0)
	fill_light.light_cull_mask &= ~SHADOW_RECEIVER_LAYER
	fill_light.shadow_enabled = false
	world_root.add_child(fill_light)
	_create_cast_shadow(world_root)

	_preview_camera = Camera3D.new()
	_preview_camera.name = "PortraitCamera"
	_preview_camera.fov = CAMERA_FOV_DEGREES
	_preview_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_preview_camera.near = 0.05
	_preview_camera.far = 20.0
	_preview_camera.current = true
	world_root.add_child(_preview_camera)


func _create_cast_shadow(world_root: Node3D) -> void:
	var light := DirectionalLight3D.new()
	light.name = "GearShadowLight"
	light.add_to_group(&"preview_shadow_light")
	light.light_cull_mask = SHADOW_RECEIVER_LAYER
	light.shadow_enabled = true
	light.shadow_bias = 0.02
	light.shadow_normal_bias = 0.5
	light.shadow_blur = 4.5
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 8.0
	world_root.add_child(light)
	light.look_at(CAST_SHADOW_DIRECTION, Vector3.UP)

	var floor := PlaneMesh.new()
	floor.size = Vector2(6.0, 6.0)
	var material := ShaderMaterial.new()
	material.shader = CAST_SHADOW_SHADER
	var catcher := MeshInstance3D.new()
	catcher.name = "GearShadowReceiver"
	catcher.layers = SHADOW_RECEIVER_LAYER
	catcher.position.y = -0.012
	catcher.mesh = floor
	catcher.material_override = material
	catcher.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_root.add_child(catcher)


func _create_chibi() -> void:
	_chibi_model = CHIBI_MODEL.instantiate() as Node3D
	if _chibi_model == null:
		push_error("Journal scarf preview could not instantiate the Chibi runner model.")
		return
	_chibi_model.name = "ChibiWearingPeachScarf"
	_chibi_model.rotation_degrees.y = MODEL_YAW_DEGREES
	_preview_viewport.get_node("PreviewWorld").add_child(_chibi_model)

	var mesh := _find_mesh(_chibi_model)
	var scarf_mesh := ChibiScarfGlider.find_body_scarf_mesh(_chibi_model, mesh)
	var bounds := AABB()
	var model_from_world := _chibi_model.global_transform.affine_inverse()
	for part: MeshInstance3D in _chibi_model.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or not part.is_visible_in_tree():
			continue
		var part_bounds := (model_from_world * part.global_transform) * part.get_aabb()
		bounds = bounds.merge(part_bounds) if bounds.has_surface() else part_bounds
	if bounds.has_surface():
		_model_width = maxf(bounds.size.x, 0.3)
		_model_height = maxf(bounds.size.y, 0.8)
		_model_center_y = bounds.position.y + bounds.size.y * 0.53
	if not ChibiScarfGlider.has_body_scarf_surface(scarf_mesh):
		push_warning("The Chibi runner mesh does not expose its Peach Scarf material surface.")

	var skeleton := _find_skeleton(_chibi_model)
	if skeleton != null:
		var dive_gear := DIVE_GEAR_SCRIPT.new() as ChibiDiveGear
		if dive_gear != null:
			var embedded_eyewear := _chibi_model.find_children("eyewear | *", "MeshInstance3D", true, false)
			if not embedded_eyewear.is_empty():
				dive_gear.use_wardrobe_eyewear(embedded_eyewear)
		if dive_gear != null and bool(dive_gear.call("attach_to", skeleton)):
			_dive_gear = dive_gear
		else:
			if dive_gear != null:
				dive_gear.free()
			push_warning("The journal Chibi preview could not attach its gameplay dive goggles.")
		_create_lantern_preview(skeleton)
		_create_glide_preview(skeleton, scarf_mesh)
		_create_preview_springs(skeleton)
	else:
		push_warning("The journal Chibi preview model has no skeleton for gear attachments.")

	_animation_player = _find_animation_player(_chibi_model)


func _create_glide_preview(skeleton: Skeleton3D, mesh: MeshInstance3D) -> void:
	var glider := ChibiScarfGlider.new()
	_chibi_model.add_child(glider)
	if not glider.attach_to(_chibi_model, skeleton, mesh):
		glider.queue_free()
		return
	_glider = glider


func _process(delta: float) -> void:
	if _glider == null or not is_visible_in_tree():
		return
	_glider.update_pose(&"glide" if _gliding else &"stowed", 1.0 if _gliding else 0.0, 0.0, 0.0, delta)
	if _gliding:
		_glider.update_hand_pins()


func _create_preview_springs(skeleton: Skeleton3D) -> void:
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE
	_scarf_spring = ChibiRigBinder.create_spring_simulator(
		skeleton, "GearScarfSpring", ChibiRigBinder.SCARF_SPRING_CHAINS
	)
	_ahoge_spring = ChibiRigBinder.create_spring_simulator(
		skeleton, "GearAhogeSpring", [ChibiRigBinder.AHOGE_SPRING_CHAIN]
	)
	_scarf_spring.influence = 0.22
	_ahoge_spring.influence = 0.43
	# Keep the spring reference fixed as the model turns inside the preview.
	for spring in [_scarf_spring, _ahoge_spring]:
		for index in spring.setting_count:
			spring.set_center_from(index, SpringBoneSimulator3D.CENTER_FROM_WORLD_ORIGIN)


func _reset_preview_springs() -> void:
	if _scarf_spring == null or _ahoge_spring == null:
		return
	var shown := is_visible_in_tree()
	_scarf_spring.active = shown and not _gliding
	_ahoge_spring.active = shown
	_scarf_spring.reset()
	_ahoge_spring.reset()


## Show the selected gameplay gear on the same runner model used in the game.
func set_selected_item(item_index: int, glide_requested: bool = false) -> void:
	var was_gliding := _gliding
	_gliding = glide_requested and item_index == 0 and _glider != null
	var was_swimming := _selected_item == 1
	_selected_item = clampi(item_index, 0, 2)
	var is_swimming := _selected_item == 1
	if _chibi_model != null and was_swimming != is_swimming:
		_chibi_model.rotation_degrees.y += SWIM_YAW_OFFSET if is_swimming else -SWIM_YAW_OFFSET
	if _dive_gear != null:
		if _selected_item == 1:
			_dive_gear.advance(1.0, "PoolSwim", 1.0)
		else:
			_dive_gear.reset()
	if _animation_player != null:
		var clip := SWIM_ANIMATION if _selected_item == 1 else IDLE_ANIMATION
		if _animation_player.has_animation(clip):
			_animation_player.speed_scale = 0.85 if _selected_item == 1 else 0.58
			_animation_player.play(clip, 0.18)
	if _lantern_preview != null:
		_lantern_preview.visible = _selected_item == 2
	if was_gliding != _gliding or was_swimming != is_swimming:
		_reset_preview_springs()
	if _preview_viewport != null and _preview_viewport.size.x > 0:
		_fit_camera_to_preview(_preview_viewport.size)


func _sync_preview_size() -> void:
	if _preview_viewport == null or _preview_camera == null:
		return
	var logical_size := Vector2i(
		maxi(roundi(size.x), 1),
		maxi(roundi(size.y), 1)
	)
	var largest_dimension := maxf(float(logical_size.x), float(logical_size.y))
	var render_scale := minf(PREVIEW_RENDER_SCALE, float(PREVIEW_MAX_RENDER_DIMENSION) / largest_dimension)
	var render_size := Vector2i(
		maxi(roundi(logical_size.x * render_scale), 1),
		maxi(roundi(logical_size.y * render_scale), 1)
	)
	_preview_viewport.size = render_size
	_preview_render_scale = Vector2(render_size) / Vector2(logical_size)
	_fit_camera_to_preview(render_size)


func _fit_camera_to_preview(pixel_size: Vector2i) -> void:
	var aspect := float(pixel_size.x) / maxf(float(pixel_size.y), 1.0)
	var vertical_half_angle := deg_to_rad(_preview_camera.fov * 0.5)
	var horizontal_half_angle := atan(tan(vertical_half_angle) * aspect)
	var model_height := _model_height + (0.18 if _selected_item == 2 else 0.0)
	var model_width := _model_width + (0.24 if _selected_item == 2 else 0.0)
	if _gliding:
		model_height += 0.78
		model_width = maxf(model_width, 2.05)
	var height_distance := model_height * PREVIEW_MARGIN / (2.0 * tan(vertical_half_angle))
	var width_distance := model_width * PREVIEW_MARGIN / (2.0 * tan(horizontal_half_angle))
	var distance := maxf(height_distance, width_distance)
	var lift := 0.17 if _selected_item == 1 else 0.0
	if _gliding:
		lift = 0.32
	var target := Vector3(0.0, _model_center_y + lift, 0.0)
	_preview_camera.position = target + Vector3(0.16, 0.035, distance)
	_preview_camera.look_at(target, Vector3.UP)
	queue_redraw()


func _sync_render_mode() -> void:
	if not is_visible_in_tree():
		_dragging = false
		_touch_index = -1
		if _chibi_model != null:
			_chibi_model.rotation_degrees.y = MODEL_YAW_DEGREES + (SWIM_YAW_OFFSET if _selected_item == 1 else 0.0)
	_reset_preview_springs()
	if _preview_viewport == null:
		return
	_preview_viewport.render_target_update_mode = (
		SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	)


func _create_shadow() -> void:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.34, 1.0])
	ramp.colors = PackedColorArray([
		Color(0.29, 0.15, 0.10, 0.18),
		Color(0.29, 0.15, 0.10, 0.07),
		Color(0.29, 0.15, 0.10, 0.0),
	])
	_shadow = GradientTexture2D.new()
	_shadow.width = 256
	_shadow.height = 128
	_shadow.gradient = ramp
	_shadow.fill = GradientTexture2D.FILL_RADIAL
	_shadow.fill_from = Vector2(0.5, 0.5)
	_shadow.fill_to = Vector2(1.0, 0.5)


func _draw() -> void:
	if _shadow == null or _preview_camera == null or not _preview_camera.is_inside_tree() \
			or _preview_viewport == null or _preview_viewport.size.x <= 0 or _preview_viewport.size.y <= 0 \
			or size.x <= 0.0 or size.y <= 0.0:
		return
	if _preview_render_scale.x <= 0.0 or _preview_render_scale.y <= 0.0:
		return
	# Project Chibi's feet into the transparent viewport without Camera3D's
	# projection helper, which can divide by zero during the first frame before
	# the SubViewport's camera projection has been established.
	var camera_space_foot := _preview_camera.to_local(Vector3.ZERO)
	if camera_space_foot.z >= -_preview_camera.near:
		return
	var depth := -camera_space_foot.z
	var half_height := depth * tan(deg_to_rad(_preview_camera.fov * 0.5))
	var half_width := half_height * (float(_preview_viewport.size.x) / float(_preview_viewport.size.y))
	if half_height <= 0.0 or half_width <= 0.0:
		return
	var foot := Vector2(
		(0.5 + camera_space_foot.x / (2.0 * half_width)) * _preview_viewport.size.x,
		(0.5 - camera_space_foot.y / (2.0 * half_height)) * _preview_viewport.size.y
	) / _preview_render_scale
	if not is_finite(foot.x) or not is_finite(foot.y):
		return
	var shadow_shape := Vector2(0.31, 0.06)
	var shadow_strength := 1.0
	if _selected_item == 1:
		foot = Vector2(size.x * 0.5, size.y * 0.84)
		shadow_shape = Vector2(0.38, 0.09)
		shadow_strength = 0.38
	elif _gliding:
		shadow_shape = Vector2(0.42, 0.10)
		shadow_strength = 0.22
	else:
		foot += Vector2(0.0, size.y * 0.018)
	var shadow_size := shadow_shape * size.y
	draw_texture_rect(
		_shadow,
		Rect2(foot - shadow_size * 0.5, shadow_size),
		false,
		Color(1.0, 1.0, 1.0, shadow_strength)
	)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _touch_index == -1:
			_touch_index = event.index
		elif event.index == _touch_index:
			_touch_index = -1
		else:
			return
	elif event is InputEventScreenDrag and event.index == _touch_index:
		_rotate_preview(event.relative.x)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging and _touch_index == -1:
		_rotate_preview(event.relative.x)
	else:
		return
	accept_event()


func _rotate_preview(horizontal_delta: float) -> void:
	if _chibi_model != null:
		_chibi_model.rotation_degrees.y = wrapf(_chibi_model.rotation_degrees.y + horizontal_delta * 0.65, -180.0, 180.0)


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _create_lantern_preview(skeleton: Skeleton3D) -> void:
	var hand_bone := skeleton.find_bone("hand_r")
	if hand_bone < 0:
		push_warning("The journal Chibi preview has no right-hand bone for the petal lantern.")
		return
	_lantern_attachment = BoneAttachment3D.new()
	_lantern_attachment.name = "LanternHandAttachment"
	_lantern_attachment.bone_name = skeleton.get_bone_name(hand_bone)
	skeleton.add_child(_lantern_attachment)
	_lantern_preview = _build_lantern()
	_lantern_preview.position = Vector3(0.0, -0.075, 0.025)
	_lantern_preview.rotation_degrees = Vector3(7.0, 8.0, -12.0)
	_lantern_attachment.add_child(_lantern_preview)


func _build_lantern() -> Node3D:
	var lantern := Node3D.new()
	lantern.name = "PetalLanternPreview"

	var brass := _preview_material(Color("#99613f"), 0.32, false)
	var leaf_green := _preview_material(Color("#78943c"), 0.74, false)
	var petal_peach := _preview_material(Color("#ffb15b"), 0.44, false)
	var petal_gold := _preview_material(Color("#ffcf69"), 0.38, false)
	var glowing_core := _preview_material(Color("#ffe48a"), 0.3, true)

	var hook := MeshInstance3D.new()
	hook.name = "HandleLoop"
	var loop_mesh := TorusMesh.new()
	loop_mesh.inner_radius = 0.032
	loop_mesh.outer_radius = 0.041
	hook.mesh = loop_mesh
	hook.position = Vector3(0.0, 0.105, 0.0)
	hook.material_override = brass
	hook.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lantern.add_child(hook)

	var cap := MeshInstance3D.new()
	cap.name = "LeafCalyx"
	var cap_mesh := SphereMesh.new()
	cap_mesh.radius = 0.037
	cap_mesh.height = 0.036
	cap.mesh = cap_mesh
	cap.position = Vector3(0.0, 0.052, 0.0)
	cap.scale = Vector3(1.15, 0.55, 1.15)
	cap.material_override = leaf_green
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lantern.add_child(cap)

	for index in 5:
		var angle := TAU * float(index) / 5.0
		var leaf := MeshInstance3D.new()
		leaf.name = "Leaf%d" % index
		var leaf_mesh := SphereMesh.new()
		leaf_mesh.radius = 0.032
		leaf_mesh.height = 0.075
		leaf.mesh = leaf_mesh
		leaf.position = Vector3(cos(angle) * 0.025, 0.045, sin(angle) * 0.025)
		leaf.rotation_degrees.z = -22.0
		leaf.scale = Vector3(0.72, 0.78, 0.43)
		leaf.material_override = leaf_green
		leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lantern.add_child(leaf)

	var center := MeshInstance3D.new()
	center.name = "GlowingCenter"
	var center_mesh := SphereMesh.new()
	center_mesh.radius = 0.044
	center_mesh.height = 0.105
	center.mesh = center_mesh
	center.position = Vector3(0.0, -0.006, 0.0)
	center.material_override = glowing_core
	center.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lantern.add_child(center)

	for index in 6:
		var angle := TAU * float(index) / 6.0
		var petal := MeshInstance3D.new()
		petal.name = "Petal%d" % index
		var petal_mesh := SphereMesh.new()
		petal_mesh.radius = 0.036
		petal_mesh.height = 0.103
		petal.mesh = petal_mesh
		petal.position = Vector3(cos(angle) * 0.032, -0.009, sin(angle) * 0.032)
		petal.rotation_degrees.y = rad_to_deg(angle)
		petal.scale = Vector3(0.72, 0.78, 0.56)
		petal.material_override = petal_peach if index % 2 == 0 else petal_gold
		petal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lantern.add_child(petal)

	var stem := MeshInstance3D.new()
	stem.name = "LanternStem"
	var stem_mesh := CylinderMesh.new()
	stem_mesh.top_radius = 0.014
	stem_mesh.bottom_radius = 0.014
	stem_mesh.height = 0.034
	stem.mesh = stem_mesh
	stem.position = Vector3(0.0, 0.082, 0.0)
	stem.material_override = brass
	stem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lantern.add_child(stem)

	var glow := OmniLight3D.new()
	glow.name = "LanternGlow"
	glow.light_color = Color("#ffd77a")
	glow.light_energy = 0.35
	glow.omni_range = 0.28
	glow.light_cull_mask &= ~SHADOW_RECEIVER_LAYER
	glow.shadow_enabled = false
	glow.position = Vector3(0.0, -0.005, 0.0)
	lantern.add_child(glow)
	return lantern


func _preview_material(color: Color, roughness: float, emissive: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	if emissive:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 1.2
	return material
