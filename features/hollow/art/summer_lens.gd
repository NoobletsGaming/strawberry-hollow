extends MeshInstance3D
## Follow the active story camera after the choreography settles. The
## miniature world has its own close-up lens. Low keeps the native view.
var opening: Node
var settings: Node
var layer: ShaderMaterial
var last_camera: Camera3D
var focus_distance := 12.
var strength := .0
var print_light: Environment
var butterfly_fill: OmniLight3D

func setup(host: Node) -> void:
	opening=host
	settings=opening.get_node("/root/GameSettings")
	name="WindowLight"
	process_priority=116
	var plane:=QuadMesh.new()
	plane.size=Vector2(2.,2.)
	mesh=plane
	layer=ShaderMaterial.new()
	layer.shader=preload("res://features/hollow/art/summer_lens.gdshader")
	layer.render_priority=-127
	material_override=layer
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	extra_cull_margin=3.
	butterfly_fill = OmniLight3D.new()
	butterfly_fill.name = "SunOnNose"
	butterfly_fill.light_color = Color("ffe3b7")
	butterfly_fill.light_energy = 0.
	butterfly_fill.omni_range = 2.49
	butterfly_fill.omni_attenuation = 1.83
	butterfly_fill.light_specular = .38
	butterfly_fill.hide()
	add_child(butterfly_fill)
	_process(0.)

func _process(delta: float) -> void:
	var camera:=get_viewport().get_camera_3d()
	var grade: int=settings.quality
	butterfly_fill.hide()
	if not camera or grade<=0 or opening.phase in [&"small",&"bank",&"meeting",&"hollow",&"shelved"]:
		hide()
		last_camera=null
		return
	show()
	global_transform=camera.global_transform.translated_local(Vector3(0.,0.,-.3))
	var look := 16.
	var portrait := .07
	if opening.phase==&"ride" and is_instance_valid(opening.ride):
		var centre: Vector3=opening.ride.car_frame.origin+Vector3.UP
		var separation:=centre.distance_to(camera.global_position)
		look=separation+1.51
		portrait=lerpf(.88,.22,smoothstep(1.85,7.,separation))
		if centre.z>6. and centre.x> -25.:
			look=maxf(look,18.)
			portrait=.13
	elif opening.phase==&"arrival":
		look=19.
	elif camera==opening.photo_camera:
		# One exposure and lens for the live picker and the kept photograph.
		if not print_light:
			print_light = opening.get_node("Environment").environment.duplicate()
			print_light.tonemap_exposure = .746
			print_light.adjustment_contrast = 1.016
			print_light.adjustment_saturation = 1.029
			camera.environment = print_light
		look = camera.global_position.distance_to(opening.PHOTO_MARK)+.13
		portrait = .88
	elif opening.phase==&"departed" and is_instance_valid(opening.trail) and opening.trail.inviting:
		var time: float = opening.trail._invite_time
		var contact := smoothstep(.11,.71,time)*(1.-smoothstep(2.04,2.92,time))
		var face: Vector3 = opening.runner.global_position + Vector3.UP*.782
		var eye := camera.global_position
		var near := eye.distance_to(face)
		var forward := face.direction_to(eye)
		butterfly_fill.global_position = face+(forward+Vector3(.31,.35,.11)).normalized()*.964
		butterfly_fill.light_energy = .701*contact
		butterfly_fill.show()
		look = maxf(near+.073,1.26)
		portrait = .065+.44*contact
	elif is_instance_valid(opening.home) and opening.home.window_view:
		look=73.
		portrait=.02
	elif opening.phase in [&"box",&"lunch",&"home_complete"] and is_instance_valid(opening.runner):
		var pos: Vector3=opening.player_position()+Vector3.UP*.95
		look=maxf(pos.distance_to(camera.global_position)+.785,1.94)
		portrait=.45 if opening.phase==&"lunch" else .285
		if opening.phase==&"home_complete": look=6.
	elif opening.phase==&"inside":
		look=7.
	var amount:=1. if camera!=last_camera else 1.-exp(-delta*11.)
	last_camera=camera
	focus_distance=lerpf(focus_distance,look,amount)
	strength=lerpf(strength,portrait,amount)
	layer.set_shader_parameter("clear_to",focus_distance)
	layer.set_shader_parameter("close_up",strength)
	layer.set_shader_parameter("quality",1. if grade>=2 else .53)
