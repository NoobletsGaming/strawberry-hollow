extends Node3D
## A single flower visitor. Its feet reach the top of a real blossom.
## The caller owns the path. This rig only looks, drinks and beats its wings.
const FORMS := preload("res://features/hollow/art/forms.gd")
const WINGS := preload("res://features/hollow/immersion/orchard/wings.gd")
const LEGS := preload("res://features/hollow/immersion/orchard/tarsi.gd")
const HONEY := preload("res://features/hollow/immersion/orchard/honey.gdshader")
const SIZE := .38
const HEAD := Vector3(0,.003,-.075)
const STAND := .081
const MOUTH_BASE := Vector3(0,-.019,-.021)
const TASTE := Vector3(.0,-.061,-.042)
const BLACK := Color("45261b")
static var _body_mesh: ArrayMesh
static var _head_mesh: ArrayMesh
var head: MeshInstance3D
var wings: WINGS
var legs: LEGS
var _pad := Vector4.ZERO


# The UV.x value distinguishes the three finishes on the same mesh.
static func _coat(form: FORMS, first: int, layer: float) -> void:
	for i in range(first,form.vertices.size()):
		form.coords[i].x = layer


static func _coat_body(body: FORMS) -> void:
	body.oval(Vector3.ZERO, Vector3(.051,.047,.063), Color("845025"),
			Basis.IDENTITY,20,14,.035,.19)
	for i in body.vertices.size():
		var p := body.vertices[i]
		var down := 1.-smoothstep(-.022,.022,p.y)
		var buff := .68*down + .42*smoothstep(.041,.049,absf(p.x))*(1.-down)
		var crown := 1.-smoothstep(.003,.019,absf(absf(p.x)-.017))
		var under := Color("edb255").srgb_to_linear()
		var collar := body.colours[i].lerp(under,buff)
		body.colours[i] = collar.lerp(BLACK.srgb_to_linear(),.51*crown*(1.-down))
	_coat(body,0,1.)
	# One tapered back with a naturally arched line of warm markings.
	var tail := body.vertices.size()
	var tilt := Basis(Vector3.RIGHT,PI*.5+.12)
	body.oval(Vector3(.0,-.004,.091),Vector3(.046,.067,.0355), Color("f1a930"),
			tilt,20,16,.25,.13)
	_coat(body,tail,2.)


static func _face(form: FORMS) -> void:
	form.oval(Vector3.ZERO,Vector3(.049,.046,.044),Color("cf8731"),Basis.IDENTITY,18,12,-.06,.22)
	# Gold cheeks flow together into a brighter blaze between the eyes.
	for i in form.vertices.size():
		var q := form.vertices[i]
		var cap := smoothstep(-.013,.028,q.y)
		var blaze := 1.-smoothstep(.006,.022,absf(q.x))
		form.colours[i]=form.colours[i].lerp(Color("f4bf66").srgb_to_linear(),.8*blaze)
		form.colours[i]=form.colours[i].lerp(Color("703e21").srgb_to_linear(),cap*.81)
	_coat(form,0,1.)
	for side:float in [-1.,1.]:
		var first:=form.vertices.size()
		var tilt:=Basis(Vector3.UP,-side*.36)*Basis(Vector3.BACK,-side*.20)
		form.oval(Vector3(side*.029,.009,-.018),Vector3(.025,.035,.025),
				Color("371c13"),tilt,16,10,.035,.13)
		_coat(form,first,3.)
		# Two short feelers, a dark club and its delicate arista.
		first=form.vertices.size()
		var base := Vector3(side*.006,.007,-.036)
		var end := Vector3(side*.013,.015,-.055)
		form.path(base,base+Vector3(0,.008,-.012),end,.0033,.0028,BLACK,4,6)
		form.oval(end,Vector3(.0045,.006,.0045),Color("85401c"),tilt,8,5)
		form.path(end,end+Vector3(side*.006,.008,.0),end+Vector3(side*.013,.013,-.002),
				.0011,.00027,BLACK,3,4)
		_coat(form,first,.0)
	# A soft little lapping pad beneath the face.
	var tongue:=form.vertices.size()
	form.path(MOUTH_BASE,Vector3(.0,-.034,-.043),
			TASTE,.008,.0043,Color("784221"),6,7)
	form.oval(TASTE,Vector3(.0067,.004,.007),BLACK,Basis.IDENTITY,8,5)
	_coat(form,tongue,.0)
	# The pad and the feelers share a finish. Only the pad folds back.
	for i in range(tongue,form.vertices.size()):
		form.coords[i].y = -2.


static func _make() -> void:
	if _head_mesh and _body_mesh:return
	var mat:=ShaderMaterial.new()
	mat.shader=HONEY
	var body:=FORMS.new()
	var mask:=FORMS.new()
	_coat_body(body)
	_face(mask)
	_body_mesh=body.mesh(mat)
	_head_mesh=mask.mesh(mat)


func _piece(title: StringName, shape: ArrayMesh, at:=Vector3.ZERO) -> MeshInstance3D:
	var part:=MeshInstance3D.new()
	part.name=title
	part.mesh=shape
	part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.position=at
	add_child(part)
	return part


func setup() -> void:
	if is_instance_valid(head):return
	_make()
	name="InTheSun"
	_piece(&"Honey",_body_mesh)
	head=_piece(&"Eyes",_head_mesh,HEAD)
	wings=WINGS.new()
	legs=LEGS.new()
	add_child(wings)
	add_child(legs)
	wings.setup()
	legs.setup()
	pose(0.,.0,.0,.0)


# A small hinge under the cheek. Send the same scaled rotation and
# translation to the face and the contact probe. Only the two actual
# sips unfold the pad. The hinge never shifts relative to the head.
static func fold(amount: float) -> Vector4:
	var t := 1.-smoothstep(.05,.962,amount)
	var angle := -.60*t
	var scale_ := 1.-.45*t
	var c := cos(angle)*scale_
	var s := sin(angle)*scale_
	return Vector4(c,s,(1.-c)*MOUTH_BASE.y+s*MOUTH_BASE.z,
			(1.-c)*MOUTH_BASE.z-s*MOUTH_BASE.y)


static func fold_point(p: Vector3, pose_: Vector4) -> Vector3:
	return Vector3(p.x*Vector2(pose_.x,pose_.y).length(),
			p.y*pose_.x-p.z*pose_.y+pose_.z,p.y*pose_.y+p.z*pose_.x+pose_.w)


func pose(phase:float, air:float, sip:float, glance:float) -> void:
	if not is_instance_valid(head):return
	var t:=phase if is_finite(phase) else .0
	var flying:=clampf(air,0.,1.) if is_finite(air) else 0.
	var drink:float=clampf(sip,0.,1.)*(1.-flying) if is_finite(sip) else 0.
	var turn:=clampf(glance,-1.,1.) if is_finite(glance) else 0.
	var pad := fold(drink)
	if pad!=_pad:
		_pad=pad
		head.set_instance_shader_parameter(&"taste_pose",pad)
	head.rotation=Vector3(-.39*drink,.36*turn*(1.-drink),.14*turn*(1.-drink))
	head.position=HEAD+Vector3.DOWN*.011*drink
	wings.pose(t,flying,drink)
	legs.pose(t,flying,drink)


func face() -> Vector3:
	return head.transform*Vector3(.0,.009,-.042)


func mouth() -> Vector3:
	return head.transform*fold_point(TASTE,_pad)
