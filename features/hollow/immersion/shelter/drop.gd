extends MultiMeshInstance3D
## One small bead goes from a feather to a heart and into the existing
## underside water. All positions are in bank-local space.
const OPTICS:=preload("res://features/hollow/immersion/lantern/pearl_optics.gdshader")
const LIGHTS:=preload("res://features/hollow/immersion/lantern/lights.gd")
const GRAVITY:=9.8
const SPAN:=.72
const ROLL:=.61
const RADIUS:=.045
var start:=Vector3.ZERO
var point:=Vector3.ZERO
var radius:=.0
var flight:=-1.
var _stem:=1
var _sky:=-1.
var _ready_to_draw:=false


func _build() -> void:
	if _ready_to_draw:return
	_ready_to_draw=true
	var orb:=SphereMesh.new()
	orb.radial_segments=18
	orb.rings=10
	orb.radius=1.
	orb.height=2.
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=true
	batch.mesh=orb
	batch.instance_count=1
	batch.set_instance_custom_data(0,Color(.5,1.,.5,0.))
	multimesh=batch
	var material:=ShaderMaterial.new()
	material.shader=OPTICS
	material_override=material
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb=AABB(Vector3(-2.3,-.2,-1.9),Vector3(4.6,2.6,3.3))


func stop() -> void:
	flight=-1.
	radius=.0
	hide()


func _put_bead(at:Vector3,size:float,squash:float,sky:float) -> void:
	if size<.001 or not at.is_finite():
		hide()
		return
	_build()
	if absf(_sky-sky)>.001:
		_sky=sky
		set_instance_shader_parameter(&"daylight",sky)
	var side:=1./sqrt(squash)
	point=at
	radius=size
	multimesh.set_instance_transform(0,Transform3D(Basis.from_scale(Vector3(side,squash,side)*size),at))
	show()


func on_tip(tip:Vector3,amount:float,sky:float) -> void:
	var r:=RADIUS*amount
	_put_bead(tip+Vector3.UP*(r*.68),r,.82,sky)


func cast_off() -> void:
	start=point
	flight=.0


func surface(lights:LIGHTS,t:float) -> Vector3:
	var plant:=lights.clovers[_stem]
	var index:=lerpf(.37,.985,smoothstep(.0,1.,t))
	var across:=lerpf(.11,.70,smoothstep(.19,1.,t))
	var point_on_leaf:=plant._top(0,index,across)
	return lights._stems[_stem].transform*(plant._sway*point_on_leaf)


func advance(dt:float,lights:LIGHTS) -> bool:
	if flight<0.:return false
	flight+=dt
	var sky:=lights.dusk.sky
	if flight<SPAN:
		var t:=flight/SPAN
		var end:=surface(lights,.0)+Vector3.UP*RADIUS*.88
		var arc:=.5*GRAVITY*flight*(SPAN-flight)
		_put_bead(start.lerp(end,t)+arc*Vector3.UP,RADIUS,lerpf(.84,1.05,smoothstep(.0,.2,t)),sky)
		return true
	var u:=(flight-SPAN)/ROLL
	var gather:=SPAN+.62*ROLL
	if flight>=gather and flight-dt<gather:
		lights.join_water(_stem)
	if u>=1.:
		stop()
		return false
	var contact:=surface(lights,u)
	var squash:=1.-.42*exp(-9.*u)*sin(18.*u)
	var size:=RADIUS*(1.-smoothstep(.66,1.,u))
	_put_bead(contact+Vector3.UP*size*squash*.88,size,squash,sky)
	return true
