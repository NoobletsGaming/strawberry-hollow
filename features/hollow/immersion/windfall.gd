extends Node3D
## A past wing beat or a passing gust can lift a single dry petal, seed,
## leaf or husk. It falls into the grass at the actual height of the bank.
const FORM := preload("res://features/hollow/art/forms.gd")
const MOSS := preload("res://features/hollow/immersion/verge/root_moss.gd")
const GROUND := preload("res://features/hollow/immersion/underfoot/understory.gd")
const DURATIONS := [3.4,4.6,2.9,2.15]
const SOUNDS := [&"reed",&"seed",&"leaf",&"stem"]
var _bit: MeshInstance3D
var _rng := RandomNumberGenerator.new()
var _season := -1
var _time := -1.
var _wait := 0.
var _direction := 1.
var _end := Vector3.ZERO
var _start := Vector3.ZERO
var _sway := .0
var _phase := 0.
var _ground: GROUND
var _impulse := 0.
var drops := 0


func setup(ground: GROUND) -> void:
	_ground = ground
	_bit = MeshInstance3D.new()
	_bit.name = "InTheAir"
	add_child(_bit)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = .81
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bit.material_override = mat
	_bit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bit.hide()


func reset(day: int, index: int) -> void:
	if index!=_season:
		_bit.mesh = _make(index)
	_season = index
	_rng.seed=724362+day*1231
	_wait=_rng.randf_range(3.91,7.21)
	_time=-1.
	drops=0
	_bit.hide()


func _make(season: int) -> ArrayMesh:
	var h:=FORM.new()
	if season==1:
		# Silky seed parachute, with a taut filament and a weighted achene.
		h.oval(Vector3(0,-.087,0),Vector3(.016,.047,.016),Color("a3602a"),Basis.IDENTITY,8,6,.35)
		h.path(Vector3(0,-.05,0), Vector3(.007,0.,0.),Vector3(0,.07,0),.004,.003,Color("f8e29b"),4,4)
		for i in 23:
			var angle:=i*2.39996
			var r:=Vector3(sin(angle),0.,cos(angle))
			var tip:=Vector3.UP*(.101+.042*sin(3.52*i))+r*(.085+.038*cos(1.56*i))
			h.path(Vector3.UP*.062,Vector3.UP*.124+r*.024,tip,.0035,.0019,Color("fff1c6"),4,4)
		return h.mesh()
	if season==3:
		h.oval(Vector3.ZERO,Vector3(.026,.059,.025),Color("c6a560"),Basis.IDENTITY,8,6,-.4)
		for i in 6:
			var q:=i*TAU/6.
			var tip:=Vector3(.033*cos(q),.05,.033*sin(q))
			h.oval(tip,Vector3(.016,.059,.014),Color("efe1b6"),Basis(Quaternion(Vector3.UP,tip.normalized())),6,5,.41)
		return h.mesh()
	# A curved fallen petal in spring becomes a dry, saw-edged leaf by autumn.
	var autumn:=season==2
	var span:=.342 if autumn else .181
	var pale:=Color("ffa341") if autumn else Color("fff1e3")
	var base:=Color("8d3d20") if autumn else Color("e37984")
	for i in 19:
		var t:=i/18.
		var rolled := sin(PI*t)
		var width:=span*(.26 if autumn else .35)*pow(maxf(0.,rolled),.76 if autumn else .45)
		if autumn and i%2:width*=1.099
		var side:=(t-.5)*span
		for j in 9:
			var u:=(j-4)*.25
			var rim:=u*u*width*.37
			var y:=rim+.18*span*(t*t+.24*sin(t*TAU))+.012*sin(5.4*t)*u
			var dir:=Vector3(-.24*t,1.,-.65*u).normalized()
			var p:=Vector3(side,y,u*width)
			var c:=base.lerp(pale,.2+.7*t).lightened(.091*absf(u))
			h.put(p,dir,c.srgb_to_linear())
		if i>0:h.connect_strip((i-1)*9,8)
	if autumn:
		var spine:=PackedVector3Array()
		var radii:=PackedFloat32Array()
		for j in range(-2,19):
			var k:=maxf(0.,j/18.)
			spine.append(Vector3((j/18.-.50)*span,.18*span*(k*k+.24*sin(k*TAU))+.002,0.))
			radii.append(.0012+.003*(1.-k))
		h.twig(spine,radii,Color("ffc968"),5)
	return h.mesh()


func _release(_air:float, burst:float) -> void:
	_direction = -1. if _rng.randf()>.5 else 1.
	_sway=_rng.randf_range(.13,.28)
	_phase=_rng.randf_range(0.,TAU)
	_impulse=burst
	_end = _ground._surface(_rng.randf_range(-.41,1.48)*_direction,_rng.randf_range(-1.21,-.93))
	_end = MOSS.landing(_end)
	_start = Vector3(-1.62*_direction,2.71+_rng.randf_range(-.07,.46),-.98)
	if burst>.0:
		_start=Vector3(-.49*_direction,.33,-.66)
	_time=0.
	_wait=_rng.randf_range(12.8,23.2)
	_bit.show()
	drops+=1


func advance(dt:float, air:float, gust:float, burst:float, quiet:bool) -> StringName:
	if _time<0.:
		if quiet:
			_wait=maxf(1.92,_wait)
			return &""
		_wait-=dt
		if (_wait<0. and (gust>.19 or _wait< -3.)) or (burst>.28 and _wait<3.):
			_release(air,burst)
		else:
			return &""
	var was:=_time
	_time+=dt/(float(DURATIONS[_season])*(.67 if _impulse>0. else 1.))
	var t:=minf(1.,_time)
	var bell:=sin(PI*t)
	var wave:=_phase+t*TAU*2.6
	var pull:=.38*t+.62*t*t
	var p:=_start.lerp(_end,pull)
	p.x=lerpf(_start.x,_end.x,smoothstep(0.,1.,t))+_sway*bell*sin(wave)
	p.z+=.134*bell*cos(.58*wave)
	p.y+=bell*((.89 if _impulse>0. else .16)*air+.78*_impulse+.069*cos(wave+.13))
	var rest:=smoothstep(.82,1.,t)
	p.y+=.046*rest
	# Half a turn on the way down. The seed parachute stays upright.
	var twirl:=.28 if _season==1 else .78
	var turn:=Vector3(.28+.51*sin(wave),t*TAU*.94*_direction,twirl*cos(.83*wave))
	turn.x+=t*TAU if _season==2 else .0
	turn.x=lerp_angle(turn.x,1.18 if _season in [1,3] else -.06,rest)
	turn.z=lerpf(turn.z,-.08,rest)
	if _time>1.:
		# Settle out of sight beneath the blade tips.
		p.y-=.168*smoothstep(1.,1.56,_time)
	_bit.position=p
	_bit.rotation=turn
	if _time>1.56:
		_bit.hide()
		_time=-1.
	if was<.98 and t>=.98 and not quiet:
		return SOUNDS[_season]
	return &""
