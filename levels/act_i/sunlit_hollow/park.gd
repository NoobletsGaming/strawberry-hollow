extends Node3D
## Park placements share the Hollow's clay, planting, daylight and character.
## Survey metres throughout. The pitch installs its own graded timber boundary.
var wood
var terrain
var pitch
var winds := []
var underfoot: Array[ShaderMaterial] = []
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var sun_defaults := {}
var soil
var elapsed := 0.0
var prior_camera
var prior_env
var foreground := []

func plant(host):
	wood=host
	terrain=wood.opening.get_node("Terrain").data
	rng.seed=49103
	noise.seed=78114
	noise.frequency=1.
	noise.fractal_octaves=3
	var survey=wood.opening.get_node("Survey")
	for item in ["Pitch","PitchLoop","FloweringTree","Ball/Part001"]:
		var part=survey.get_node(item)
		wood.margins.parts[part]=part.visible
	for part in survey.get_node("Walk").get_children():
		wood.margins.parts[part]=part.visible
	pitch=load(wood.dir+"pitch.gd").new()
	pitch.build(self)
	# The survey has a straight top rail across the entire front, including
	# the gate. Replace just the pitch shapes when the finished rails exist.
	# The garden latch and the rest of the boundary are still in use.
	var edge := wood.opening.get_node("NaturalBoundaries/GardenEdge") as StaticBody3D
	for shape in edge.get_children():
		if shape is CollisionShape3D and String(shape.name).begins_with("RailCollision"):
			shape.disabled = true
	pitch.ball.hide()
	pitch.practice.hide()
	if wood.building:await wood.next_batch
	load(wood.dir+"blossom.gd").new().build(self)
	preload("res://features/hollow/art/foothills.gd").new().install(self)
	if wood.building:await wood.next_batch
	await earth()
	await verges()
	await scatter()
	wood.forest_env.sky=preload("res://features/hollow/art/mint_street.gd").sky()
	wood.forest_env.background_mode=Environment.BG_SKY
	var sun=wood.opening.get_node("Sun")
	for key in ["light_energy","light_color","rotation","shadow_opacity","shadow_blur","directional_shadow_max_distance","directional_shadow_split_1","shadow_normal_bias"]:
		sun_defaults[key]=sun.get(key)

# Ease into the outdoor grade while the door opens. This only touches
# the lens and sun. The visitor, wind clock and contact pass start outside.
var porch_light := false
var porch_sun := {}
var porch_done := false

func approach_door(seconds: float) -> void:
	var cam = get_viewport().get_camera_3d()
	if not cam:return
	var sun = wood.opening.get_node("Sun")
	if not porch_light:
		show_park(true)
		porch_light = true
		for key in sun_defaults:porch_sun[key] = sun.get(key)
		if not wood.grove_ready:wood.set_grove_light(0.,0)
		wood.margins.transition(wood,60.)
	if prior_camera != cam:
		release_view()
		prior_camera = cam
		prior_env = cam.environment
		cam.environment = wood.forest_env
	if porch_done:return
	var u := smoothstep(0.,1.1,seconds)
	for key in sun_defaults:
		sun.set(key,lerp(sun_defaults[key],porch_sun[key],u))
	var base = wood.opening.get_node("Environment").environment
	var env = wood.forest_env
	env.ambient_light_color = base.ambient_light_color.lerp(Color("#b2d3ff"),u)
	env.ambient_light_energy = lerpf(base.ambient_light_energy,.63,u)
	env.fog_density = lerpf(.13,.31,u)
	env.fog_light_color = base.fog_light_color.lerp(Color("#b7d6e5"),u)
	env.adjustment_contrast = lerpf(base.adjustment_contrast,1.022,u)
	wood.margins.grade(env,.79*u)
	porch_done = u >= 1.

func finish_door() -> void:
	if not porch_light:return
	show_park(false)

func show_park(enabled):
	if porch_light:
		porch_light = false
		porch_done = false
		wood.margins.current = -1.
	pitch.ball.visible=enabled
	pitch.practice.visible=enabled
	var sun=wood.opening.get_node("Sun")
	if not enabled:
		for key in sun_defaults:sun.set(key,sun_defaults[key])
		release_view()
		return
	sun.light_energy=2.16
	sun.light_color=Color("#ffe2b0")
	sun.rotation=Vector3(-.86,-.91,0.)
	sun.shadow_opacity=.88
	sun.shadow_blur=2.42
	sun.shadow_normal_bias=.43
	sun.directional_shadow_split_1=.2
	sun.directional_shadow_max_distance=39.

# Gather only nearby trunks. Distant crowns keep their silhouettes
# and the same shadow remains on the ground throughout the orbit.
func cache_trunks():
	for node in wood.find_children("*","MeshInstance3D",true,false):
		if node.material_override!=wood.back_bark:continue
		var p=node.global_position
		if p.x<6. or p.x>97. or absf(p.z-5.)>5.4:continue
		if node.get_aabb().size.y<2.:continue
		foreground.append([node,Vector2(p.x,p.z),.81 if node.name=="BarkAndRoots" else .62])

func clear_sight(cam,p):
	var eye=Vector2(cam.global_position.x,cam.global_position.z)
	var focus=Vector2(p.x,p.z)
	var playing=cam==wood.opening.gameplay_camera
	for item in foreground:
		var base:Vector2=item[1]
		var obstruction=0.
		if playing and base.distance_squared_to(focus)<16.:
			var nearest=Geometry2D.get_closest_point_to_segment(base,eye,focus)
			var gap=base.distance_to(nearest)
			var edge=base.distance_to(focus)-base.distance_to(eye)
			obstruction=(1.-smoothstep(item[2],item[2]+.53,gap))*smoothstep(-1.9,-.31,edge)
		item[0].transparency=obstruction

func release_view():
	if is_instance_valid(prior_camera):prior_camera.environment=prior_env
	prior_camera=null

func advance(delta):
	elapsed+=delta
	for mat in winds:mat.set_shader_parameter("phase",elapsed*TAU/6.)
	var p=wood.opening.runner.global_position
	var wind: Vector3=wood.opening.runner.velocity.slide(Vector3.UP)
	var force := smoothstep(.48,5.8,wind.length())
	var pass_by := Vector4(p.x,p.y,p.z,force)
	for mat in underfoot:
		mat.set_shader_parameter("heel",pass_by)
	if pitch:
		if pitch.low_grass:
			pitch.low_grass.set_shader_parameter("heel",pass_by)
		pitch.show_practice(wood.opening.trail.kickabout)
		pitch.advance_nets(delta, p, wood.opening.runner.velocity)
	# The opening owns the ball's position and roll. Keep its centre above
	# the turf as it travels, including after the player leaves the pitch.
	if is_instance_valid(pitch.ball):
		var ball: Node3D = pitch.ball
		var grade := height(ball.global_position.x, ball.global_position.z)
		ball.global_position.y = grade + preload("res://features/act_opening/ball_motion.gd").RADIUS + 0.005
	var cam=get_viewport().get_camera_3d()
	if not cam:return
	clear_sight(cam,p)
	if wood.active:
		release_view()
	elif p.x<100.:
		if prior_camera!=cam:
			release_view()
			prior_camera=cam
			prior_env=cam.environment
		cam.environment=wood.forest_env
		if not wood.grove_ready:wood.set_grove_light(0.,0)
		wood.margins.transition(wood,60.)
		wood.t+=delta
		wood.foliage.select(cam)
		wood.wake=wood.wake.lerp(p,.119)
		wood.branch_lag=wood.branch_lag.lerp(wood.wake,.094)
		var rig=wood.opening.adaptive_actor.rig
		var at=[]
		for bone in ["hand_l","hand_r","foot_l","foot_r"]:
			at.append(rig.global_transform*rig.get_bone_global_pose(rig.find_bone(bone)).origin)
		var soles=[]
		for foot in ["foot_l","foot_r"]:
			var shoe=rig.global_transform*rig.get_bone_global_pose(rig.find_bone(foot))
			shoe.origin-=wood.opening.runner.global_basis.z*.044
			shoe.origin.y-=.074
			soles.append(shoe)
		wood.contact_update(wood.t,{"soles":soles},wood.opening.runner)
		for mat in wood.winds:
			mat.set_shader_parameter("phase",wood.t*TAU/6.)
			mat.set_shader_parameter("body_pos",p)
			mat.set_shader_parameter("wake_pos",wood.wake)
			mat.set_shader_parameter("branch_lag",wood.branch_lag)
			mat.set_shader_parameter("hand_a",at[0])
			mat.set_shader_parameter("hand_b",at[1])
			mat.set_shader_parameter("shoe_a",at[2])
			mat.set_shader_parameter("shoe_b",at[3])
			mat.set_shader_parameter("age",99.)
	else:release_view()
	if p.x<96.:
		var rig=wood.opening.adaptive_actor.rig
		for stem in ["l","r"]:
			var foot=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("foot_"+stem)).origin
			soil.set_shader_parameter("left_foot" if stem=="l" else "right_foot",Vector2(foot.x-115.,foot.z+2.) if foot.y<.32 else Vector2(200.,200.))

# Wear follows the closest arm of the loop, with a second softer seam
# where the narrow footpath leaves the kept surface.
func distance(x:float,z:float)->float:
	return path_distance(x,z)

static func path_distance(x:float,z:float)->float:
	var a=Vector2(maxf(3.-x,0.),z-5.).length()
	var b=Vector2(x-3.,maxf(0.,maxf(-z,z-5.))).length()
	var c=Vector2(minf(absf(x-9.),absf(x-78.)),maxf(0.,maxf(z-5.,-36.-z))).length()
	var d=Vector2(maxf(0.,maxf(9.-x,x-78.)),z+36.).length()
	return minf(minf(a,b),minf(c,d))

# Match the survey's garden cut at whole-metre samples, including its
# rounded far corner beside the fence. Either diagonal can be used by
# the ground mesh. Follow the higher of the two triangulations.
func garden_sample(x:float,z:float)->float:
	var offset=Vector2(maxf(absf(x)-6.,0.),maxf(0.,maxf(z-10.,-z-9.)))
	return -.45*(1.-smoothstep(0.,3.,offset.length()))

func height(x:float,z:float)->float:
	var h:float
	if x<10. and z>=-13. and z<14.:
		var a=floorf(x)
		var b=floorf(z)
		var u=x-a
		var v=z-b
		var base=garden_sample(a,b)
		var right=garden_sample(a+1.,b)
		var far_corner=garden_sample(a,b+1.)
		var twist=garden_sample(a+1.,b+1.)+base-right-far_corner
		h=base+u*(right-base)+v*(far_corner-base)
		h+=maxf(minf(u,v)*twist,maxf(0.,u+v-1.)*twist)
	else:
		h=terrain.get_height(Vector3(x,0,z))
		if not is_finite(h):h=0.
	var edge=distance(x,z)
	var hump=exp(-pow((edge-1.12)*3.4,2.))
	var bank=smoothstep(.87,1.59,edge)*smoothstep(5.5,7.3,z)
	var n=noise.get_noise_2d(x*.69,z*.69)
	return h+.009+hump*(.018+.012*n)+bank*(.063+.049*n+.026*sin(x*1.74))

func earth():
	var plane=PlaneMesh.new()
	plane.size=Vector2(86,56)
	plane.subdivide_width=515
	plane.subdivide_depth=335
	var arr=plane.get_mesh_arrays()
	var vs=arr[Mesh.ARRAY_VERTEX]
	var info=PackedVector2Array()
	info.resize(vs.size())
	for i in vs.size():
		if i % 384 == 0 and wood.batch_due():await wood.next_batch
		# Extend the apron only at the garden end. Keep the grid under
		# the pitch and the woodland join on its original survey marks.
		var x=vs[i].x+44.
		if x<1.6:x-=3.6*(1.-smoothstep(1.,1.6,x))
		var z=vs[i].z-13.
		var y=height(x,z)
		var n=noise.get_noise_2d(x*1.2,z*1.2)
		var d=distance(x,z)
		# Slip below the original terrain away from the playable margins.
		var edge=minf(minf(x+2.6,z+41.),minf(87.-x,15.-z))
		y-=.22*(1.-smoothstep(.0,1.38,edge+n*.36))
		# Cover the base terrain brush to the sides of the porch.
		# A little extra clearance along the garden fence keeps the
		# coarser ground triangles from cutting across the path.
		y+=.015*(1.-smoothstep(8.1,9.5,x))*smoothstep(-13.,-9.,z)*(1.-smoothstep(-1.,1.,z))
		y-=.09*smoothstep(84.4+n*.28,85.9,x)*(1.-smoothstep(1.1,2.76,d))
		var wear=lerpf(.574,.72,smoothstep(76.,85.,x))
		info[i]=Vector2(maxf(.0,d*wear+.105*n+.036*sin(2.21*x+.73*z)),.014)
		vs[i]=Vector3(x-115.,y,z+2.)
	arr[Mesh.ARRAY_VERTEX]=vs
	arr[Mesh.ARRAY_TEX_UV2]=info
	var ground=MeshInstance3D.new()
	ground.name="ParkLoop"
	ground.mesh=ArrayMesh.new()
	if wood.batch_due():await wood.next_batch
	ground.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	ground.position=wood.BASE_PT
	soil=wood.soil.duplicate()
	wood.pads.append(soil)
	ground.material_override=soil
	add_child(ground)

func at(x,z):
	return Vector3(x,height(x,z),z)

func pose(point,size):
	return Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*size),point)

# The path is seen from a low, trailing camera. Keep the nearest verge
# below the lens, including the two bends by the entrance and the cherry.
# The taller growth remains behind this strip and around the field.
func verge_weight(p:Vector3)->float:
	var along:=smoothstep(5.5,8.,p.x)*(1.-smoothstep(72.5,77.,p.x))
	var across:=smoothstep(2.2,3.5,p.z)*(1.-smoothstep(9.2,11.1,p.z))
	return along*across

func low_verge(placement:Transform3D)->Transform3D:
	var p:=placement.origin
	var amount:=verge_weight(p)
	if amount<=0.:return placement
	var crown:=.31+.10*(.5+.5*sin(p.x*1.71+p.z*2.3))
	var height_bound:=maxf(.001,placement.basis.y.length()*1.12)
	placement.basis.y*=lerpf(1.,minf(1.,crown/height_bound),amount)
	return placement

func verges():
	var flowers=[]
	var grass=[[],[],[],[]]
	# Keep the field side low. Leave a worn gap in front of the ball.
	for side in [-1.,1.]:
		for i in 275:
			if wood.batch_due():await wood.next_batch
			var x=rng.randf_range(6.7,97.)
			var inside=side<0. and x<74.
			var r=rng.randf_range(.89,1.86 if inside else 2.7)
			var z=5.+r*side
			if distance(x,z)<.84 or (inside and absf(x-42.)<1.29):continue
			var rich=.5+.31*sin(x*.82+side)+.19*sin(x*2.03)
			for k in rng.randi_range(3,10):
				var u=x+rng.randfn(0.,.33)
				var v=z+rng.randfn(0.,.19)
				var gap=distance(u,v)
				if gap<.71:continue
				var point=at(u,v)
				if u>81.:point.y=maxf(point.y,wood.soil_y(point))
				var scale_=rng.randf_range(.36,.94)*smoothstep(.56,1.48,gap)
				grass[k%4].append(pose(point-Vector3.UP*.016,scale_*(.51 if inside else .87)))
				if k<3 and gap>.92 and point.distance_to(Vector3(69.,0.,7.8))>1.65:
					var plant=low_verge(pose(point-Vector3.UP*.028,(.51+rich*.69)*scale_*(.62 if inside else 1.)))
					if k==0 or inside or gap<1.42:wood.fern_sets[i%3].append(plant)
					else:wood.shrub_sets[i%3].append(plant)
			if rich<.31 or r>1.72:continue
			var clover=[]
			for j in 6:
				var point=at(x+rng.randfn(0.,.24),z+rng.randfn(0.,.16))
				if distance(point.x,point.z)<.74:continue
				if point.x>81.:point.y=maxf(point.y,wood.soil_y(point))
				wood.add_trail_clover(clover,point,rng.randf_range(.083,.211),j*2.4+x,rng)
				if j%2==0:
					var kind=0 if inside or i%4 else (1 if x<77. else 2)
					flowers.append([point-Vector3.UP*.01,rng.randf_range(.69,1.19),kind,rng.randf()*TAU])
			if not clover.is_empty():await wood.clover_bed(clover)
	# Cut the grass short directly under the fence and at the goal posts.
	for i in 1520:
		if i % 128 == 0 and wood.batch_due():await wood.next_batch
		var x=rng.randf_range(11.,73.)
		var z=3.+rng.randfn(0.,.24)
		var size=.25+.17*sin(x*2.21)+.084*sin(x*5.2)
		grass[i%4].append(pose(at(x,z)-Vector3.UP*.011,rng.randf_range(.14,.24)+size*.65))
	for i in 76:
		var x=rng.randf_range(11.,73.)
		if absf(x-42.)<1.3:continue
		flowers.append([at(x,3.2+rng.randf_range(.0,.37)),rng.randf_range(.61,1.11),0,i*2.4])
	if wood.batch_due():await wood.next_batch
	entry_bank(flowers)
	await perimeter_verge(grass,flowers)
	var blade=wood.live_material(true)
	for j in 4:wood.foliage_batch(wood.grass_models[j],grass[j],blade)
	if wood.batch_due():await wood.next_batch
	load(wood.dir+"blooms.gd").new().build(wood,flowers)
	# Sloping groups at the back of the borders and beyond both goals.
	for i in 350:
		if i % 16 == 0 and wood.batch_due():await wood.next_batch
		var x=rng.randf_range(8.,91.)
		var z=rng.randf_range(7.3,14.5)
		if i%4==0:
			x=(13. if i%8==0 else 71.)+rng.randf_range(-.91,.91)
			z=rng.randf_range(-33.,1.3)
		for j in 4:
			var point=at(x+rng.randfn(0.,.43),z+rng.randfn(0.,.64))
			if point.distance_to(Vector3(69.,0.,7.8))<1.52:continue
			var size=rng.randf_range(.64,1.56)*smoothstep(1.82,3.76,distance(point.x,point.z))
			if z<2.:size*=.58
			if size>.22:wood.shrub_sets[i%3].append(low_verge(pose(point-Vector3.UP*.054,size)))


	# A loose bank behind the last post. The loop still has a clear
	# turning radius, with the lower plants nearest the open pitch.
	var bank_rng=RandomNumberGenerator.new()
	bank_rng.seed=428
	for i in 134:
		var x=bank_rng.randf_range(74.,92.)
		var z=bank_rng.randf_range(-6.,3.6)
		if distance(x,z)<1.27:continue
		if x<77. and z<1.51:continue
		var size=bank_rng.randf_range(.47,1.27)*smoothstep(.71,2.42,distance(x,z))
		var rot=Basis(Vector3.UP,i*2.4)
		for k in 3:
			var point=at(x+bank_rng.randfn(0.,.24),z+bank_rng.randfn(0.,.28))
			if distance(point.x,point.z)<1.15:continue
			var tr=Transform3D(rot.scaled(Vector3.ONE*size),point-Vector3.UP*.057)
			if k==0:wood.shrub_sets[i%3].append(tr)
			else:wood.fern_sets[k].append(tr)

# Overlapping low colonies join the entry verge behind the first tree.
# Their roots stay outside the footpath and the camera's clear approach.
func entry_bank(flowers:Array)->void:
	var bank_rng:=RandomNumberGenerator.new()
	bank_rng.seed=82721
	for pocket:Vector4 in [Vector4(8.75,8.83,1.03,.49),Vector4(10.42,9.08,1.12,.55),
			Vector4(12.12,9.13,1.08,.52),Vector4(14.58,9.44,1.42,.55)]:
		for i in 16:
			var theta:=i*2.39996+bank_rng.randf_range(-.13,.13)
			var radius:=sqrt((float(i)+.5)/16.)
			var x:=pocket.x+cos(theta)*pocket.z*radius
			var z:=pocket.y+sin(theta)*pocket.w*radius
			var point:Vector3=at(x,z)-Vector3.UP*.027
			if Vector2(x-13.4,z-8.82).length()<1.05:continue
			var size:=bank_rng.randf_range(.37,.65)*(1.-.17*radius)
			var tr:=Transform3D(Basis(Vector3.UP,bank_rng.randf()*TAU).scaled(Vector3.ONE*size),point)
			if i%3==0:wood.fern_sets[i%3].append(low_verge(tr))
			else:wood.shrub_sets[i%3].append(low_verge(tr))
			if i%11==0:
				flowers.append([point+Vector3.UP*.02,bank_rng.randf_range(.64,.86),0,theta])

# Separated drifts leave the turn into the playing-field circuit open.
func perimeter_verge(grass,flowers):
	var saved=rng.state
	rng.seed=31579
	for stretch in [
		[Vector2(1.63,2.54),Vector2(1.63,5.64),23],
		[Vector2(4.36,2.65),Vector2(4.36,3.83),11],
		[Vector2(2.21,6.3),Vector2(7.67,6.3),32],
		[Vector2(4.45,3.74),Vector2(7.54,3.74),19],
		[Vector2(7.64,3.63),Vector2(7.64,-35.2),135],
		[Vector2(10.46,2.48),Vector2(10.46,-34.45),95],
		[Vector2(9.,-37.4),Vector2(77.8,-37.4),235],
		[Vector2(10.7,-34.63),Vector2(76.4,-34.63),145],
		[Vector2(79.5,-35.6),Vector2(79.5,2.34),136],
		[Vector2(76.43,-34.42),Vector2(76.43,1.4),77]]:
		for i in stretch[2]:
			if i % 32 == 0 and wood.batch_due():await wood.next_batch
			var uv:Vector2=stretch[0].lerp(stretch[1],rng.randf())
			var rich=.54+.28*sin(uv.x*1.12+uv.y*1.24)+.18*cos(uv.x*.66-uv.y*.74)
			if rich<.29 and uv.x>6.:continue
			for j in 5:
				var x=uv.x+rng.randfn(0.,.22)
				var z=uv.y+rng.randfn(0.,.22)
				var gap=distance(x,z)
				if gap<.85:continue
				var pt=at(x,z)
				var scale_=rng.randf_range(.44,.98)*smoothstep(.64,1.56,gap)
				grass[j%4].append(pose(pt-Vector3.UP*.021,scale_*.79))
				if j==0 and gap>1.13:
					wood.fern_sets[i%3].append(low_verge(pose(pt-Vector3.UP*.036,scale_*(.54+rich))))
				if j==1 and (rich>.49 or x<6.):
					flowers.append([pt-Vector3.UP*.006,rng.randf_range(.57,1.02),0,i*2.4])
	rng.state=saved

# Shallow scuffs, grit and drifts of fallen petals at the tree.
func scatter():
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5800:
		if i % 32 == 0 and wood.batch_due():await wood.next_batch
		var pink=i>=4200
		var x=rng.randf_range(6.1,95.) if not pink else rng.randfn(68.15,2.82)
		var z=5.+rng.randfn(0.,.25) + (-1. if i%2 else 1.)*rng.randf_range(.36,1.23)
		if pink:z=rng.randfn(6.54,1.39)
		if x<6. or z<3.16:continue
		var p=at(x,z)
		if x>81.:p.y=maxf(p.y,wood.soil_y(p))
		var r=rng.randf_range(.014,.036) if pink else rng.randf_range(.005,.024)
		var col=Color("#df8e9b").lerp(Color("#ffdfd7"),rng.randf()) if pink else Color("#995936").lerp(Color("#deb482"),rng.randf())
		var a=rng.randf()*TAU
		if pink:p.y+=.007
		var long=Vector3(cos(a),0.,sin(a))*r
		var wide=long.cross(Vector3.UP)*rng.randf_range(.4,.86)
		var peak=p+Vector3.UP*(.005 if pink else r*.51)
		for j in 7:
			for k in [-1,j+1,j]:
				var angle=k*TAU/7.
				var lip=long*cos(angle)+wide*sin(angle)*(1.+cos(angle)*.32)
				st.set_color(col.darkened(.19 if k>=0 else 0.).srgb_to_linear())
				st.set_normal((Vector3.UP+lip/r*.48).normalized())
				st.add_vertex(peak if k<0 else p+lip+Vector3.UP*(.009+.004*cos(angle*2.) if pink else -.002))
	var flecks=MeshInstance3D.new()
	flecks.mesh=st.commit()
	var mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.roughness=.89
	flecks.material_override=mat
	flecks.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flecks)

func trees(stems):
	var state=wood.rng.state
	wood.rng.seed=7551
	for i in stems.instance_count:
		var tr=stems.get_instance_transform(i)
		var p=tr.origin-Vector3.UP*tr.basis.y.length()*.5
		if p.z< -69. or p.z>42. or p.x< -28. or not outer_tree(p) or wood.margins.contains_tree(p-wood.BASE_PT) or wood.reach.sheltered(p):continue
		var h=wood.rng.randf_range(5.05,10.8)
		var w=tr.basis.x.length()*1.58
		wood.woodland_tree(p,h,w,32.,i,i*2.4)
		wood.crown(p,h,w,32.,i)
	# A stepped band of crowns leaves the goal visible against blue-green shade.
	for i in 50:
		var x=4.+float(i%25)*3.26+wood.rng.randf_range(-1.,1.)
		var z=-40.8-6.*float(i/25)+wood.rng.randf_range(-1.3,1.3)
		var p=at(x,z)
		var h=(5.4 if i<25 else 10.4)+sin(x*.17)*1.46+wood.rng.randf_range(-1.4,1.6)
		wood.woodland_tree(p,h,1.29,32.,9000+i,x)
		wood.crown(p,h,1.29,32.,9000+i)
	# Break the long southern verge with intermittent trees and open sky.
	for row in [[13.4,8.82,6.1],[19.,10.,4.8],[25.8,10.35,5.3],[33.,12.1,6.9],[46.,13.32,6.7],[54.5,14.68,5.34],[58.,15.21,7.4],[74.,9.82,6.],[81.95,8.27,6.6],[87.3,1.73,6.4]]:
		var p=at(row[0],row[1])
		var id=8000+int(row[0])
		wood.woodland_tree(p,row[2],1.22,14.,id,id*.7)
		wood.crown(p,row[2],1.22,14.,id)
	wood.rng.state=state
	preload("res://features/hollow/art/foothills.gd").new().shelter(self,wood)

func outer_tree(p):
	# Remove the simple survey silhouettes behind the detailed crowns.
	return p.x> -65. and p.x<107. and p.z> -116. and p.z<65.

func borders(plan):
	var state=plan._rng.state
	plan._rng.seed=19013
	for row in [[13.4,8.8,1.24],[25.8,10.35,1.12],[46.,13.32,1.28],[54.5,14.68,1.11],[82.,8.28,1.2],[87.3,1.73,1.13],[94.4,8.52,1.2]]:
		plan._arch(wood,at(row[0],row[1]),Vector3.FORWARD if row[1]>5. else Vector3.BACK,row[2])
	for i in 62:
		var x=rng.randf_range(9.,97.)
		var z=rng.randf_range(7.,10.6)
		if i%3==0 and x>81.:z=10.-z
		if absf(x-69.)<1.4:continue
		var point: Vector3=at(x,z)-Vector3.UP*.063
		var size:=rng.randf_range(.51,1.13)
		# Leave the cherry's stone and fern bank to its own planting.
		if x>=60. and x<=69. and z>=7.:continue
		# Flowering canes have their own spray meshes, independent of the
		# shrub batches. Keep the tall sprays out of the trail's lens band.
		var short:=.24+.09*(.5+.5*sin(x*1.27+z*.83))
		size=lerpf(size,minf(size,short),verge_weight(point))
		plan._thicket(wood,point,size)
	plan._rng.state=state
