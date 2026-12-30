extends RefCounted
## Keep the invitation's surveyed position, glint and story visibility.
## Hinge the four wings about the thorax, with a softer hindwing stroke.
var body := Node3D.new()
var wings := []
var previous := {}
var plain: Node3D
var elapsed := 0.
var dust := preload("res://features/hollow/bank/gleam.gd").new()

func setup(actor):
	plain=actor.get_node_or_null("ButterflyModel") as Node3D
	for part in actor.get_children():
		if str(part.name).begins_with("Part"):previous[part]=part.visible
	body.name="OrchardGuide"
	actor.add_child(body)
	body.add_child(dust)
	body.scale=Vector3.ONE*.46
	body.hide()
	oval(Vector3.ZERO,Vector3(.037,.042,.187),Color("#592318"))
	oval(Vector3(0.,.008,-.075),Vector3(.049,.051,.062),Color("#47201a"))
	for side in [-1.,1.]:
		var p=Vector3(.012*side,.016,-.082)
		for j in 7:
			var t=(j+1)/7.
			var tip=Vector3(side*(.013+.054*t),.016+.058*t*t,-.081-.057*t)
			var m=oval((tip+p)*.5,Vector3(.0035,.0035,tip.distance_to(p)*1.31),Color("#391c1a"))
			m.basis=Basis.looking_at(tip-p)*Basis.from_scale(m.scale)
			p=tip
		oval(p,Vector3.ONE*.01,Color("#ffb23c"))
		for back in [true,false]:
			var wing=MeshInstance3D.new()
			wing.mesh=panel(side,back)
			wing.position=Vector3(side*.009,0.,.024 if back else -.022)
			body.add_child(wing)
			wings.append([wing,side,back])

func oval(p,size,tint):
	var shape=SphereMesh.new()
	shape.radial_segments=16
	shape.rings=9
	shape.radius=.5
	shape.height=1.
	var node=MeshInstance3D.new()
	node.mesh=shape
	node.position=p
	node.scale=size
	node.material_override=StandardMaterial3D.new()
	node.material_override.albedo_color=tint
	body.add_child(node)
	return node

func panel(side,back):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 17:
		var r=i/16.
		for j in 49:
			var t=j/48.
			var sweep=sin(PI*t)
			var width=pow(maxf(.001,sweep),.73)
			var lobe=1.+.021*cos(t*10.*PI)
			var x=(.12-.12*cos(TAU*t)) if back else (.15-.15*cos(TAU*t))
			var z=(.076+.108*sin(TAU*t-.74)) if back else (-.068+.132*sin(TAU*t+.54))
			if back:x*=.92
			var pos=Vector3(x*side,.028*width+.014*sin(TAU*t)+(.0 if back else .009),z)*r*lobe
			st.set_normal(Vector3(-side*.35*r,1.,.24*sin(TAU*t)).normalized())
			st.set_uv(Vector2(t,r))
			st.add_vertex(pos)
			if i and j:
				for k in [-50,-49,0,-50,0,-1]:st.add_index(i*49+j+k)
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://features/hollow/bank/forewing.gdshader")
	mat.set_shader_parameter("fore",not back)
	st.set_material(mat)
	return st.commit()

func show_guide(enabled):
	body.visible=enabled
	if is_instance_valid(plain):plain.visible=not enabled
	for part in previous:part.visible=false if enabled else previous[part]

func update(trail,delta):
	elapsed+=delta
	var beat=elapsed*16.+.39*sin(elapsed*4.5)
	# The field owns the world heading and nose contact. This mesh inherits
	# that transform so it cannot turn a second time through the face.
	var nose: float = smoothstep(.64,.91,trail._invite_time)*(1.-smoothstep(2.13,2.46,trail._invite_time)) if trail.inviting else 0.
	var still := maxf(nose,1. if trail.log_perching() else 0.)
	# Once clear of her nose the first two strokes of the broad wings are
	# a small, unhurried flourish. Match the rhythm of her reaching hand.
	var lift: float = trail._invite_time if trail.inviting else 0.
	var opening := smoothstep(2.15,2.39,lift)*(1.-smoothstep(2.72,3.13,lift))
	dust.advance(delta,body.global_position,trail.invited and not trail.inviting,trail.log_perching())
	body.scale = Vector3.ONE*lerpf(.46,.344,nose)
	body.rotation=Vector3(.13+.07*sin(beat),0.,.08*sin(beat*.42))*(1.-still)
	body.rotation.x=lerpf(body.rotation.x,.36+.09*sin((lift-2.5)*11.),opening)
	body.rotation.z=lerpf(body.rotation.z,.16,opening)
	for w in wings:
		var angle := lerpf(.49+.53*sin(beat-(.31 if w[2] else 0.)),1.27+.114*sin(elapsed*6.8),still)
		var crest := 1.10+.254*cos(14.*(lift-2.507)-(.54 if w[2] else 0.))
		w[0].rotation.z=w[1]*lerpf(angle,crest,opening)
