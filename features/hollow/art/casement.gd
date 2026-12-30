extends RefCounted
## Through the actual east gable. The two existing pivots still belong to
## QuietHouse's breeze. Interior brass covers the plate, spindle and grip.
const FORMS := preload("res://features/hollow/art/forms.gd")
const GRAIN := preload("res://features/hollow/art/casement.gdshader")
const UP := Vector3.UP
const ASH := Color("e7bd86")
const IVORY := Color("eddab1")
const RETURN := Color("bc7c3c")
const GOLD := Color("d3984a")
const DARK := Color("784425")
const EYE := Vector3(3.797,4.078,-1.94)
var _daylight: Environment
var _prior: Environment
var _actor_was_visible := true
var _in_use := false


func install(house: Node3D) -> void:
	var root := house.get_node("EastCasement")
	var varnish := ShaderMaterial.new()
	varnish.shader = GRAIN
	var glass := StandardMaterial3D.new()
	glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode=BaseMaterial3D.CULL_DISABLED
	glass.albedo_color=Color(.91,.938,1.,.20)
	glass.metallic=.12
	glass.roughness=.23
	glass.rim_enabled=true
	glass.rim=.27
	glass.rim_tint=.44
	var brass := ShaderMaterial.new()
	brass.shader = preload("res://features/hollow/art/brass.gdshader")
	for item in ["LeafSouth","LeafNorth"]:
		var pivot := root.get_node(item) as Node3D
		if pivot.has_node("IvoryStiles"):continue
		for old in pivot.get_children():
			if old is MeshInstance3D and String(old.name).begins_with("Part"):
				old.hide()
		_leaf(pivot,1. if item=="LeafSouth" else -1.,varnish,brass,glass)
	if root.has_node("AshLanding"):return
	var frame := FORMS.new()
	_rail(frame,Vector3(4.966,3.731,-2.),Vector3.BACK,Vector3.RIGHT,1.37,.407,.063,ASH)
	_rail(frame,Vector3(4.766,3.702,-2.),Vector3.BACK,Vector3.RIGHT,1.38,.055,.055,RETURN)
	for sign_x in [-1.,1.]:
		var foot := Vector3(4.928,4.45,-2.+sign_x*.61)
		_rail(frame,foot,UP,Vector3.RIGHT,1.514,.225,.063,ASH)
		_rail(frame,foot+Vector3(-.089,0.,-.035*sign_x),UP,Vector3.RIGHT,1.49,.051,.029,IVORY)
	_rail(frame,Vector3(4.928,5.19,-2.),Vector3.BACK,Vector3.RIGHT,1.35,.235,.049,IVORY)
	frame.finish(root,"AshLanding",varnish)


func _leaf(parent:Node3D,side:float,wood:Material,metal:Material,pane:Material) -> void:
	var trim := FORMS.new()
	var catch := FORMS.new()
	# A slightly wider opening clears the full net and flowering crown
	# including the little grip, and leaves room for the swaying curtain.
	var angle := deg_to_rad(5.06)
	var out := Vector3(cos(angle),0.,side*sin(angle))
	var inside := Vector3(sin(angle),0.,-side*cos(angle))
	var hinge := Vector3(5.006,4.45,-2.+.577*side)
	var end := hinge+.574*out
	var centre := (hinge+end)*.5
	for p:Vector3 in [hinge,end]:
		_rail(trim,p,UP,out,1.405,.051,.049,IVORY)
		_rail(trim,p+inside*.024,UP,out,1.391,.043,.010,ASH)
	for y in [-.68,-.342,.359,.68]:
		_rail(trim,centre+UP*y,out,UP,.542,.046,.044,IVORY)
		_rail(trim,centre+UP*y+inside*.023,out,UP,.517,.029,.012,ASH)
	for i in 3:
		_rail(trim,centre+out*((i-1)*.134)+UP*.519,UP,out,.303,.016,.019,IVORY)
	for s in [-1.,1.]:
		_rail(trim,centre+out*s*.253-UP*.161,UP,out,.99,.012,.031,RETURN)
	for h in [-.526,-.106,.54]:
		var pin:Vector3 = hinge-out*.029+inside*.032+UP*h
		catch.twig(PackedVector3Array([pin-UP*.063,pin-UP*.054,pin+UP*.054,pin+UP*.063]),
			PackedFloat32Array([.008,.013,.013,.008]),GOLD,18)
		for j in [-1.,1.]:
			catch.oval(pin+UP*.054*j,Vector3(.014,.007,.014),DARK)
		var root := pin+out*.041
		var pin_axes := Basis(out,UP,out.cross(UP))
		_rail(catch,root,UP,out,.113,.079,.009,GOLD)
		for i in [-1.,1.]:
			catch.oval(root+inside*.006+UP*.036*i+out*.012,Vector3(.006,.006,.004),DARK,pin_axes,10,6)
	var plate := end-UP*.358+inside*.029
	var basis := Basis(out,UP,out.cross(UP))
	catch.oval(plate,Vector3(.024,.087,.008),DARK,basis)
	catch.oval(plate+inside*.006,Vector3(.020,.081,.008),GOLD,basis)
	for j in [-1.,1.]:
		var pin : Vector3 = plate+UP*.067*j+inside*.013
		catch.oval(pin,Vector3.ONE*.0046,DARK)
		catch.oval(pin+inside*.002,Vector3.ONE*.0039,GOLD)
	var a := plate+UP*.047+inside*.012
	var b := plate-UP*.047+inside*.012
	var tip := inside*.044-out*.016
	catch.twig(PackedVector3Array([a,a+inside*.019,a+tip*.835-UP*.006,a+tip-UP*.018,a.lerp(b,.5)+tip*1.04,b+tip+UP*.018,b+tip*.835+UP*.006,b+inside*.019,b]),
		PackedFloat32Array([.012,.008,.007,.006,.0067,.006,.007,.008,.012]),GOLD,12)
	trim.finish(parent,"IvoryStiles",wood)
	catch.finish(parent,"BrassCatch",metal,false)
	var glass := MeshInstance3D.new()
	glass.name="MorningGlass"
	var panel := QuadMesh.new()
	panel.size=Vector2(.539,1.326)
	glass.mesh=panel
	glass.material_override=pane
	glass.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.transform=Transform3D(basis,centre)
	parent.add_child(glass)


# Rounded rectangular section. UVs are in metres along and around a rail.
func _rail(mesh:FORMS,at:Vector3,axis:Vector3,u:Vector3,length:float,width:float,height:float,tint:Color) -> void:
	var v := axis.cross(u)
	var r := minf(.007,minf(width,height)*.31)
	var start := mesh.vertices.size()
	var ink := tint.srgb_to_linear()
	for j in 2:
		var edge := at+axis*((j-.5)*length)
		var run := 0.
		var last := Vector3.ZERO
		for i in 17:
			var arc := floori((i%16)/4.)
			var a := (.5*arc+(i%4)/6.)*PI
			var n := u*cos(a)+v*sin(a)
			var turn := u*(width*.5-r)*(1. if arc==0 or arc==3 else -1.) + v*(height*.5-r)*(1. if arc<2 else -1.)
			var point := edge+turn+r*n
			if i>0:run+=point.distance_to(last)
			mesh.put(point,n,ink,Vector2(j*length,run))
			last=point
	mesh.connect_strip(start,16)
	for j in 2:
		var base := start+j*17
		var hub := mesh.vertices.size()
		mesh.put(at+axis*((j-.5)*length),axis*(2.*j-1.),ink*.81)
		for i in 16:
			mesh.triangles.append_array(PackedInt32Array([hub,base+i+j,base+i+1-j]))


func observe(host:Node,seconds:float) -> void:
	var cam:Camera3D = host.sequence_camera
	if not _in_use:
		_actor_was_visible=host.runner.visible
		_prior=cam.environment
		_in_use=true
		if not _daylight:
			_daylight=host.get_node("Environment").environment.duplicate()
			_daylight.fog_density=.00106
			_daylight.fog_sky_affect=.095
			_daylight.tonemap_exposure=.854
			_daylight.adjustment_saturation=.945
	# Leave character position, controls and the real window untouched.
	host.runner.visible=false
	cam.environment=_daylight
	var approach := smoothstep(.2,3.35,seconds)
	var size := host.get_viewport().get_visible_rect().size as Vector2
	var aspect := clampf(size.x/maxf(1.,size.y),1.36,2.46)
	var horizontal := lerpf(50.32,49.68,approach)
	cam.fov=rad_to_deg(2.*atan(tan(deg_to_rad(horizontal*.5))/aspect))
	cam.global_position=EYE+Vector3(.025,.004,.002)*approach-Vector3.UP*.047*smoothstep(1.77,2.28,aspect)
	cam.look_at(cam.global_position+Vector3(65.,-1.991,-3.11+.35*approach))
	cam.make_current()


func release(host:Node) -> void:
	if not _in_use:return
	if is_instance_valid(host.runner):
		host.runner.visible=_actor_was_visible
	if is_instance_valid(host.sequence_camera) and host.sequence_camera.environment==_daylight:
		host.sequence_camera.environment=_prior
	_in_use=false
	_prior=null
