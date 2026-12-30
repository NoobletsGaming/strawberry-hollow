extends RefCounted
## Compose a second, lower storey under the mature crowns. Keep surveyed
## roots fixed and bend the younger stems toward openings in the canopy.
var _grove := []
var _fronds := [[], [], []]
var _rng := RandomNumberGenerator.new()

func frame(host, p:Vector3, h:float, w:float, d:float, i:int, surveyed:bool) -> Array:
	var delta:Vector3 = p-host.grove_pt(0.,0.)
	var s:float = delta.dot(host.forward)
	var r:float = host.trail_clearance(p)
	if d < 4.3 or d > 32.:
		return [p,h,w]
	# Vary maturity in patches rather than alternating all the way down the trail.
	var exposure := .51*sin(.68*s+.27*r)+.33*cos(.58*r-.39*s)+.16*sin(4.71*i)
	var size := smoothstep(-.63,.75,exposure)
	var rear := s < -3.5
	var juvenile := size < .31 and d>8. and absf(r)>3.
	if not surveyed and d>6.2 and absf(r)>3.95:
		var shift:Vector3 = host.forward*(.83*cos(i*1.45)+.42*sin(s*.88))
		shift += host.across*(.71*sin(i*4.4))
		var candidate:=p+shift
		var ground:float=host.opening.get_node("Terrain").data.get_height(candidate)
		if is_finite(ground) and absf(host.trail_clearance(candidate))>3.43:
			p=candidate
			p.y=ground
	if juvenile:
		w*=.57+.14*size
		h=clampf(h*.68,3.6,6.9)
	else:
		h*=lerpf(.93,1.41,size)
		w*=lerpf(.72,1.15,size)
	if rear and d<10.:
		# The garden-side light hits a tall leader beside the short, spreading fork.
		h*=1.31 if r>0. else 1.08
	if d<22. and absf(r)>1.9:
		_grove.append([p,h,w,i,r,s,size])
	return [p,h,w]

func extend_trail(host,stems: MultiMesh) -> void:
	# Use surveyed anchors beyond the bend. Build these after the centre
	# so a change in the margins never reseeds the main trees.
	var prior=host.rng.state
	host.rng.seed=16391
	for i in stems.instance_count:
		var pose=stems.get_instance_transform(i)
		var foot=pose.origin-Vector3.UP*pose.basis.y.length()*.5
		var q:Vector3=foot-host.BASE_PT
		var dist=Vector2(q.x,q.z).length()
		if dist<=29. or not host.margins.contains_tree(q):continue
		var w=.71+.49*(.5+.5*sin(i*4.74))
		var h=4.9+2.3*(.5+.5*cos(i*2.29))
		host.woodland_tree(foot,h,w,dist,i)
		host.crown(foot,h,w,dist,i)
	host.rng.state=prior

func build(host) -> void:
	_rng.seed=41238
	# Secondary boughs begin inside their own parent, including its lean.
	for item in _grove:
		var p:Vector3=item[0]
		var tree:MeshInstance3D=host.get_node_or_null("GroveStem"+str(item[3]))
		if not tree or not tree.position.is_equal_approx(p):continue
		var d:float=p.distance_to(host.grove_pt(0.,0.))
		var r:float=item[4]
		var s:float=item[5]
		if d<5.9 or (s>0. and absf(r)<3.6) or (d>11. and item[3]%3==2):continue
		var trunk_width:float=item[2]
		var base_y:=minf(item[1]*.42,_rng.randf_range(1.36,2.52))
		var close:=absf(r)<3.7
		if close:base_y=maxf(base_y,1.79)
		var axis:Vector3=host.across*(-signf(r))
		axis=axis.rotated(Vector3.UP, _rng.randf_range(-1.61,1.61))
		if close:axis=host.forward.rotated(Vector3.UP,_rng.randf_range(-.43,.43))*(1. if item[3]%2==0 else -1.)
		var start:=p+tree.basis.y*base_y
		var radius:=clampf(trunk_width*.163,.052,.176)
		_begin(host,p)
		_bough(host,start,axis,_rng.randf_range(.89,1.52),radius,1 if item[3]%3==0 else 0)
		if item[3]%4==1:
			_bough(host,start-Vector3.UP*.31,axis.rotated(Vector3.UP,2.72),.86,radius*.63,0)
		_finish(host,p)
	# Uneven clusters of smaller trees interrupt the backlit ranks. Keep the central opening
	# free for the guide and frame the walk with staggered flowering boughs.
	for spec in [[-11.4,2.85,1.05,true],[-13.4,4.83,.71,true],[-9.,6.6,.9,false],[-7.8,7.6,1.1,false],[-14.,-3.6,1.21,false],[-15.,-5.7,.78,false],[-14.9,-8.,1.28,false],[-2.46,8.9,.94,false],[.4,8.3,.72,false],[2.,11.9,1.2,false],[5.,7.9,1.08,false],[7.,-9.,.8,false],[5.6,-8.7,1.24,false],[8.1,-10.9,1.1,false],[9.,1.,.94,false],[.11,-5.27,1.04,true],[3.7,3.92,1.12,true],[7.5,-1.18,1.25,true]]:
		var base:Vector3=host.grove_pt(0.,0.)+host.forward*spec[0]+host.across*spec[1]
		if absf(host.trail_clearance(base))<2.28:continue
		base.y=host.soil_y(base)-.06
		_sapling(host,base,spec[2],spec[3])
	# Lower framing arches and drifts of pink on the banks. The
	# passage below both forks stays open for the camera and guide.
	var origin:Vector3=host.grove_pt(0.,0.)
	for spec in [[-6.5,-2.8,1.16],[-9.,3.75,.91],[4.65,2.9,1.08],[7.8,-3.35,.94]]:
		var s=spec[0]
		var base:Vector3=origin+host.forward*s+host.across*(host.trail_bend(s)+spec[1])
		base.y=host.soil_y(base)-.07
		_arch(host,base,-signf(spec[1])*host.across,spec[2])
	for spec in [[-4.8,2.23,.56],[-3.8,2.45,.49],[-7.7,-2.54,.72],[2.22,-2.97,.46],[3.36,-3.16,.49],[5.9,2.37,.67],[8.1,-2.28,.79],[-12.3,-2.26,.88]]:
		var s=spec[0]
		var base:Vector3=origin+host.forward*s+host.across*(host.trail_bend(s)+spec[1])
		base.y=host.soil_y(base)-.09
		_thicket(host,base,spec[2])
	# Stagger the last crowns across the bend, leaving the pitch open.
	for spec in [[12.,-11.,1.15],[17.,-23.,1.39],[20.,-17.4,.86],[23.,-24.6,1.23],[27.,-18.,1.12],[33.,-19.,1.37],[28.,-25.,1.14],[35.9,-27.,1.29],[31.,-31.,1.13],[38.4,-33.,1.42],[33.,-39.,1.13],[42.,-37.,1.28],[40.,-45.,1.16],[-23.,10.8,1.19],[-26.,3.,1.17],[-30.,10.,1.33],[-34.,1.9,1.24]]:
		var foot:Vector3=host.BASE_PT+Vector3(spec[0],0.,spec[1])
		if host.margins.clearance(foot)<2.46:continue
		foot.y=host.soil_y(foot)-.12
		_sapling(host,foot,spec[2],int(foot.x*3.)%3==1)
	var earlier_seed:=_rng.state
	# Low sheltered beds along the turn. Keep the dew and the road clear.
	for spec in [[27.,-23.8,.71],[26.,-18.7,.56],[29.,-26.8,.58],[34.1,-25.2,.64],[29.5,-29.6,.61],[36.1,-30.,.79],[32.6,-34.,.73],[38.6,-35.1,.62],[34.6,-38.2,.71],[36.2,-40.,.62],[42.24,-37.98,.55],[39.3,-43.6,.74],[44.65,-40.45,.56],[41.6,-45.3,.87]]:
		var foot:Vector3=host.BASE_PT+Vector3(spec[0],0.,spec[1])
		if host.margins.clearance(foot)<1.63:continue
		foot.y=host.soil_y(foot)-.037
		_thicket(host,foot,spec[2])
	for spec in [[27.,-24.9,1.25],[36.6,-29.7,1.22],[33.1,-37.8,1.1],[42.46,-35.43,1.14],[46.27,-40.36,1.12],[41.,-47.3,1.22]]:
		var foot:Vector3=host.BASE_PT+Vector3(spec[0],0.,spec[1])
		foot.y=host.soil_y(foot)-.09
		_sapling(host,foot,spec[2],spec[0]>38.)
	_rng.state=earlier_seed
	host.reach.banks(self)
	host.park.borders(self)
	for k in 3:
		if _fronds[k].is_empty():continue
		var source:Mesh=_spray(k) if k!=2 else _flowers()
		if k!=2:source.set_meta(&"cluster",false)
		var poses:Array=_fronds[k]
		var mm:=MultiMesh.new()
		mm.mesh=source
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.instance_count=poses.size()
		for i in poses.size():mm.set_instance_transform(i,poses[i])
		var node:=MultiMeshInstance3D.new()
		node.name="LowerCanopy%d"%k
		node.multimesh=mm
		node.extra_cull_margin=.22
		host.add_child(node)
		var material:StandardMaterial3D=source.surface_get_material(0).duplicate()
		material.albedo_color=[Color("#507437"),Color("#87a542"),Color.WHITE][k]
		host.wind(node,material,true)
		node.material_override.set_shader_parameter("veins",k<2)
		_fronds[k].clear()
	_grove.clear()
	host.wood_detail=0

# Short, irregular flowering canes under the trees. Keep the blooms
# below the flight path and let dark leaves show through in clusters.
func _thicket(host,p:Vector3,size:float) -> void:
	var up=Vector3.UP
	_begin(host,p)
	for i in 9:
		var axis=Vector3.RIGHT.rotated(up,i*2.4+size*9.)
		var span=size*_rng.randf_range(.39,1.21)
		var height=size*_rng.randf_range(.58,1.36)
		var elbow=p+axis*span*.43+up*height*.7
		var tip=p+axis*span+up*height
		host.carve([p-up*.09,elbow,tip],[.024,.014,.005])
		_fringe(elbow,axis,size*_rng.randf_range(.51,.72),0)
		_fringe(tip,axis,size*_rng.randf_range(.39,.68),1 if i%3==2 else 0)
		if i%3==1 or _rng.randf()<.27:
			_fringe(tip+up*size*.15,axis,size*_rng.randf_range(.26,.44),2)
	_finish(host,p)

func _arch(host,p:Vector3,axis:Vector3,size:float) -> void:
	_begin(host,p)
	var up=Vector3.UP
	var side=axis.cross(up)
	var elbow=p+(up*1.72+axis*.16)*size
	var fork=elbow+(up*.93+axis*.62+side*.37)*size
	var shoulder=fork+(up*.56+axis*.89+side*.19)*size
	var tip=shoulder+(up*.21+axis*1.13-side*.22)*size
	host.carve([p-up*.31,p+up*.4-axis*.16,elbow,fork,shoulder,tip],[.66,.43,.318,.227,.135,.049])
	for i in 6:
		var radial=axis.rotated(up,i*2.4)
		host.carve([p+up*.84,p+radial*.44+up*.36,p+radial*.83+up*.14,p+radial*1.38-up*.08],[.22,.235,.123,.012])
	for i in 5:
		var origin=fork.lerp(shoulder,i*.38) if i<3 else shoulder.lerp(tip,(i-2)*.38)
		var direction=axis.rotated(up,[1.87,-1.73,.43,1.22,-1.02][i])
		_bough(host,origin,direction,(1.27-i*.092)*size,.135-i*.018,i%2)
	_bough(host,elbow,-axis,.99,.16,0)
	_finish(host,p)

func _begin(host,foot:Vector3) -> void:
	host.tree_base=foot
	host.growth=SurfaceTool.new()
	host.growth.begin(Mesh.PRIMITIVE_TRIANGLES)
	host.wood_detail=1
	host.order=0

func _finish(host,foot:Vector3) -> void:
	host.growth.generate_normals()
	var branches=host.install(host.growth.commit(),host.back_bark)
	branches.position=foot

func _fringe(p:Vector3,axis:Vector3,span:float,style:int) -> void:
	var orientation:=Basis(Vector3.UP,_rng.randf_range(-3.,3.))*Basis(Vector3.RIGHT,_rng.randf_range(-.72,.72))
	var scale_:=Vector3(span,.74*span,.81*span)
	_fronds[style].append(Transform3D(orientation.scaled(scale_),p))
	if style==2:
		_fronds[0].append(Transform3D(orientation.scaled(scale_*.84),p-axis*.18-Vector3.UP*.12))

func _bough(host,start:Vector3,axis:Vector3,span:float,radius:float,style:int) -> void:
	var u:=Vector3.UP
	var side:=axis.cross(u)
	var bend:=_rng.randf_range(-.26,.32)
	var elbow:=start+(axis*.47+u*.38+side*bend)*span
	var fork:=elbow+(axis*.36+u*.09-side*bend*.53)*span
	var tip:=fork+(axis*.61+u*_rng.randf_range(-.12,.54)+side*bend)*span
	host.carve([start-axis*.075-u*.12,start.lerp(elbow,.41)+u*.07,elbow,fork,tip],[radius,radius*.86,radius*.61,radius*.41,.009])
	for sign_ in [-1.,1.]:
		var stem:=elbow if sign_>0. else fork
		var arm:Vector3=stem+(side*sign_*.4+axis*.32+u*_rng.randf_range(.05,.37))*span
		var end:Vector3=arm+(axis*.28+side*sign_*.19+u*_rng.randf_range(-.17,.46))*span
		host.carve([stem,arm,end],[radius*.44,radius*.22,.006])
		_fringe(end,axis,_rng.randf_range(.41,.65)*span,style)
	_fringe(tip,axis,_rng.randf_range(.53,.81)*span,style)
	_fringe(fork+u*.18,axis,.51*span,1 if style==2 else 0)

func _sapling(host,p:Vector3,size:float,flowering:bool) -> void:
	var axis:=Vector3.RIGHT.rotated(Vector3.UP,_rng.randf_range(-PI,PI))
	var u:=Vector3.UP
	var heel:=p+(axis*.22+u*.6)*size
	var joint:=p+(axis*.32+u*1.17)*size
	var upper:=joint+(u*.64-axis*.16)*size
	var top:=upper+(axis*.61+u*.91)*size
	_begin(host,p)
	host.carve([p-u*.17,heel,joint,upper,top],[.23*size,.14*size,.116*size,.078*size,.015])
	for i in 4:
		var direction:=axis.rotated(u,i*TAU*.25)
		host.carve([p+u*.35*size,p+direction*.26*size+u*.16*size,p+direction*.65*size-u*.09],[size*.094,size*.071,.03])
	for i in 6:
		var start:=joint.lerp(upper,i*.32) if i<3 else upper.lerp(top,(i-3)*.32)
		var radial:=axis.rotated(u,i*2.4)
		_bough(host,start,radial,size*(1.13-.111*i),size*(.088-.008*i),2 if flowering else i%2)
	_finish(host,p)

# Close sprays need a fold, a midrib and a tapered blade. A separate
# seed keeps the parent branches and the canopy silhouette stable.
func _spray(style:int) -> Mesh:
	var g:=RandomNumberGenerator.new()
	g.seed=6613+style
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var index:=0
	for j in 144:
		var a:=g.randf()*TAU
		var r:=sqrt(g.randf())
		var radial:=Vector3(cos(a),0,sin(a))
		var pivot:=radial*r+Vector3.UP*(.31*(1.-r*r)+g.randf_range(-.23,.26))
		var axis:=(radial+Vector3.UP*g.randf_range(-.89,.62)).normalized()
		var side:=axis.cross(Vector3.UP).normalized().rotated(axis,g.randf_range(-.94,.94))
		var face:=side.cross(axis).normalized()
		var length_:=g.randf_range(.09,.183)
		var width:=length_*g.randf_range(.39,.63)
		var value:=g.randf_range(.62,1.07)*(.65+.35*r)
		var hue:=Color(.72,.88,1.).lerp(Color(1.13,1.,.74),g.randf())
		for k in 5:
			var t:=float(k)/4.
			var span:float=width*[.021,.93,1.,.68,.012][k]
			var spine:=pivot+axis*length_*(2.*t-1.)+face*length_*(.28*sin(t*PI)-.19*t)
			for i in 3:
				var x:=float(i-1)
				var normal:Vector3=(face+axis*(.095-.44*cos(PI*t))-side*x*.51).normalized()
				var color:Color=hue*value*(.58+.55*t)*(1.14 if i==1 else .88)
				color.a=1.
				st.set_color(color)
				st.set_uv(Vector2(x,t))
				st.set_normal(normal)
				st.add_vertex(spine+side*x*span+face*absf(x)*span*.29)
				if k>0 and i>0:
					for offset in [-4,-1,0,-4,0,-3]:st.add_index(index+offset)
				index+=1
	var mesh:=st.commit()
	var mat:=StandardMaterial3D.new()
	mat.backlight=Color(.22,.31,.095)
	mesh.surface_set_material(0,mat)
	return mesh


func _flowers() -> Mesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 51:
		var a:=j*2.4
		var ring:=sqrt(float(j)/51.)
		var out:=Vector3(cos(a),0,sin(a))
		var pivot:=out*ring*.92+Vector3.UP*(.47*(1.-ring)+_rng.randf_range(-.19,.19))
		var axis:=(out+Vector3.UP*_rng.randf_range(-.65,1.05)).normalized()
		var r:=_rng.randf_range(.056,.133)
		var tint:=Color("#ea407e").lerp(Color("#ffdeea"),_rng.randf_range(.13,.98)).srgb_to_linear()
		for k in 5:
			var direction:=axis.cross(Vector3.UP).rotated(axis,k*TAU*.2).normalized()
			var side:=direction.cross(axis)
			var hub:=pivot+direction*r*.51+axis*r*.035
			for l in 9:
				for u in [-1,l,l+1]:
					var phase:float=TAU*u/9.
					var t:=.51 if u==-1 else .51-.49*cos(phase)
					var x:=0. if u==-1 else sin(phase)*(.25+.24*t)
					var v:=hub if u==-1 else pivot+r*(direction*t+side*x+axis*(.24*t*t+.29*x*x))
					st.set_color(Color("#de7b15").srgb_to_linear().lerp(tint,smoothstep(.07,.43,t)))
					st.set_normal((axis+Vector3.UP*.39-direction*t*.43-side*x*.66).normalized())
					st.add_vertex(v)
	var mesh:=st.commit()
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.backlight=Color(.83,.39,.23)
	mesh.surface_set_material(0,mat)
	return mesh
