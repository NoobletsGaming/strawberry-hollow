extends MultiMeshInstance3D
## The butterfly disturbs a few sunlit grains, which drift in place as it
## flies on. Each one stays at the world position where it left a wing.
const COUNT := 8
var _age := PackedFloat32Array()
var _seeds := PackedVector3Array()
var _timer := 0.
var _index := 0
var _last := Vector3.INF

func _init() -> void:
	name = "SunDust"
	var shape := QuadMesh.new()
	var glint := ShaderMaterial.new()
	glint.shader = preload("res://features/hollow/bank/gleam.gdshader")
	glint.render_priority = 43
	shape.material = glint
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = shape
	multimesh.instance_count = COUNT
	custom_aabb = AABB(-Vector3.ONE*3.,Vector3.ONE*6.)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	_age.resize(COUNT)
	_age.fill(1.)
	_seeds.resize(COUNT)
	hide()

func advance(delta: float, where: Vector3, active: bool, perched: bool) -> void:
	if not active:
		if visible:
			hide()
			_age.fill(1.)
		return
	if _last.distance_to(where)>1.6:
		_age.fill(1.)
	_last = where
	global_position = where
	show()
	_timer -= delta
	if _timer<=0.:
		var phi := _index*2.399
		var spot := Vector3(cos(phi)*.081,.103+.058*sin(phi*2.),sin(phi)*.072)
		_seeds[_index] = where+spot
		_age[_index] = .0
		_index = (_index+1)%COUNT
		_timer = .131 if perched else .106
	for i in COUNT:
		var t := minf(1.,_age[i]+delta*(1.375+.178*sin(i*7.64)))
		_age[i] = t
		var d := Vector3(.104*sin(i*4.+t*3.),.164*t+.036*sin(t*3.2),.038*cos(i*3.+t))*t
		var start := _seeds[i]-where+d if t<1. else Vector3.ZERO
		var size := (.072+.026*cos(i*24.95))*(1.-.67*t)
		var w := smoothstep(.0,.212,t)*(1.-smoothstep(.265,.991,t))
		multimesh.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*size),start))
		multimesh.set_instance_custom_data(i,Color(w*.943,.1,.0,1.))
