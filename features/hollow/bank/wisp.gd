extends Node3D
## A moving pool of reflected light and pollen share the contact's clock.
## Only opaque geometry is graded. Near silk, embroidery and dust retain
## their edges above the focal plane.

const GLOW := preload("res://features/hollow/clearing_light.gdshader")
const MOTES := preload("res://features/hollow/bank/fireflies.gdshader")
const SHADE := preload("res://features/hollow/contact.gdshader")
const FRAMES := preload("res://features/hollow/bank/fall_lens.gd")
var _grade: ShaderMaterial
var _focus: MeshInstance3D
var _magnet: MeshInstance3D
var _pollen: ShaderMaterial
var _gold: OmniLight3D
var _kick: OmniLight3D
var _wrap: OmniLight3D
var _pools: Array[MeshInstance3D] = []

func _ready() -> void:
	hide()
	if DisplayServer.get_name()=="headless": return
	_grade = ShaderMaterial.new()
	_grade.shader = GLOW
	_grade.render_priority = -126
	_grade.set_shader_parameter(&"woodland",1.)
	_grade.set_shader_parameter(&"detail",.5 if OS.has_feature("mobile") else 1.)
	var screen := QuadMesh.new()
	screen.size = Vector2(2.,2.)
	_focus = _show("GoldenHour",screen,_grade)
	_gold = _light("ShoeLight","ffb652")
	_kick = _light("SunThroughBracken","ffdfac")
	_wrap = _light("LeafBounce","ffefdc")
	for label in ["Head","Jumper","ToeLeft","ToeRight"]:
		var cloth := PlaneMesh.new()
		cloth.size = Vector2.ONE
		var shade := ShaderMaterial.new()
		shade.shader = SHADE
		_pools.append(_show(label,cloth,shade))
	_seed()

func _light(label: String, tint: String) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.name = label
	lamp.light_color = Color(tint)
	lamp.light_specular = .32
	lamp.omni_attenuation = 1.66
	add_child(lamp)
	return lamp

func _show(label: String, shape: Mesh, material: Material) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = label
	item.material_override = material
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.mesh = shape
	item.extra_cull_margin = 2.
	add_child(item)
	return item

func _seed() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1924
	for i in 162:
		var key := Vector2(rng.randf(),rng.randf())
		var colour := Color(rng.randf(),0.,rng.randf())
		for uv in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]:
			st.set_uv(uv)
			st.set_uv2(key)
			st.set_color(colour)
			st.add_vertex(Vector3(uv.x,uv.y,0.))
		for ix in [0,1,2,2,3,0]:
			st.add_index(4*i+ix)
	_pollen = ShaderMaterial.new()
	_pollen.shader = MOTES
	_pollen.render_priority = 36
	_magnet = _show("GoldDust",st.commit(),_pollen)
	_magnet.custom_aabb = AABB(Vector3.ONE*-2.,Vector3.ONE*4.)

func frame(scene: Node, camera: Camera3D, depth: float) -> void:
	if not _grade or scene.control_restored:
		hide()
		return
	show()
	var t: float = scene.elapsed
	var body: Node3D = scene._runner
	var unit := body.scale.x
	var centre := FRAMES._joint(scene,"spine_02",body.global_position+Vector3.UP*unit*.52)
	var mark: Vector3 = scene._mark.global_position if scene._mark else scene._flash.global_position
	var flame := smoothstep(3.429,3.927,t)*(1.-smoothstep(4.293,5.039,t))
	var step := t>=2.98 and t<3.638
	var close := t>=8.16 and t<9.488
	var reveal := t>=7.02 and t<8.16
	var weight := 1.-smoothstep(11.37,12.,t)
	_focus.global_position = camera.global_position-camera.global_basis.z*(camera.near+.25)
	var sharp := depth/unit
	var reach := 1.35
	var sunlight := .486
	var blur := .009
	if step:
		reach = .566
		sunlight = .407
		blur = .0092
	elif close:
		reach = .22
		sunlight = .007
		blur = .0117
	elif reveal:
		# Do not defocus the old ribbon at its new distance.
		sharp = 28.
		reach = 16.
		blur = .0078
		sunlight = .52
	elif t >= 3.638:
		reach = .876
		sunlight = .42
		blur = .008+.006*flame
	_grade.set_shader_parameter(&"sitting",.91)
	_grade.set_shader_parameter(&"sharp_to",sharp+.029)
	_grade.set_shader_parameter(&"model_scale",unit)
	_grade.set_shader_parameter(&"focal_span",reach)
	_grade.set_shader_parameter(&"airlight",sunlight)
	_grade.set_shader_parameter(&"wonder",flame)
	_grade.set_shader_parameter(&"diameter",blur)
	_grade.set_shader_parameter(&"amount",weight)
	_grade.set_shader_parameter(&"ignition",scene.sigil_light if step else 0.)
	if step:
		_grade.set_shader_parameter(&"glimmer",camera.unproject_position(mark)/camera.get_viewport().get_visible_rect().size)
	_kick.global_position = centre+Vector3(.834,.948,-.713)*unit
	_kick.omni_range = 2.65*unit
	_kick.light_energy = (.524-.196*flame)*weight
	_wrap.global_position = centre+Vector3(-.371,.59,1.16)*unit
	_wrap.omni_range = 2.64*unit
	_wrap.light_energy = (.182 if step else (.31 if t<3.65 else .125))*weight
	_magnet.visible = t>3.19 and t<5.34
	_gold.visible = _magnet.visible
	if _magnet.visible:
		var spark := mark.lerp(centre,smoothstep(3.307,3.921,t))
		_magnet.global_position = spark
		_magnet.scale = Vector3.ONE*unit
		_pollen.set_shader_parameter(&"beat",t-3.197)
		_gold.omni_range = unit*.94
		_gold.global_position = spark+Vector3(.171,.259,.548)*unit
		_gold.light_energy = .326*flame
	for i in 4:
		var p := FRAMES._joint(scene,["head","pelvis","foot_l","foot_r"][i],centre)
		_shade(scene,i,p,unit,weight)

func _shade(scene: Node, i: int, at: Vector3, unit: float, weight: float) -> void:
	var pool := _pools[i]
	var slope: Node3D = scene._bank_ground
	var pos := slope.to_local(at)
	# The carving lies on top of the first centimetre of the moss.
	var patch := (1.-smoothstep(.095,.327,Vector2(pos.x+.65,pos.z-.031).length()))
	var height: float = scene._contact_height(pos.x,pos.z)+.015*patch
	var dist := (pos.y-height)*20./unit
	# A trainer loses most of its tight shadow when the ankle lifts off
	# the ground. The larger head and pelvis still catch broad bounce.
	var alpha := (1.-smoothstep(.145,.563,dist))*weight
	if i >= 2:
		alpha = (1. - smoothstep(.095, .32, dist)) * weight
	pool.visible = alpha>.001
	if not pool.visible: return
	var width: float = [.79,.714,.476,.476][i]
	var roll := -atan(1./3.) if pos.x<-.026 else .0
	pos.y = height+.0014*unit
	var mat: ShaderMaterial = pool.material_override
	mat.set_shader_parameter(&"strength",alpha*(.49 if i<2 else .56))
	width *= unit*(1.+.36*clampf(dist,.0,1.))
	pool.global_transform = Transform3D(Basis(Vector3.BACK,roll)*Basis.from_scale(
		Vector3(width,1.,width*(.91 if i<2 else .623))),slope.to_global(pos))
