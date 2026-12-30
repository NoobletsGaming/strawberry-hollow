extends Node3D
# Local woodland art layer. The opening keeps ownership of Chibi, cameras,
# the survey collision, climb and story. No capture driver runs in Act I.
var opening
var nursery := preload("res://features/hollow/woodland/nursery.gd").new()
var _berry_patch := 0
var park
var terraces
var canopy_plan
var reach
var margins
var guide
var original_shape
var original_transform
var log_body
var bank_collider
func bank_height(p):
	return terraces.height(p)
func trail_bend(u):
	return .58*smoothstep(1.5,4.4,-u)*(1.-smoothstep(5.,9.,-u))-.67*maxf(0.,u-.92)*smoothstep(.75,1.66,u)-.29*smoothstep(2.,3.7,u)+.46*smoothstep(4.,6.5,u)
var forest_env
var active=false
var previous={}
var wake
var branch_lag
var hit=Vector3.ZERO
var stamp=-99.
var t=0.
var climbed=false
var travel=1.
var brush_materials=[]
var previous_camera
var prior_env
var travel_cloth := []

# Preserve the actor's own materials for every other scene. Only the local
# warm key needs a cooler fill on the textured mint and chestnut surfaces.
func dress_for_light(enabled: bool) -> void:
	for row in travel_cloth:
		var mesh=row[0]
		if is_instance_valid(mesh) and mesh.get_surface_override_material(row[1])==row[3]:
			mesh.set_surface_override_material(row[1],row[2])
	travel_cloth.clear()
	if not enabled:return
	for mesh in opening.runner.find_children("*","MeshInstance3D",true,false):
		if not mesh.mesh:continue
		for i in mesh.mesh.get_surface_count():
			var source=mesh.get_active_material(i)
			if not source is StandardMaterial3D:continue
			var mint=source.resource_name.begins_with("Hoodie | quiet mint")
			var chestnut=source.resource_name=="Hero Chestnut" and not str(mesh.name).begins_with("Brow")
			if not mint and not chestnut:continue
			var local=source.duplicate()
			travel_cloth.append([mesh,i,mesh.get_surface_override_material(i),local,source.albedo_color,mint])
			mesh.set_surface_override_material(i,local)

func colour_travel_cloth(distance: float) -> void:
	var blend=1.-smoothstep(8.,26.,distance)
	for row in travel_cloth:
		var local=row[3]
		var mint=row[5]
		var pigment=Color(.78,.988,.975) if mint else Color(.994,.974,.99)
		local.albedo_color=row[4]*Color.WHITE.lerp(pigment,blend)
		local.rim_enabled=true
		local.rim=blend*(.139 if mint else .217)
		local.rim_tint=.57
var prior_offset := Vector2.ZERO
var shoulder_view := Vector2.ZERO
var climb_view := Vector2.ZERO

# Frame the grip alongside Chibi while looking into the crossing. Camera
# offsets leave the spring arm, yaw, input and story target alone.
func frame_crossing(p: Vector3, delta: float) -> void:
	if cam==opening.gameplay_camera:
		var to_log: Vector3 = opening.trail.SADDLE-p
		to_log.y=0.
		var facing: Vector3 = -cam.global_basis.z.slide(Vector3.UP).normalized()
		var angle := smoothstep(.46,.89,facing.dot(to_log.normalized()))
		var weight := angle*(1.-smoothstep(2.65,7.7,to_log.length()))
		# Follow the bend for the return approach as well as the straight lane.
		var lateral := minf(absf(to_log.dot(across)),absf(trail_clearance(p)))
		weight *= 1.-smoothstep(.85,1.77,lateral)
		var target := Vector2(.68,.185)*weight
		shoulder_view=shoulder_view.lerp(target,1.-exp(-5.8*delta))
		cam.h_offset=prior_offset.x+shoulder_view.x
		cam.v_offset=prior_offset.y+shoulder_view.y
	elif opening.trail.climbing and cam==opening.sequence_camera:
		if not climbed:
			climb_view=shoulder_view
			shoulder_view=Vector2.ZERO
		var fade := 1.-smoothstep(0.,.45,opening.trail.climb_time)
		cam.h_offset=prior_offset.x+climb_view.x*fade
		cam.v_offset=prior_offset.y+climb_view.y*fade

var approach_camera=Transform3D.IDENTITY
var touched_down=false
var last_play_camera=Transform3D.IDENTITY
var approach_fov=59.
var previous_sequence_fov=62.
const dir = "res://levels/act_i/sunlit_hollow/"
var scene
var cam
# The moss cap uses this same local coordinate system and surveyed placement.
func ledge_mesh() -> ArrayMesh:
	var file := FileAccess.open(dir+"moss/ledge.meshbin",FileAccess.READ)
	var count := file.get_32()
	var faces := file.get_32()
	var positions := file.get_buffer(count*12).to_vector3_array()
	var normals := file.get_buffer(count*12).to_vector3_array()
	var uv := file.get_buffer(count*8).to_vector2_array()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		st.set_normal(normals[i])
		st.set_uv(uv[i])
		st.add_vertex(positions[i])
	for index in file.get_buffer(faces*12).to_int32_array():
		st.add_index(index)
	st.generate_tangents()
	return st.commit()

# The opening owns this signal. No global frame callbacks can outlive the
# scene, and suspending the opening also suspends scene-tree construction.
signal next_batch
var building := false

# A single deadline serves the entire chain of builders. The owner still
# emits one signal per visible process frame. Restart the slice before
# resuming the suspended builder, including after a pause or replay.
var _slice_end_usec := 0
const MAX_SLICE_USEC := 24000

func _begin_slice() -> void:
	var rate := Engine.max_fps if Engine.max_fps > 0 else 60
	var budget := clampi(roundi(320000.0/rate),1600,MAX_SLICE_USEC)
	_slice_end_usec = Time.get_ticks_usec()+budget

func batch_due() -> bool:
	return building and Time.get_ticks_usec() >= _slice_end_usec

func mount(host, preview := false, gradual := false):
	# Own both nodes before the first yield, even on an early Atlas exit.
	add_child(foliage)
	add_child(daisies)
	building = gradual
	if gradual:
		hide()
		process_mode = Node.PROCESS_MODE_DISABLED
		next_batch.connect(_begin_slice)
		await next_batch
		await _prepare_textures()
	opening=host
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	scene=self
	cam=opening.gameplay_camera
	forest_env=opening.get_node("Environment").environment.duplicate()
	var sun=opening.get_node("Sun").duplicate()
	add_child(sun)
	var trunk=Node3D.new()
	add_child(trunk)
	log_body=opening.get_node("Survey/Log/Trunk")
	original_transform=log_body.global_transform
	original_shape=log_body.get_node("Collision").shape
	terraces=load(dir+"banks.gd").new()
	terraces.setup(self)
	canopy_plan=load(dir+"canopy.gd").new()
	margins=load(dir+"margins.gd").new()
	reach=load(dir+"reach.gd").new()
	reach.setup(self)
	park=load(dir+"park.gd").new()
	park.name="Touchline"
	add_child(park)
	park.wood=self
	park.terrain=opening.get_node("Terrain").data
	margins.setup(self)
	var trail=opening.trail
	trunk.global_basis=Basis(Vector3.UP,trail.SKEW)*original_transform.basis
	trunk.global_position=trail.SADDLE+trunk.global_basis.z*.62+Vector3.UP*.1
	if building:await next_batch
	var saddle := MeshInstance3D.new()
	trunk.add_child(saddle)
	log_trim(saddle)
	if building:await next_batch
	var rock := ledge_mesh()
	rock.surface_set_material(0,stone_coat())
	if building:await next_batch
	prepare_leaf_lods()
	seed(44)
	for side in [-1,1]:
		for i in 9:
			place_plant(trunk,2,randf_range(-4,4),-0.13,side*randf_range(2.85,4.7),randf()*6,Vector3.ONE*randf_range(0.55,1.18))
		for i in 16:
			place_plant(trunk,1,randf_range(-4.4,3),-0.06,side*randf_range(0.97,2.5),randf()*6,Vector3.ONE*randf_range(0.64,1.42))
		for i in 9:
			place_stone(trunk,rock,randf_range(-4,2),-0.17,side*randf_range(1.05,2.65),randf()*6,Vector3.ONE*randf_range(0.38,1.28))
	if building:await next_batch
	await woodland(trunk)
	if building:await next_batch
	await plant()
	if building:await next_batch
	await floor_detail()
	if building:await next_batch
	await spring_garden()
	if building:await next_batch
	await botany(rock)
	fern_origin=local_pt(.642,-.351,-.022)
	if building:await next_batch
	stage_fern()
	if building:await next_batch
	stage_bush()
	spring_mesh(caps,false)
	if building:await next_batch
	await reach.floor_mesh()
	if building:await next_batch
	await reach.undergrowth()
	if building:await next_batch
	await park.plant(self)
	if building:await next_batch
	await plant_edges()
	_clover_field.finish(foliage)
	if building:await next_batch
	await weather(opening.adaptive_actor.rig)
	animate_air(0.)
	if building:await next_batch
	golden()
	change_mode(1)
	if building:await next_batch
	await setup_tracks()
	wake=opening.runner.global_position
	branch_lag=wake
	if building:await next_batch
	terraces.build(self)
	if building:await next_batch
	canopy_plan.build(self)
	if building:await next_batch
	park.cache_trunks()
	if building:await next_batch
	reach.details()
	if building:await next_batch
	load(dir+"heartwood/reveal.gd").new().build(self)
	if building:await next_batch
	load(dir+"art_direction/Botany/glade.gd").new().build(self)
	if building:await next_batch
	preload("res://features/hollow/art/planting_distance.gd").woodland(self)
	preload("res://features/hollow/woodland/sprig_distance.gd").new().plant(self)
	for sm in winds:
		if sm.shader.code.contains("brush_strength"):brush_materials.append(sm)
	if not gradual:
		set_backdrop(true, not preview)
	if preview:
		# Keep the survey log, sun and camera untouched until the walk.
		process_mode=Node.PROCESS_MODE_DISABLED
		get_node("Sun").hide()
		set_contacts(false)
	else:
		set_active(true)
	if gradual:
		next_batch.disconnect(_begin_slice)
	building = false

var backdrop=false
var guiding=false
var guide_ready=false
func set_backdrop(enabled, on_trail := true):
	var show_visitor: bool = enabled and on_trail
	if guiding != show_visitor:
		if not guide_ready:
			guide=load(dir+"guide.gd").new()
			guide.setup(opening.trail.butterfly)
			guide_ready=true
		if show_visitor:
			wake=opening.runner.global_position
			branch_lag=wake
		guiding=show_visitor
		guide.show_guide(guiding)
		park.show_park(guiding)
	if backdrop==enabled:return
	backdrop=enabled
	visible=enabled
	margins.swap(self,enabled)
	park.pitch.ball.visible=enabled
	get_node("Sun").visible=active and enabled

func restore_camera():
	if is_instance_valid(previous_camera):
		previous_camera.environment=prior_env
		previous_camera.h_offset=prior_offset.x
		previous_camera.v_offset=prior_offset.y
	previous_camera=null

func set_contacts(enabled):
	for hit_shape in reach.trunks:hit_shape.set_deferred("disabled",not enabled)
	reach.ground_shape.set_deferred("disabled",not enabled)
	bank_collider.set_deferred("disabled",not enabled)

func set_active(enabled):
	if active==enabled:return
	active=enabled
	park.release_view()
	dress_for_light(enabled)
	get_node("Sun").visible=active
	set_contacts(active)
	if enabled:
		last_play_camera=Transform3D.IDENTITY
		shoulder_view=Vector2.ZERO
		var proxy=CylinderShape3D.new()
		proxy.radius=.28
		proxy.height=4.54
		log_body.global_basis=Basis(Vector3.UP,opening.trail.SKEW)*original_transform.basis
		log_body.global_position=opening.trail.SADDLE+Vector3.UP*.28+log_body.global_basis.z*.1
		log_body.get_node("Collision").shape=proxy
	else:
		log_body.global_transform=original_transform
		log_body.get_node("Collision").shape=original_shape
	process_mode=Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
	margins.current=-1.
	if active:
		for path in ["Sun"]:
			var node=opening.get_node(path)
			previous[node]=node.visible
			node.hide()
	else:
		if climbed:opening.sequence_camera.fov=previous_sequence_fov
		restore_camera()
		for node in previous:node.visible=previous[node]
		previous.clear()
		climbed=false

func step(delta):
	if not active:return
	cam=get_viewport().get_camera_3d()
	if not cam:return
	if cam!=previous_camera:
		restore_camera()
		prior_env=cam.environment
		prior_offset=Vector2(cam.h_offset,cam.v_offset)
		previous_camera=cam
		cam.environment=forest_env
	var rig=opening.adaptive_actor.rig
	var actor=opening.runner
	t+=delta
	var p=actor.global_position
	frame_crossing(p,delta)
	reach.dew.step(t,p,opening.trail._gesture==&"dew")
	var feet=[]
	for suffix in ["l","r"]:
		var f=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("foot_"+suffix)).origin+forward*.043
		feet.append(f)
		soil.set_shader_parameter("left_foot" if suffix=="l" else "right_foot",Vector2(f.x-115,f.z+2) if p.y<.2 else Vector2(100,100))

	if opening.trail.climbing:
		if not climbed:
			touched_down=false
			travel=opening.trail._travel
			approach_camera=last_play_camera if last_play_camera!=Transform3D.IDENTITY else opening.gameplay_camera.global_transform
			approach_fov=opening.gameplay_camera.fov
			previous_sequence_fov=cam.fov
		var u=clampf(opening.trail.climb_time/opening.trail.CLIMB_SECONDS,0.,1.)
		var lift=smoothstep(.02,.48,u)*(1.-smoothstep(.67,1.,u))
		var direction=forward.rotated(Vector3.UP,opening.trail.SKEW)*travel
		var focus=p+Vector3.UP*(.67-.19*lift)
		var exit_dir=Vector3(.53,0,-.848) if travel>0 else -forward
		var angle=.08+.71*sin(PI*u)
		var boom=(-direction*cos(angle)+direction.cross(Vector3.UP)*sin(angle))
		boom=boom.slerp(-exit_dir,smoothstep(.63,1.,u))
		cam.global_position=focus+(2.66+.14*lift)*boom+Vector3.UP*(.76+.48*lift)
		cam.look_at(focus+direction*.15)
		var enter=smoothstep(.0,.24,u)
		var exit=smoothstep(.66,1.,u)
		var end_view=approach_camera
		var end_basis=Basis.looking_at(exit_dir)
		var elevation=approach_camera.basis.get_euler().x
		end_view.basis=end_basis*Basis(Vector3.RIGHT,elevation)
		# End on the actual gameplay pivot, including the authored
		# shoulder height. A different pivot produces a one-frame hop.
		var player=opening.adaptive_actor.player
		end_view.origin=p+player.camera_target_offset+end_view.basis.z*player.camera_arm.spring_length
		cam.global_transform=approach_camera.interpolate_with(cam.global_transform,enter).interpolate_with(end_view,exit)
		cam.fov=lerpf(approach_fov,51.,enter*(1.-exit))
	elif cam==opening.gameplay_camera:
		last_play_camera=cam.global_transform
	if climbed and not opening.trail.climbing and p.y<.23:
		opening.sequence_camera.fov=previous_sequence_fov
		var facing=Vector3(.53,0,-.848).normalized() if travel>0 else -forward
		opening.adaptive_actor.player.orient_camera_to(Transform3D(Basis.looking_at(facing),p))
		climbed=false
	# React on touchdown, before controls and camera are handed back.
	if not touched_down and opening.trail.climbing and opening.trail.climb_time>1.18 and p.y<.085:
		touched_down=true
		hit=p
		stamp=t
		landing_at=t
		center_hit=p
		release_pollen()
	if opening.trail.climbing:climbed=true
	var hands=[]
	for side in ["hand_l","hand_r"]: hands.append(rig.global_transform*rig.get_bone_global_pose(rig.find_bone(side)).origin)
	for sm in winds:
		sm.set_shader_parameter("body_pos",p)
		sm.set_shader_parameter("wake_pos",wake)
		if sm in brush_materials:
			sm.set_shader_parameter("branch_lag",branch_lag)
		sm.set_shader_parameter("hand_a",hands[0])
		sm.set_shader_parameter("hand_b",hands[1])
		sm.set_shader_parameter("impact",hit)
		sm.set_shader_parameter("age",t-stamp)
		sm.set_shader_parameter("shoe_a",feet[0])
		sm.set_shader_parameter("shoe_b",feet[1])
	branch_lag=branch_lag.lerp(wake,.094)
	wake=wake.lerp(p,.119)

	var soles=[]
	for suffix in ["l","r"]:
		var shoe=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("foot_"+suffix))
		shoe.origin-=actor.global_basis.z*.044
		shoe.origin.y-=.074
		soles.append(shoe)
	contact_update(t,{"soles":soles},actor)
	scatter(t,feet if p.y<.2 else [])
	animate_air(t*TAU/6.)
	var phase=t*TAU/6.
	foliage.select(cam)
	for mat in crown_materials:mat.set_shader_parameter("clock",phase)
	scene.get_node("Sun").rotation=Vector3(-.81,-.93,0)
	study_phase(t,p)
	set_grove_light(phase,0)
	var exposure_distance:float=p.distance_to(BASE_PT)
	if p.x>119. and p.z< -8.:
		var edge:=maxf(absf(reach.offset(p))-5.,maxf(p.x-211.,-81.-p.z))
		var transition:=smoothstep(8.,17.,-p.z)*smoothstep(119.,124.,p.x)
		exposure_distance=lerpf(exposure_distance,minf(exposure_distance,13.+maxf(edge,0.)*3.9),transition)
	margins.transition(self,exposure_distance)
	colour_travel_cloth(exposure_distance)
	for obj in adapted:obj.update_eye(cam.global_position)
	daisies.update_lod(cam)

func place_stone(parent,mesh,x,y,z,angle,size):
	var stone := MeshInstance3D.new()
	stone.mesh=mesh
	parent.add_child(stone)
	stone.basis=Basis(Vector3.UP,angle).scaled(size)
	stone.position=Vector3(x,y+.18*size.y,z)
	edge_plant(stone,1.14)
	stone.scale.y*=.81

# Plant poses are independent of imported mesh transforms.
func place_plant(parent: Node3D, kind: int, x: float, y: float, z: float, angle: float, size: Vector3):
	var pose=parent.global_transform*Transform3D(Basis(Vector3.UP,angle).scaled(size),Vector3(x,y,z))
	var offset=trail_clearance(pose.origin)
	var limit=.94 if kind==1 else 1.18
	if absf(offset)<limit:
		var move=limit-absf(offset)
		pose.origin+=across*(1. if offset>=0. else -1.)*move
		pose.basis=pose.basis.scaled(Vector3.ONE*(1.-.23*move/limit))
	var altitude=opening.get_node("Terrain").data.get_height(pose.origin)
	if is_finite(altitude):pose.origin.y=altitude+bank_height(pose.origin)-.021
	var style=posmod(int(angle*3.)+int(z*4.),3)
	var a=angle+pose.origin.z
	if kind==1:
		var length_=clampf(pose.basis.y.length()*.405,.22,.62)
		pose.basis=Basis(Vector3.UP,a).scaled(Vector3(1.06+.18*sin(a),.89+.22*cos(a),.99-.14*sin(a))*length_/.431)
		fern_sets[style].append(pose)
	else:
		var h=clampf(pose.basis.y.length()*(.63+.16*sin(x+z)),.42,.91)
		pose.basis=Basis(Vector3.UP,a).scaled(Vector3(1.13+.24*sin(a),.96+.21*cos(a),1.07-.16*cos(a))*h)
		shrub_sets[style].append(pose)

func woodland(trunk):
	var env=forest_env
	env.ambient_light_color=Color("#a9c7df")
	env.ambient_light_energy=0.82
	env.fog_density=0.0048
	env.fog_light_color=Color("#93a99e")
	env.fog_sky_affect=0.42
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure=1.13
	var sun=scene.get_node("Sun")
	sun.rotation=Vector3(-0.98,-0.65,0)
	sun.light_energy=1.65
	sun.light_color=Color("#ffe2af")
	sun.shadow_blur=2.0
	sun.rotation=Vector3(-1.12,-0.83,0)
	sun.light_energy=1.58
	sun.shadow_blur=1.45
	env.ambient_light_energy=0.69
	env.fog_density=0.006
	build_sprays()
	var woods=opening.get_node("NaturalBoundaries")
	pass
	var stems=woods.get_node("Trunks/Stem").multimesh
	seed(306)
	for i in stems.instance_count+230:
		if building and i % 32 == 0:await next_batch
		var p=Vector3.ZERO
		if i<stems.instance_count:
			var t=stems.get_instance_transform(i)
			p=t.origin
			p.y-=t.basis.y.length()*0.5
		else:
			var x=randf_range(-24,27)
			var z=randf_range(-25,22)
			var v=Vector2(x,z)
			if v.length()<5 or v.distance_to(Geometry2D.get_closest_point_to_segment(v,Vector2(-18,9),Vector2.ZERO))<2.6 or v.distance_to(Geometry2D.get_closest_point_to_segment(v,Vector2.ZERO,Vector2(7,-13)))<2.5: continue
			p=Vector3(115+x,0,-2+z)
			p.y=opening.get_node("Terrain").data.get_height(p)
			if not is_finite(p.y): continue
		var d=p.distance_to(BASE_PT)
		if d>29. or (i>=stems.instance_count and d>24.): continue
		var h=randf_range(4.3,8.4)
		var w=randf_range(0.64,1.3)
		var typ=i%2
		var form=i%4
		h*=[0.83,1.42,1.10,0.94][form]
		w*=[1.35,0.74,1.04,0.86][form]
		if d>6. and i>=stems.instance_count and margins.clearance(p)<3.35:continue
		var frame=canopy_plan.frame(self,p,h,w,d,i,i<stems.instance_count)
		p=frame[0]
		if d>6. and i>=stems.instance_count and margins.clearance(p)<2.85:continue
		h=frame[1]
		w=frame[2]
		woodland_tree(p,h,w,d,i)
		var away=p-grove_pt(0.,0.)
		if d>4.5 and d<29.:
			var tilt=side_axis*(.164*sin(2.36*i+.8))+view_axis*(.088*cos(4.78*i))
			var shear=Basis(Vector3.RIGHT,Vector3.UP+tilt,Vector3.BACK)
			var trunk_node=scene.get_child(-1)
			trunk_node.basis=shear*trunk_node.basis
			var starts=[groups[0].size(),groups[1].size(),groups[2].size(),groups[3].size()]
			crown(p,h,w,d,i)
			if d<17.:scene.get_child(-1).basis=shear
			for layer in 4:
				for k in range(starts[layer],groups[layer].size()):
					var tr=groups[layer][k]
					tr.origin=p+shear*(tr.origin-p)
					if layer==0:tr.basis=shear*tr.basis
					groups[layer][k]=tr
		else:crown(p,h,w,d,i)
		for j in (4 if d<20 else 2):
			var v=Vector3(cos(j*2.1),0,sin(j*2.1))*randf_range(0.35,1.35)
			var sc=randf_range(2.8,4.6)
			if d>5.2 and d<34. and margins.clearance(p+v)>2.55 and (i+j)%3!=0:
				var base=p+v
				base.y=opening.get_node("Terrain").data.get_height(base)-.043
				if is_finite(base.y):
					var size=sc*(.25+.063*cos(i*.78+j*1.8))
					shrub_sets[(i+j)%3].append(Transform3D(Basis(Vector3.UP,i*1.21+j*2.38).scaled(Vector3(size,size*.77,size)),base))
			randf()
			randf()
		if d<23:
			place_plant(scene,1,p.x+0.46,p.y,p.z,randf()*6,Vector3.ONE*1.8)
			if i%3==0: place_plant(scene,2,p.x-1.0,p.y,p.z,randf()*6,Vector3.ONE*1.3)
	for spec in [[Vector3(119,0,0.55),-0.33],[Vector3(111,0,-5.6),0.32],[Vector3(120,0,-5.8),0.27]]:
		var pos=spec[0]
		pos.y=opening.get_node("Terrain").data.get_height(pos)-.22
		woodland_tree(pos,6.25,1.42,7.,trees_done)
		crown(pos,6.25,1.42,7.,trees_done)
	if building:await next_batch
	await grove()
	if building:await next_batch
	await branchwork()
	if building:await next_batch
	canopy_plan.extend_trail(self,stems)
	if building:await next_batch
	reach.add_trees(stems)
	if building:await next_batch
	park.trees(stems)
	if building:await next_batch
	batch_crowns()
	pass
	var plane=PlaneMesh.new()
	plane.size=Vector2(60,60)
	# Concentrate vertices near the crossing, leaving the outer 60 m patch coarse.
	var cells=352
	plane.subdivide_width=cells-1
	plane.subdivide_depth=cells-1
	var arr=plane.get_mesh_arrays()
	var vs=arr[Mesh.ARRAY_VERTEX]
	var normals=arr[Mesh.ARRAY_NORMAL]
	var tangents=arr[Mesh.ARRAY_TANGENT]
	var info=PackedVector2Array()
	info.resize(vs.size())
	var data=opening.get_node("Terrain").data
	var noise=FastNoiseLite.new()
	noise.seed=4721
	noise.frequency=1.
	noise.fractal_octaves=3
	var line=WOOD_PATH
	for i in vs.size():
		if i % 128 == 0 and batch_due():await next_batch
		var q=Vector2(vs[i].x,vs[i].z)/30.
		q=6.2*q+Vector2(pow(q.x,5.),pow(q.y,5.))*26.8
		# Include the far bend before blending with the road to the bank.
		q.x+=signf(q.x)*(14. if q.x>0. else 6.)*smoothstep(26.,33.,absf(q.x))
		q.y-=13.*smoothstep(23.,33.,-q.y)
		q.x+=9.*smoothstep(33.,47.,q.x)
		q.y-=8.*smoothstep(30.,46.,-q.y)
		var point=Vector3(q.x+115,0,q.y-2)
		var y=data.get_height(point)
		var dist:=trail_distance(point)
		var swell=noise.get_noise_2dv(q*.92)
		var broken=noise.get_noise_2dv(q*3.74)
		var edge=dist+.21*swell+.071*broken+.115*noise.get_noise_2dv(q*.46+Vector2(7.,4.))
		var bank=smoothstep(.25,.89,edge)
		var lip=exp(-pow((edge-.75)/.29,2.))
		var rise=.013+.013*bank+.022*lip+(.006+.012*bank)*swell+(.004+.006*lip)*broken
		var wear=1.-smoothstep(.075,.47,edge)
		rise+=lip*(.009+.008*broken)+bank*.006*noise.get_noise_2dv(q*7.3)
		rise=lerpf(rise,.012+.002*swell+.001*broken,.74*wear)
		var fade=1.-smoothstep(6.,12.,q.length())
		rise=lerpf(.026,clampf(rise,.008,.057),fade)
		rise+=bank_height(point)
		var outer=smoothstep(9.,23.,q.length())
		var trail_end=maxf(smoothstep(26.,31.,-q.x),smoothstep(40.,45.9,q.x)*smoothstep(31.,42.,-q.y))
		var worn_edge=1.-smoothstep(.96,2.61,dist)
		# Cross the adjoining 15 cm survey walk just inside its lip.
		var tie=maxf(smoothstep(34.6,38.,-q.x),smoothstep(45.1,50.4,q.x))
		rise+=worn_edge*trail_end*(.139-.062*tie)
		rise-=.083*smoothstep(26.+swell*1.84,32.,q.length())*(1.-worn_edge)
		rise+=outer*.12*smoothstep(.87,1.38,dist)*(1.-smoothstep(1.52,2.23,dist))*(.64+.31*swell)
		# Lower the last metres of verge into the field before the grid
		# ends. Let the painted path show through from the edges inward.
		var fray=maxf(smoothstep(30.,36.8,-q.x),smoothstep(43.,50.,q.x))
		rise-=fray*.32*smoothstep(.72,1.9,dist+.11*swell)
		rise-=.23*maxf(smoothstep(36.,38.35,-q.x),smoothstep(49.,52.,q.x))
		# Keep a broad mossy skirt above the angular soil paint at the
		# far turn. Sink only the outside of the bed into the grass.
		if q.x>17. and q.y< -13.:
			var bend=smoothstep(17.,25.,q.x)*smoothstep(13.,18.,-q.y)
			var skirt=1.-smoothstep(3.4,5.65,dist+.47*swell)
			var blanket=(.036+.013*swell+.011*broken)*skirt-.068*(1.-skirt)
			rise=lerpf(rise,maxf(rise,blanket),bend*(1.-smoothstep(47.,51.,q.x)))
		edge=lerpf(edge,dist*(.64+.19*fray)+.065*swell,outer)
		# The new, finer surface takes over beyond the first fork.
		if q.x>2. and q.y< -9.:
			rise-=.68*smoothstep(26.8,30.2,q.x-q.y)*smoothstep(9.,14.,-q.y)
		# The west path now meets the terrain. Fade the old raised
		# survey approach into a continuous walkable shoulder.
		if point.x<93.:
			var merge=smoothstep(81.,92.,point.x)
			var lip_y=.016+.009*lip+.006*swell-.18*smoothstep(1.34,2.67,dist)
			rise=lerpf(lip_y-.18*(1.-smoothstep(81.,83.,point.x)),rise,merge)
		vs[i]=Vector3(q.x,(y if is_finite(y) else 0.)+rise,q.y)
		info[i]=Vector2(edge,rise)
	var stride=cells+1
	for i in vs.size():
		if i % 512 == 0 and batch_due():await next_batch
		var x=i%stride
		var tx=(vs[i+int(x<cells)]-vs[i-int(x>0)]).normalized()
		var tz=vs[mini(i+stride,vs.size()-1) if i<cells*stride else i]-vs[i-stride if i>=stride else i]
		if tx.x<0:tx=-tx
		var normal=tz.cross(tx).normalized()
		normals[i]=normal if normal.y>0 else -normal
		for k in 3:tangents[i*4+k]=tx[k]
	floor_grid=vs
	floor_size=stride
	if batch_due():await next_batch
	await path_gravel(line)
	arr[Mesh.ARRAY_VERTEX]=vs
	arr[Mesh.ARRAY_NORMAL]=normals
	arr[Mesh.ARRAY_TANGENT]=tangents
	arr[Mesh.ARRAY_TEX_UV2]=info
	if batch_due():await next_batch
	# A book may close at any batch yield. Keep transient work in resources
	# and create the scene node only once we can attach it.
	var ground=MeshInstance3D.new()
	ground.mesh=ArrayMesh.new()
	ground.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	ground.position=Vector3(115,0,-2)
	scene.add_child(ground)
	# Collide with the same triangles as the rendered banks. The survey terrain
	# remains authoritative outside the hollow.
	var faces=PackedVector3Array()
	var ix=arr[Mesh.ARRAY_INDEX]
	for j in range(0,ix.size(),3):
		if j % 3072 == 0 and batch_due():await next_batch
		var corner=vs[ix[j]]
		if corner.length_squared()>110. and margins.clearance(corner+BASE_PT)>2.75:continue
		for k in 3:
			var v=vs[ix[j+k]]
			# The adjoining survey path is paint on flat collision. Ramp
			# both ends down before the last row to avoid an exposed lip.
			var return_to_field=maxf(smoothstep(34.8,37.4,-v.x),smoothstep(29.,33.,-v.z))
			v.y=lerpf(v.y,-.015,return_to_field)
			faces.append(v)
	var shape=ConcavePolygonShape3D.new()
	if batch_due():await next_batch
	shape.set_faces(faces)
	var body=StaticBody3D.new()
	ground.add_child(body)
	bank_collider=CollisionShape3D.new()
	bank_collider.disabled=true
	bank_collider.shape=shape
	body.add_child(bank_collider)
	var mat=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.shader.code="""shader_type spatial;
uniform vec2 saddle_x;
uniform vec2 saddle_z;
uniform vec2 saddle_origin;
uniform sampler2D contact_tex:filter_linear_mipmap,repeat_disable;
uniform vec4 tracks[8];
uniform vec4 forces[8];
vec2 shoe_uv(vec2 pos,vec4 shoe){
 vec2 d=pos-shoe.xy;
 return vec2(dot(d,vec2(-shoe.w,shoe.z)),dot(d,shoe.zw));
}
float sole_mask(vec2 q){
 float toe=length((q-vec2(0.,.048))/vec2(.077,.092));
 float heel=length((q+vec2(0.,.079))/vec2(.061,.064));
 float waist=length(q/vec2(.052,.092));
 return 1.-smoothstep(.84,1.10,min(min(toe,heel),waist));
}
uniform vec2 left_foot;
uniform vec2 right_foot;
uniform sampler2D trail:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D moss:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D litter:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D trail_N:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D trail_ORM:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D moss_N:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D moss_ORM:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D litter_N:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D litter_ORM:filter_linear_mipmap_anisotropic,repeat_enable;
varying vec2 p;
void vertex(){p=VERTEX.xz;}
float grit(vec2 st){
 vec3 r=fract(st.xyx*vec3(.1031,.103,.0973));
 r+=dot(r,r.yzx+33.33);
 return fract((r.x+r.y)*r.z);
}
float island(vec2 st){
 vec2 a=floor(st),u=fract(st);
 u=u*u*(3.-2.*u);
 return mix(mix(grit(a),grit(a+vec2(1,0)),u.x),mix(grit(a+vec2(0,1)),grit(a+1.),u.x),u.y);
}
vec3 rock_palette(float hue){return mix(vec3(.043,.088,.012),vec3(.331,.355,.038),clamp(hue,0.,1.));}
uniform sampler2D nap_map:repeat_enable,filter_linear_mipmap;
vec4 nap_sample(vec3 q){
 vec2 st=q.xz+q.y*vec2(.47,.81);
 return mix(texture(nap_map,st*1.95),texture(nap_map,q.zy*1.67+q.x*vec2(-1.28,1.45)),.43);
}
vec3 coat_color(vec4 texel,float lightness){
 float g=.08+.51*texel.b+.26*lightness;
 vec3 c=rock_palette(g);
 return c*(.79+.30*texel.a)+vec3(.014,.015,.002)*smoothstep(.55,.94,texel.a);
}

vec4 duff_leaf(vec2 xy){
 vec2 cell=floor(xy),q=fract(xy)-.5;
 float seed=grit(cell+3.7),turn=seed*TAU;
 q-=vec2(grit(cell+17.1)-.5,grit(cell+29.8)-.5)*.23;
 q=mat2(vec2(cos(turn),sin(turn)),vec2(-sin(turn),cos(turn)))*q;
 float t=clamp(q.x/.69+.5,0.,1.);
 float span=pow(max(0.,sin(PI*t)),.65)*(.16+.06*seed);
 float x=q.y+.049*sin(PI*t)*sin(seed*19.);
 float edge=1.-smoothstep(span-.012,span+.012,abs(x));
 edge*=smoothstep(.001,.055,t)*(1.-smoothstep(.94,.999,t));
 float rib=exp(-abs(x)*83.);
 float vein=1.-smoothstep(.01,.05,abs(fract(t*5.7-abs(x)*4.1)-.5));
 vec3 c=mix(vec3(.17,.058,.020),vec3(.49,.245,.075),seed);
 c*=.72+.28*t+.10*sin(t*27.+seed*12.);
 c+=vec3(.075,.046,.012)*(rib+.36*vein);
 return vec4(c,edge);
}
void fragment(){
 float clay=island(p*2.08+15.);
 float patch=island(p*5.3+9.);
 float fleck=island(p*19.4);
 vec2 uv=p*.68+vec2(.031*patch,.022*clay);
 vec2 mu=p*.83+.11;
 vec2 lu=p*.54;
 vec3 t=texture(trail,uv).rgb;
 vec3 m=texture(moss,mu).rgb;
 vec3 l=texture(litter,lu).rgb;
 vec4 fallen=duff_leaf(p*8.6);
 vec4 smaller=duff_leaf(mat2(vec2(.78,.63),vec2(-.63,.78))*p*12.3+8.7);
 vec3 dryleaf=mix(mix(vec3(.105,.049,.021),vec3(.23,.112,.041),patch),fallen.rgb,fallen.a);
 dryleaf=mix(dryleaf,smaller.rgb,smaller.a*.58);
 // A continuous clay lane, with two wider patches where walkers gather.
 float apron=1.-smoothstep(6.5,13.,length(p));
 float edge=UV2.x*(1.-apron*(.27+.095*cos(length(p)*2.6-2.9)))+.26*(patch-.5)+.14*(fleck-.5)+.21*(clay-.5);
 float lane=island(p*1.21+37.);
 float specks=island(p*56.);
 edge+=.23*(lane-.5)+.13*(specks-.5);
 float wear=1.-smoothstep(.115,.57,edge+.095*(fleck-.5));
 float bank=smoothstep(.27,.79,edge);
 float velvet=smoothstep(.43,1.13,edge+.13*patch+.22*m.g);
 float duff=bank*(1.-velvet);
 float depth=clamp((UV2.y-.01)*24.,0.,1.);
 vec3 loam=mix(vec3(.24,.085,.041),vec3(.53,.278,.122),.23+.34*clay+.27*patch+.16*fleck);
 vec3 soil=mix(loam,t*vec3(1.62,1.37,1.18),.53);
 vec3 sand=mix(vec3(.39,.184,.085),vec3(.595,.349,.18),lane*.57+patch*.43);
 soil=mix(soil,sand*vec3(1.08,.98,.99),.34*wear);
 vec3 fragments=texture(trail,p*.84+vec2(.12,.72)).rgb;
 float grain_value=clamp((fragments.r-.21)*1.56,-.31,.31);
 soil*=.81+.17*fleck+.13*specks+grain_value;
 // A more continuous transition from fine wood chips to leaf mould.
 vec3 mulch=mix(l*vec3(1.43,1.33,1.27),dryleaf*1.28,.13+.24*patch);
 float scraps=smoothstep(.035,.73,edge+.18*(patch-.5)+.24*(clay-.5));
 soil=mix(soil,mulch,.11+.48*scraps);
 bank=smoothstep(.28,.75,edge+(.33*l.g-.04)+.12*(patch-.5));
 vec3 shaded=coat_color(nap_sample(vec3(p.x,0.,p.y)),.17+.47*patch)*.81;
 vec3 bank_soil=mix(mulch,loam*.49,.22);
 vec3 moss_floor=mix(shaded,m*vec3(.92,1.05,.81),.48);
 ALBEDO=mix(mix(soil,bank_soil,bank),moss_floor,velvet);
 ALBEDO*=mix(vec3(1.),vec3(.61,.76,.82),velvet);
 ALBEDO*=.90+.11*depth+.12*(fleck-.5)+.12*lane;
 ALBEDO*=1.-.19*duff*(1.-patch);
 ALBEDO*=mix(vec3(1.),vec3(1.16,1.08,1.19),apron*wear);
 ALBEDO+=vec3(.068,.041,.018)*smoothstep(.74,.96,specks)*(1.-velvet);
 vec3 orm=mix(mix(texture(trail_ORM,uv).rgb,texture(litter_ORM,lu).rgb,bank),texture(moss_ORM,mu).rgb,velvet);
 vec3 leafN=mix(texture(litter_N,lu).rgb,vec3(.5+.036*sin(p.x*91.),.5+.036*cos(p.y*87.),.99),max(fallen.a,smaller.a)*.42);
 NORMAL_MAP=mix(mix(texture(trail_N,uv).rgb,leafN,.16+.84*bank),texture(moss_N,mu).rgb,velvet);
 NORMAL_MAP_DEPTH=.76+.17*duff+.11*velvet-.27*wear;
 AO=mix(.43,1.,orm.r);
 AO_LIGHT_AFFECT=.47;
 ROUGHNESS=clamp(orm.g*.6+.26+.09*bank-.08*wear,.59,.99);
 ALBEDO*=1.-texture(contact_tex,(p+vec2(3.,6.))/vec2(7.,9.)).r;
 // Diffuse occlusion where the low, slightly bent trunk meets the soil.
 vec2 relative=p-saddle_origin;
 float along=dot(relative,saddle_z);
 float cross_log=dot(relative,saddle_x)+.025-.046*sin(3.1*along)-.016*sin(7.8*along);
 float under_log=(1.-smoothstep(.07,.42,abs(cross_log)+.028*(fleck-.5)))
                 *smoothstep(-2.32,-2.02,along)*(1.-smoothstep(2.22,2.51,along));
 ALBEDO*=mix(vec3(1.),vec3(.135,.105,.099),under_log);
 AO*=1.-.65*under_log;
 float outskirts=smoothstep(10.,27.,length(p))*(1.-smoothstep(15.,29.,p.x-p.y));
 float underfoot=1.-smoothstep(.34,.75,edge);
 vec3 leaf_mould=mix(vec3(.044,.086,.012),vec3(.17,.275,.031),.32*patch+.27*clay+.41*fleck);
 ALBEDO=mix(ALBEDO,leaf_mould,outskirts*.66*(1.-underfoot));
 ALBEDO=mix(ALBEDO,vec3(.45,.264,.117),outskirts*underfoot*.54);
 float park=1.-smoothstep(-35.,-21.,p.x);
 float edgegrass=smoothstep(.47,.92,edge+.11*fleck);
 vec3 meadow=mix(vec3(.061,.112,.012),vec3(.234,.362,.041),.41*patch+.26*clay+.33*lane);
 ALBEDO=mix(ALBEDO,meadow,.59*park*edgegrass);
 ALBEDO=mix(ALBEDO,soil*vec3(1.18,1.045,1.07),.82*park*(1.-edgegrass));
 float rail=1.-smoothstep(.05,.42,abs(p.y-5.));
 float posts=1.-smoothstep(.01,.46,abs(fract((p.x+104.)*21./62.+.5)-.5)*2.95);
 float local=rail*smoothstep(-104.4,-104.,p.x)*(1.-smoothstep(-42.,-41.6,p.x));
 ALBEDO*=1.-local*(.18+.43*posts);
 vec2 a=(p-left_foot)/vec2(.135,.084);
vec2 b=(p-right_foot)/vec2(.135,.084);
float stampInk=0.;
 for(int i=0;i<8;i++){
  if(forces[i].y>0.){
   vec2 q=shoe_uv(p,tracks[i]);
   float grit_ink=grit(floor(p*280.));
   float ribs=smoothstep(.47,.83,cos(247.*(q.y-.47*abs(q.x))));
   float tread=sole_mask(q+vec2(.006*(grit_ink-.5)))*(.87+.2*grit_ink-.31*ribs);
   tread*=.33+.67*smoothstep(.005,.022,abs(q.y+.032));
   stampInk=max(stampInk,forces[i].y*tread*(.48+.21*patch));
  }
 }
 ALBEDO=mix(ALBEDO,ALBEDO*vec3(.32,.236,.17)+vec3(.014,.005,.002),stampInk);
 ROUGHNESS=mix(ROUGHNESS,.76,stampInk);
vec2 body=(p-(left_foot+right_foot)*.5)/vec2(.41,.31);
ALBEDO*= (1.-.83*exp(-dot(a,a)))*(1.-.83*exp(-dot(b,b)))*(1.-.48*exp(-dot(body,body)));

}"""
	mat.shader.code=terraces.soil_code(mat.shader.code)
	var direction=forward.rotated(Vector3.UP,opening.trail.SKEW)
	var centre=opening.trail.SADDLE-BASE_PT
	mat.set_shader_parameter("saddle_x",Vector2(direction.x,direction.z))
	mat.set_shader_parameter("saddle_z",Vector2(-direction.z,direction.x))
	mat.set_shader_parameter("saddle_origin",Vector2(centre.x,centre.z))
	mat.set_shader_parameter("nap_map",nap_atlas())
	for channel in ["trail","moss","litter"]:
		var id=channel
		mat.set_shader_parameter(channel,tex(id,"B"))
		for k in ["N","ORM"]: mat.set_shader_parameter(channel+"_"+k,tex(id,k))
	ground.material_override=mat
	soil=mat



var rng=RandomNumberGenerator.new()
var sprays=[]
var groups=[[],[],[],[]]
var branch=CylinderMesh.new()
func build_sprays():
	rng.seed=195
	branch.radial_segments=9
	branch.rings=0
	branch.top_radius=0.18
	branch.bottom_radius=0.5
	branch.height=1
	var bark=StandardMaterial3D.new()
	bark.albedo_color=Color("#876145")
	branch.material=bark
	sprays.append(branch)
	for k in 3:
		var gen=load(dir+"flora/Sprays.gd").new()
		var mesh=gen.build(k)
		var mat=StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo=true
		mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		mat.roughness=.76
		mat.backlight_enabled=true
		mat.backlight=Color(.32,.37,.14)
		mesh.surface_set_material(0,mat)
		mesh.set_meta(&"cluster",true)
		sprays.append(mesh)
func limb(a,b,w):
	var up=(b-a).normalized()
	var right=up.cross(Vector3.FORWARD).normalized()
	groups[0].append(Transform3D(Basis(right*w,up*a.distance_to(b),right.cross(up)*w),(a+b)*.5))
func crown(p,h,w,d,i):
	var start=rng.randf()*TAU
	var close=d<17.
	if close:
		tree_base=p
		growth=SurfaceTool.new()
		growth.begin(Mesh.PRIMITIVE_TRIANGLES)
		order=0
		wood_detail=1
	var spread=[1.45,0.56,1.04,1.23][i%4]
	var rise=[0.65,1.55,1.04,0.92][i%4]
	var count=8 if d<20 else 5
	for j in count:
		var angle=start+j*2.4
		var out=Vector3(cos(angle),0,sin(angle))
		var base=p+Vector3.UP*(h*(0.52+j*0.047))
		var mid=base+out*rng.randf_range(.55,1.3)*spread+Vector3.UP*.86*rise
		var tip=mid+out*rng.randf_range(.6,1.5)*spread+Vector3.UP*rng.randf_range(.45,1.55)*rise
		if close:
			var crook=out.cross(Vector3.UP)*(.23*sin(j*7.9+i))
			carve([base-out*.17-Vector3.UP*.22,base.lerp(mid,.38)+crook*.34,mid+crook,mid.lerp(tip,.52)+crook*.55,tip],[.174*w,.149*w,.10*w,.055*w,.009])
		else:
			limb(base,mid,.32*w)
			limb(mid,tip,.14*w)
		for z in (5 if d<19 else 3):
			var offset=Vector3(rng.randf_range(-1,1),rng.randf_range(-.4,.65),rng.randf_range(-1,1))
			var q=tip+offset
			if z==0: q=mid+Vector3.UP*.3
			if d<20 and not close:limb(mid,q,.065*w)
			var size=rng.randf_range(.83,1.54)
			var basis=Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,rng.randf_range(-.48,.48))
			groups[1+(i+z/2)%3].append(Transform3D(basis.scaled(Vector3(size*spread,.94*rise,size*spread)),q))
	if close:
		growth.generate_normals()
		var forks=install(growth.commit(),back_bark)
		forks.position=p
		wood_detail=0

func batch_crowns():
	for k in 4:
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=sprays[k]
		mm.instance_count=groups[k].size()
		for i in groups[k].size(): mm.set_instance_transform(i,groups[k][i])
		var node=MultiMeshInstance3D.new()
		node.multimesh=mm
		scene.add_child(node)
		if k>0: wind(node,sprays[k].surface_get_material(0),true)



func portrait(actor):
	for part in actor.find_children("*","MeshInstance3D",true,false):
		part.layers=3
		if part.mesh:wardrobe(part)
	for s in [[Vector3(-.36,.29,1.54),"#c9ecd2",.76],[Vector3(1.18,1.84,-1.05),"#ffda8b",3.3]]:
		var light=OmniLight3D.new()
		light.light_cull_mask=2
		light.light_color=Color(s[1])
		light.light_energy=s[2]
		light.omni_range=3.8
		scene.add_child(light)
		light.position=actor.position+s[0]
		lights.append([light,s[0]])
func tri(st,a,b,c,col):
	var n=(b-a).cross(c-a).normalized()
	if n.y<0: n=-n
	for v in [a,b,c]:
		st.set_color(col.srgb_to_linear())
		st.set_normal((n+Vector3.UP*.55).normalized())
		st.add_vertex(v)
# The path bends away from the opening. Paint islands in walk coordinates:
# along, lateral, half-length, half-width, number of grass clumps, height factor.
var fine_verge:Array[Transform3D]=[]
func woodland_verges():
	var beds=[[],[],[],[],[],[],[],[]]
	var lawn=RandomNumberGenerator.new()
	lawn.seed=6831
	var origin=BASE_PT-across*.62
	var banks=[
		[-1.76,-.49,.84,.34,35,.58],
		[-1.21,-.52,.68,.29,22,.59],
		[-.77,.024,.49,.28,23,.52],
		[-.54,.91,.38,.26,16,.39],
		[-1.55,1.16,.81,.29,22,.54],
		[.68,-.30,.53,.26,25,.59],
		[.95,.22,.48,.23,17,.48],
		[1.64,.57,.65,.24,23,.58],
		[1.91,-.52,.61,.25,21,.58],
		[2.65,-.38,.58,.22,20,.41],
		[3.38,.63,.76,.27,24,.56],
		[4.08,-.48,.95,.38,23,.53],
		[-2.23,.18,.47,.18,23,.5],
		[1.29,-.43,.51,.20,16,.48]]
	for spec in banks:
		for j in spec[4]:
			var theta=2.39996*j+lawn.randf_range(-.33,.33)
			var radial=sqrt(lawn.randf())
			var ahead=spec[0]+cos(theta)*spec[2]*radial
			var lateral=spec[1]+sin(theta)*spec[3]*radial+.038*sin(8.*ahead)
			if absf(ahead)<.258:continue
			var pt=origin+forward*ahead+across*(lateral+trail_bend(ahead))
			pt.y=soil_y(pt)-.015
			var size=spec[5]*lawn.randf_range(.72,1.13)*(1.-.36*radial*radial)
			# Lower the shortest tufts on the footprint line, leaving taller outer blades.
			size*=.31+.69*smoothstep(.15,.59,absf(lateral))
			var yaw=lawn.randf()*TAU
			var variant=lawn.randi_range(0,7)
			var scale_xz=size*(.72 if variant in [1,2,4,6] else 1.07)
			var pose=Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3(scale_xz,size,scale_xz)),pt)
			beds[variant].append(pose)
			if j%4==0:
				var ribbon=Transform3D(Basis(Vector3.UP,yaw+.72).scaled(Vector3.ONE*size*1.79),pt+Vector3.UP*.011)
				fine_verge.append(ribbon)
			if j%9==0 and absf(lateral)>.22:
				nearby_grass.append(Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*size*1.56),pt+Vector3.UP*.012))
			ground_shade(pt,.34*size,.25)
	# Taller fans at the margins of the moss. Keep the boot line clear.
	for seat in [[-1.57,-.66,.85],[-1.41,-.79,.73],[-.93,-.91,.81],[1.92,-.77,.86]]:
		for j in 4:
			var foot=origin+forward*(seat[0]+.078*cos(j*2.4))+across*(seat[1]+.09*sin(j*2.4))
			foot.y=soil_y(foot)-.006
			var size=seat[2]*lawn.randf_range(.76,1.11)
			beds[j].append(Transform3D(Basis(Vector3.UP,j*2.4).scaled(Vector3.ONE*size),foot))
	for seat in [[.25,2.56,.58],[1.96,1.32,.93],[1.71,1.41,.74],[.91,3.56,.68]]:
		for j in 4:
			var foot=grove_pt(seat[0]+.10*cos(j*2.4),seat[1]+.086*sin(j*2.4))
			foot.y=soil_y(foot)-.007
			var size=seat[2]*lawn.randf_range(.73,1.08)
			beds[4+j].append(Transform3D(Basis(Vector3.UP,j*2.4).scaled(Vector3.ONE*size),foot))
	return beds

var nearby_grass:Array[Transform3D]=[]
var daisies=load(dir+"daisies/Field.gd").new()
func plant():
	prep_grass()
	var turf=live_material(true)
	var swath=woodland_verges()
	seed(407)
	var data=opening.get_node("Terrain").data
	for variant in 6:
		if building:await next_batch
		var flower=variant>=4
		var flowers=[]
		for j in (8 if flower else 34):
			var ang=randf()*TAU
			var axis=Vector3(cos(ang),0,sin(ang))
			var side=axis.cross(Vector3.UP)
			var base=axis*randf_range(0,.17)
			var h=randf_range(.13,.38)
			var w=.006 if flower else randf_range(.006,.016)
			var bend=axis*(.05 if flower else randf_range(.08,.23))
			var tip=base+Vector3.UP*h+bend
			if flower:
				var tilt=Basis(axis,.29+.32*sin(ang*3.))
				flowers.append([base,tip,tilt,ang,j,.81+.091*sin(j),0. if variant==4 else 4.,false])
		var transforms=[]
		for j in (34 if flower else 172):
			var x=randf_range(-11,11)
			var z=-.5*x if x<0 else -1.857*x
			var sign_side=1 if randf()>.5 else -1
			var normal=Vector3(.5 if x<0 else 1.857,0,1).normalized()
			var p=Vector3(115+x,0,-2+z)+normal*sign_side*(1.08+pow(randf(),1.32)*(1.25 if flower else 5.6))
			for k in (3 if flower else 4):
				var q=p+Vector3(randf_range(-.34,.34),0,randf_range(-.34,.34))
				q.y=data.get_height(q)+bank_height(q)-.027
				if not is_finite(q.y): continue
				var size=randf_range(.66,1.12) if flower else randf_range(.32,.95)
				transforms.append(Transform3D(Basis(Vector3.UP,randf()*TAU).scaled(Vector3.ONE*size),q))
		if not flower:
			for n in 58:
				var pt=route(randf_range(-1,13))+across*randf_range(-.29,.27)
				pt.y-=.05
				transforms.append(Transform3D(Basis(Vector3.UP,randf()*6).scaled(Vector3.ONE*randf_range(.25,.5)),pt))
		if not flower:
			for half in 2:
				var subset=[]
				for idx in range(half,transforms.size(),2):
					var pose=transforms[idx]
					if pose.origin.distance_to(Vector3(115,0,-2))>8. and idx%3==0: continue
					var distance_path=absf(trail_clearance(pose.origin))
					if pose.origin.distance_to(Vector3(115,0,-2))<6.4:
						if distance_path>.76 and idx%3==0:
							var lateral=sin(pose.origin.z*12.+pose.origin.x*3.)
							pose.origin.y+=.034
							pose.basis=pose.basis.scaled(Vector3(1.42+.24*lateral,.91+.17*lateral,1.28))
							nearby_grass.append(pose)
						if distance_path>1.08 and idx%3!=1:
							pose.origin.y=soil_y(pose.origin)-.016
							subset.append(pose)
						continue
					if distance_path<1.48 and pose.origin.distance_to(Vector3(115,0,-2))<5.:
						if idx%4!=0:continue
						pose.basis=pose.basis.scaled(Vector3(1.1,.51,1.1))
					if distance_path<.285+.08*sin(5.*pose.origin.x+pose.origin.z):continue
					if distance_path<.64:pose.basis=pose.basis.scaled(Vector3.ONE*lerpf(.38,1.,smoothstep(.27,.64,distance_path)))
					pose.origin.y+=.041
					if pose.origin.distance_to(grove_pt(.82,-1.12))>.79: subset.append(pose)
				subset.append_array(swath[variant*2+half])
				foliage_batch(grass_models[variant*2+half],subset,turf)
			continue
		# Preserve the broad colonies, leave pockets of dark leaf litter between them.
		var colonies=[]
		for idx in transforms.size():
			var p=transforms[idx].origin
			if sin(p.x*2.2+.8*p.z)+cos(p.z*2.7)>.15 or idx%7==0:
				colonies.append(transforms[idx])
		daisies.add_patch(flowers,colonies,"Field")

var soil
var winds=[]
var motes=[]
func wind(holder,mat,canopy):
	var sm=ShaderMaterial.new()
	sm.shader=Shader.new()
	sm.shader.code="""shader_type spatial;
render_mode cull_disabled;
uniform float phase;
float breeze(vec3 p,float t){
 vec2 q=p.xz-vec2(115.,-2.);
 float u=t-dot(q,vec2(.43,.19))-.085*p.y;
 float gust=smoothstep(-.38,.88,sin(u*1.58)+.31*sin(u*2.7+.8));
 return .13+.68*gust+(.18+.14*gust)*sin(3.9*u+.43*q.y)+.095*sin(6.2*u+q.x*.6);
}

uniform vec3 shoe_a;
uniform vec3 shoe_b;
uniform vec3 body_pos;
uniform vec3 wake_pos;
uniform vec3 hand_a;
uniform vec3 hand_b;
uniform vec3 impact;
uniform float age;
vec2 softdir(vec2 d){return d*inversesqrt(dot(d,d)+.021);}
vec3 parting(vec3 p,float flex){
 if(body_pos.x<50. || distance(p,body_pos)>2.15)return vec3(0.);
 vec3 d=p-body_pos;
 float h=smoothstep(-.33,.09,d.y)*(1.-smoothstep(.76,1.22,d.y));
 vec2 side=vec2(.61,.79);
 vec2 r=d.xz;
 vec2 outdir=softdir(r*.56+side*dot(side,r)*.94);
 vec2 push=outdir*(1.-smoothstep(.08,.67,length(r)))*h*.29;
 vec3 a=p-hand_a,b=p-hand_b;
 vec3 f=p-shoe_a,g=p-shoe_b;
 push+=.084*(softdir(a.xz)*(1.-smoothstep(.03,.43,length(a)))+softdir(b.xz)*(1.-smoothstep(.03,.43,length(b))));
 push+=.104*(softdir(f.xz)*(1.-smoothstep(.03,.47,length(f)))+softdir(g.xz)*(1.-smoothstep(.03,.47,length(g))));
 vec3 trail=p-wake_pos;
 push+=softdir(trail.xz)*.108*(1.-smoothstep(.12,.73,length(trail.xz)))*smoothstep(-.34,.05,trail.y)*(1.-smoothstep(.58,1.,trail.y));
 vec2 radial=p.xz-impact.xz;
 float radius=length(radial);
 float u=age-radius*.145;
 float ripple=(smoothstep(0.,.102,u)*(1.-smoothstep(.102,.262,u))-.32*smoothstep(.15,.263,u)*(1.-smoothstep(.263,.385,u))+.17*smoothstep(.29,.395,u)*(1.-smoothstep(.395,.59,u)))*(1.-smoothstep(.38,1.56,radius))*(1.-smoothstep(.26,1.26,p.y-impact.y));
 push+=softdir(radial)*.315*ripple;
 float len=length(push);
 push*=.43/(.43+len*.64);
 return vec3(push.x,-.46*length(push)*smoothstep(.015,.22,p.y),push.y)*flex;
}

uniform bool crown;
uniform bool veins=false;
uniform vec3 tint:source_color;
uniform vec3 glow;
void vertex(){
vec3 w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
float wave=breeze(w,phase);
float bend=crown?.086:pow(max(0.,VERTEX.y),1.65)*.49;
VERTEX+=inverse(mat3(MODEL_MATRIX))*vec3(.91,-.09,.41)*wave*bend;

if(!crown) VERTEX+=inverse(mat3(MODEL_MATRIX))*parting(w,smoothstep(.01,.22,VERTEX.y));
VERTEX.y+=crown?.025*sin(phase*4.+w.x*1.65+w.z):0.;
}
void fragment(){vec3 leaf=COLOR.rgb*tint;
if(crown){
 vec3 w=(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz;
 float clump=.5+.24*sin(w.x*2.48-w.y*1.7+w.z*.67)+.19*cos(w.z*2.37+w.y*.85);
 float fresh=smoothstep(.31,.93,clump);
 float green=smoothstep(-.03,.12,leaf.g-leaf.r);
 leaf*=mix(vec3(1.),mix(vec3(.78,.89,1.06),vec3(1.88,1.29,.71),fresh),green);
 if(veins){
   float span=abs(UV.x);
   float line=abs(fract(4.9*UV.y-.59*span)-.5);
   float rib=1.-smoothstep(.0,.07,span);
   float branches=(1.-smoothstep(.005,.071,line))*(1.-span);
   float detail=1.-smoothstep(.07,.23,fwidth(UV.x));
   leaf*=.93+.16*span;
   leaf+=vec3(.087,.079,.016)*(rib+.46*branches)*detail;
 }
 NORMAL=normalize(NORMAL+VIEW_MATRIX[1].xyz*.23);
 EMISSION=leaf*vec3(.14,.13,.085)*(.5+fresh);
}
ALBEDO=leaf*vec3(1.08,1.19,.92);
ROUGHNESS=.76;
BACKLIGHT=leaf*vec3(1.28,1.08,.43)+glow*.14;}"""
	sm.set_shader_parameter("crown",canopy)
	sm.set_shader_parameter("tint",mat.albedo_color)
	sm.set_shader_parameter("glow",Vector3(mat.backlight.r,mat.backlight.g,mat.backlight.b))
	holder.material_override=sm
	winds.append(sm)
func weather(rig):
	rig.force_update_all_bone_transforms()
	for suffix in ["l","r"]:
		var idx=rig.find_bone("foot_"+suffix)
		if idx<0: continue
		var foot=rig.global_transform*rig.get_bone_global_pose(idx).origin
		soil.set_shader_parameter("left_foot" if suffix=="l" else "right_foot",Vector2(foot.x-115+.042,foot.z+2-.017))
	seed(931)
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var terrain=opening.get_node("Terrain").data
	var fallen=[]
	for j in 165:
		var x=randf_range(-7,5)
		var axis=Vector3(.5 if x<0 else 1.857,0,1).normalized()
		var center=Vector3(115+x,0,-2-x*(.5 if x<0 else 1.857))+axis*randf_range(.48,1.48)*[-1,1][j%2]
		for k in randi_range(2,7):
			var p=center+Vector3(randfn(0,.23),0,randfn(0,.23))
			p.y=terrain.get_height(p)+bank_height(p)+randf_range(.031,.04)
			var a=randf()*TAU
			var v=Vector3(cos(a),0,sin(a))*randf_range(.036,.093)
			var side=v.cross(Vector3.UP)*randf_range(.32,.60)
			var col=[Color("#bb6c2c"),Color("#d29638"),Color("#996337"),Color("#ac8938"),Color("#80502d")].pick_random()
			fallen.append([p,v,side,col])
	# Resolve both sets of leaf placements under seed 931 before yielding.
	var loose=litter_layout()
	for leaf in fallen:
		if batch_due():await next_batch
		autumn(st,leaf[0],leaf[1],leaf[2],leaf[3])
	if batch_due():await next_batch
	st.generate_tangents()
	var leaves=MeshInstance3D.new()
	if batch_due():await next_batch
	leaves.mesh=st.commit()
	var lm=leaf_material()
	leaves.material_override=lm
	scene.add_child(leaves)
	await add_litter(lm,loose)
	petal_drift()
	var quad=QuadMesh.new()
	quad.size=Vector2(2,2)
	var plane=MeshInstance3D.new()
	plane.mesh=quad
	plane.extra_cull_margin=10000.
	plane.cast_shadow=0
	scene.add_child(plane)
	rays=ShaderMaterial.new()
	rays.shader=Shader.new()
	rays.shader.code="""shader_type spatial;
render_mode unshaded,blend_add,depth_test_disabled,depth_draw_never,cull_disabled,fog_disabled;
uniform sampler2D depth_tex:hint_depth_texture,filter_nearest;
uniform float phase;
float breeze(vec3 p,float t){
 vec2 q=p.xz-vec2(115.,-2.);
 float u=t-dot(q,vec2(.43,.19))-.085*p.y;
 float gust=smoothstep(-.38,.88,sin(u*1.58)+.31*sin(u*2.7+.8));
 return .13+.68*gust+(.18+.14*gust)*sin(3.9*u+.43*q.y)+.095*sin(6.2*u+q.x*.6);
}

void vertex(){POSITION=vec4(VERTEX.xy,1.,1.);}
float shaft(vec3 eye,vec3 ray,float limit,vec2 foot,float width){
 vec3 axis=normalize(vec3(-.54,1.,.36));
 float canopy=breeze(vec3(115.+foot.x-1.62,3.,-2.+foot.y+1.08),phase);
 foot+=vec2(.129,.061)*canopy;
 vec3 v=ray-axis*dot(ray,axis);
 vec3 o=eye-vec3(foot.x,0.,foot.y);
 vec3 q=o-axis*dot(o,axis);
 float t=-dot(q,v)/max(.001,dot(v,v));
 vec3 h=q+v*t;
 float y=eye.y+ray.y*t;
 float r=width*(1.1-.07*clamp(y,0.,5.));
 float x=dot(h,normalize(cross(axis,ray)))/r;
 float mask=smoothstep(-r,r,limit-t)*smoothstep(.4,1.5,t)*smoothstep(.04,.95,y)*(1.-smoothstep(3.1,5.6,y));
 float bands=.62+.24*sin(x*9.+foot.x*3.+1.38*canopy)+.09*sin(x*19.+2.1*canopy);
 return (.81+.25*canopy)*mask*exp(-2.4*x*x)*bands;
}
void fragment(){
 float z=texture(depth_tex,SCREEN_UV).r;
 vec4 p=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,z,1.);
 vec3 v=p.xyz/p.w;
 vec3 dir=mat3(INV_VIEW_MATRIX)*normalize(v);
 vec3 eye=CAMERA_POSITION_WORLD-vec3(115.,0.,-2.);
 float d=length(v);
 float f=shaft(eye,dir,d,vec2(.14,-.58),.46)*.65+shaft(eye,dir,d,vec2(.64,-.42),.14)*.43+shaft(eye,dir,d,vec2(1.7,-2.45),.62)+shaft(eye,dir,d,vec2(2.44,-2.35),.23)*.6+shaft(eye,dir,d,vec2(2.35,-5.4),.84)*.78;
 ALBEDO=vec3(1.,.79,.46)*f*.088;
 // Integrate a soft pool of sunlight up to the first opaque surface.
 vec3 clearing=vec3(4.94,2.76,-13.15);
 float along=dot(clearing-eye,dir);
 vec3 offset=eye+dir*along-clearing;
 float glow=exp(-dot(offset*vec3(.43,.44,.43),offset*vec3(.43,.44,.43)));
 float extent=smoothstep(along-5.,along+4.,d)*smoothstep(4.,9.,along);
 ALBEDO+=vec3(.24,.131,.076)*glow*extent;
 vec3 home=vec3(-10.5,2.5,5.4)-eye;
 float reach=dot(home,dir);
 vec3 drift=home-dir*reach;
 float pool=exp(-dot(drift,drift)*.125)*smoothstep(reach-4.,reach+4.,d)*smoothstep(1.,6.,reach);
 ALBEDO+=vec3(.21,.118,.065)*pool;
 ALBEDO+=vec3(.19,.122,.051)*(shaft(eye,dir,d,vec2(-6.9,3.5),.92)+.63*shaft(eye,dir,d,vec2(-7.9,3.4),.27));

 // Sunlit air follows the same breeze and occlusion as the nearer shafts.
 float beams=shaft(eye,dir,d,vec2(3.72,-7.44),.72)
  +.62*shaft(eye,dir,d,vec2(4.39,-7.16),.23)
  +.88*shaft(eye,dir,d,vec2(3.22,-9.75),1.28)
  +.49*shaft(eye,dir,d,vec2(2.1,-10.6),.34);
 ALBEDO+=vec3(1.,.72,.32)*beams*.16;
 // A cool, broken layer collects over the shaded ground.
 vec3 low=vec3(3.74,.43,-8.26);
 float t0=dot(low-eye,dir);
 vec3 at=eye+dir*t0;
 float height=at.y-low.y+.12*sin(at.x*1.5+at.z*.62+.24*sin(phase*2.));
 float veil=exp(-height*height*2.6-dot(at.xz-low.xz,at.xz-low.xz)*.083);
 ALBEDO+=vec3(.029,.047,.077)*veil*smoothstep(t0-3.,t0+2.,d)*smoothstep(2.,6.,t0);


 ALPHA=1.;
}"""
	plane.material_override=rays
	var dust=ShaderMaterial.new()
	dust.shader=Shader.new()
	dust.shader.code="""shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never;
void vertex(){MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);VERTEX*=length(MODEL_MATRIX[0].xyz);}
void fragment(){
 vec2 v=UV*2.-1.;
 float r=dot(v,v);
 vec3 p=NODE_POSITION_WORLD-vec3(115.,0.,-2.);
 vec2 q=p.xz-vec2(-.54,.36)*p.y;
 float dist=min(length(q-vec2(.14,-.58)),min(length(q-vec2(1.7,-2.45)),length(q-vec2(2.35,-5.4))));
 ALBEDO=vec3(1.,.84,.49);
 ALPHA=(.18*exp(-4.*r)+.84*exp(-24.*r))*(.16+1.63*exp(-2.*dist*dist))*smoothstep(.65,1.65,length(CAMERA_POSITION_WORLD-NODE_POSITION_WORLD));
}"""
	var mote=QuadMesh.new()
	mote.size=Vector2.ONE
	mote.material=dust
	var g=RandomNumberGenerator.new()
	g.seed=224
	for j in 470:
		if j % 32 == 0 and batch_due():await next_batch
		var m=MeshInstance3D.new()
		m.mesh=mote
		m.cast_shadow=0
		scene.add_child(m)
		motes.append([m,grove_pt(g.randf_range(-2.,2.),g.randf_range(-1.5,6.))+Vector3.UP*g.randf_range(.19,3.4),g.randf()*TAU,g.randf_range(.018,.055)])
var rays
var drift=Vector3(.91,0,.41)
var crosswind=Vector3(-.41,0,.91)
var last_air=0.
var last_scatter=0.
var lifts=0
var kicks=0
# Match the foliage shader's spatial phase and gust envelope.
func gust_at(p,t):
	var q=p-Vector3(115,0,-2)
	var u=t-.43*q.x-.19*q.z-.085*p.y
	var gust=smoothstep(-.38,.88,sin(u*1.58)+.31*sin(u*2.7+.8))
	return .13+.68*gust+(.18+.14*gust)*sin(3.9*u+.43*q.z)+.095*sin(6.2*u+q.x*.6)
var center_hit=Vector3.ZERO
var landing_at=-99.
var landing_pool := []
func release_pollen():
	# Keep a single set in motes. Both arrays reference the same records.
	if landing_pool.is_empty():
		for i in 32:
			var particle=motes[i][0].duplicate()
			scene.add_child(particle)
			var slot=[particle,Vector3.ZERO,i*.73,.036+.021*sin(i*9.),Vector3.ZERO,.035+.18*abs(cos(i*7.))]
			landing_pool.append(slot)
			motes.append(slot)
	for i in landing_pool.size():
		var radial=forward*cos(i*2.4)+across*sin(i*2.4)
		var start=center_hit+radial*(.14+.22*abs(sin(i*17.)))+Vector3.UP*.105
		var entry=landing_pool[i]
		entry[0].position=start
		entry[0].scale=Vector3.ONE*entry[3]*.001
		entry[0].visible=true
		entry[1]=start
		entry[4]=radial*.42
func animate_air(t):
	for sm in winds: sm.set_shader_parameter("phase",t)
	rays.set_shader_parameter("phase",t)
	var dt=clampf((t-last_air)*6./TAU,0.,.05)
	last_air=t
	var age_sec=t*6./TAU-landing_at
	for el in motes:
		var m=el[0]
		if el.size()==6 and age_sec>=1.62:
			if m.visible:m.hide()
			continue
		var a=t*(.28+el[3]*7.)+el[2]
		if el.size()==4:
			m.position=el[1]+Vector3(.24*sin(a),.12*cos(a*1.7+el[2]),.19*cos(a*.82))
			el.append(Vector3.ZERO)
		var w=gust_at(m.position,t)
		var eddy=sin(a*3.7+m.position.z)
		var flow=drift*(.027+.34*w)+crosswind*(.072*cos(a*2.)+.065*w*eddy)
		flow.y=.064*sin(a*2.+el[2])+.081*w*eddy-.012
		var delta_hit=m.position-center_hit
		var wave=age_sec-.145*delta_hit.length()
		if wave>0. and wave<.49:
			var pulse=sin(PI*minf(wave/.31,1.))+.37*sin(PI*clampf((wave-.24)/.25,0.,1.))
			flow+=(delta_hit.normalized()*1.42+Vector3.UP*1.25)*pulse*(1.-smoothstep(.22,1.1,delta_hit.length()))
		el[4]=el[4].lerp(flow,1.-exp(-dt*6.))
		m.position+=el[4]*dt
		m.scale=Vector3.ONE*el[3]*(.86+.14*sin(a*3.))
		if el.size()==6:
			m.scale*=.001+.999*smoothstep(el[5],el[5]+.11,age_sec)*(1.-smoothstep(.57,1.34+.27*sin(a),age_sec))
var forward=Vector3(2,0,-1).normalized()
var across=Vector3(1,0,2).normalized()
var lights=[]
var litter=[]
func route(t):
	var u=t-4.
	var x=-.435+.352*min(u,0.)+.386*smoothstep(.04,1.18,u)+.198*smoothstep(1.12,1.69,u)+.37*smoothstep(1.57,2.28,u)
	var after=max(u-2.28,0.)
	var p=Vector3(115,0,-2)+forward*x-across*.62+Vector3(.53,0,-.848)*after*.352
	p.y=opening.get_node("Terrain").data.get_height(p)+.03
	return p
func litter_layout():
	var layout=[]
	for i in 92:
		var p=route(randf_range(-.8,12.5))+across*randf_range(-.34,.34)
		if i%3!=0:
			var side=-1. if i%2==0 else 1.
			p+=across*side*(.48+.14*sin(13.31*i))
		p.y=soil_y(p)+randf_range(.001,.003)
		var col=[Color("#d08725"),Color("#ae5223"),Color("#e5b03c"),Color("#a06922")].pick_random()
		layout.append([p,col,randf()*TAU,randf_range(.61,1.1),randf_range(.25,.52),randf_range(.07,.25)])
	return layout
func add_litter(lm,layout=null):
	if layout==null:layout=litter_layout()
	for plan in layout:
		if batch_due():await next_batch
		var p=plan[0]
		var col=plan[1]
		var st=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		autumn(st,Vector3.ZERO,Vector3(0,0,.077),Vector3(.036,0,0),col)
		st.generate_tangents()
		var m=MeshInstance3D.new()
		m.mesh=st.commit()
		m.material_override=lm
		scene.add_child(m)
		m.position=p
		m.rotation.y=plan[2]
		m.scale=Vector3.ONE*plan[3]
		litter.append([m,p,-1.,Vector3.ZERO,plan[4],plan[5],m.rotation.y])
	# Dry leaves caught in the grass at the trail edge.
	for j in 9:
		var leaf=litter[j][0].duplicate()
		scene.add_child(leaf)
		var angle=j*2.4
		var pt=Vector3(115,0,-2)+forward*(.75+.36*cos(angle))+across*(-.78+.32*sin(angle))
		pt.y=soil_y(pt)+.003
		leaf.position=pt
		leaf.rotation.y=angle
		litter.append([leaf,pt,-1.,Vector3.ZERO,.39+.094*sin(j*5.),.17,angle])
# Petals shed by the lower branches settle among the old leaves.
# Each one shares the wake, landing pulse and gust response of the duff.
func petal_drift() -> void:
	var breeze=RandomNumberGenerator.new()
	breeze.seed=75031
	var flower=SurfaceTool.new()
	flower.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 7:
		var t_=row/6.
		var width=.015*pow(maxf(.002,sin(PI*t_)),.55)*(.44+.87*t_)
		for col in 5:
			var x=col*.5-1.
			var z=.047*(t_-.5)-.005*t_*t_*(1.-absf(x))
			var y=.002+.005*x*x+.009*pow(2.*t_-1.,2.)
			flower.set_normal(Vector3(-.44*x,1.,.56-1.12*t_).normalized())
			flower.set_color(Color(.94,.19,.34).lerp(Color(1.,.69,.72),t_))
			flower.add_vertex(Vector3(x*width,y,z))
			if row and col:
				for k in [-6,-5,0,-6,0,-1]:flower.add_index(row*5+col+k)
	var petal=flower.commit()
	var satin=StandardMaterial3D.new()
	satin.vertex_color_use_as_albedo=true
	satin.cull_mode=BaseMaterial3D.CULL_DISABLED
	satin.roughness=.69
	satin.backlight_enabled=true
	satin.backlight=Color(.74,.23,.19)
	petal.surface_set_material(0,satin)
	for i in 83:
		var centre=[-5.1,-3.8,-1.45,.91,2.58,3.27,5.8][i%7]
		var along=centre+breeze.randfn(0.,.58)
		if absf(along)<.46:continue
		var side=[1.,1.,-1.,1.,-1.,-1.,1.][i%7]
		var verge=side*breeze.randf_range(.19,1.15)
		var p=BASE_PT+forward*along+across*(trail_bend(along)+verge-.62)
		p.y=soil_y(p)+.002
		var m=install(petal,satin)
		m.position=p
		m.rotation.y=breeze.randf_range(-PI,PI)
		m.scale=Vector3.ONE*breeze.randf_range(.66,1.43)
		litter.append([m,p,-1.,Vector3.ZERO,breeze.randf_range(.49,.86),breeze.randf_range(.13,.32),m.rotation.y])

func scatter(t,feet):
	var dt=clampf(t-last_scatter,0.,.05)
	last_scatter=t
	var motion=opening.runner.global_position-wake
	motion.y=0.
	var passing=motion.length_squared()>.00012
	var heading=motion.normalized() if passing else forward*travel
	for i in litter.size():
		var e=litter[i]
		var m=e[0]
		if e.size()==7: e.append_array([0.,false,0.,0.])
		var w=gust_at(m.position,t*TAU/6.-.11*(1.+cos(i*6.9)))
		var seed_=sin(i*71.42)*.5+.5
		var loose=seed_>.54 and sin(i*17.32+floor(t/3.8)*4.18)>.53
		var speed=maxf(0.,w-.57)
		if e[2]<0.:
			var launch=Vector3.ZERO
			var kicked=false
			for f in feet:
				var v=m.position-f
				v.y=0.
				if passing and v.length()<.17 and abs(f.y-m.position.y)<.127 and t>e[9]:
					launch=(v.normalized()*.59+heading*.85)
					kicked=true
					break
			var outward=m.position-center_hit
			outward.y=0.
			var radius=outward.length()
			var arrival=landing_at+.145*radius+.075*seed_
			var tossed=not kicked and radius<.67 and t>=arrival and t-dt<arrival and t>e[9]
			if tossed:
				launch=outward.normalized()*(.48+.57*seed_)+drift*.16
			if not tossed and not kicked and loose and w>1.12-.26*seed_+.115*sin(i*5.32) and t>e[7] and not e[8]:
				launch=drift*(.34+.41*seed_)+crosswind*.19*cos(i*8.)
			if launch!=Vector3.ZERO:
				e[2]=t
				e[1]=m.position
				e[3]=launch*e[4]
				e[10]=e[5] if kicked else .042+.119*seed_*seed_
				if tossed: e[10]=(.12+.19*seed_)*(1.-smoothstep(.36,.83,radius))
				e[8]=true
				if kicked: kicks+=1
				else: lifts+=1
			else:
				e[6]+=dt*speed*.43*sin(i*9.)
				m.rotation=Vector3(.09*speed*sin(t*10.+i),e[6],.14*speed*cos(i+t*8.))
				if w<.32: e[8]=false
				continue
		var u=clampf((t-e[2])/e[4],0.,1.)
		var lift=4.*u*(1.-u)
		e[3]+=drift*dt*w*.46*lift
		var next=e[1]+e[3]*(1.-pow(1.-u,1.6))+crosswind*(.043*sin(i+u*TAU)*lift)
		var normal=forward.rotated(Vector3.UP,opening.trail.SKEW)
		var line=(e[1]-opening.trail.SADDLE).dot(normal)
		var dest=(next-opening.trail.SADDLE).dot(normal)
		if abs(line)>.32 and sign(line)*dest<.32: next+=normal*(sign(line)*.32-dest)
		next.y=soil_y(next)+.002+lift*e[10]
		m.position=next
		var turn=(1.1+seed_*2.8)*sign(sin(i+1.))
		m.rotation=Vector3(sin(u*TAU)*.93,e[6]+turn*smoothstep(0.,1.,u),sin(u*PI)*1.24)
		if u>=1.:
			e[6]+=turn
			e[2]=-1.
			e[7]=t+2.+seed_*2.
			e[9]=t+.7

func golden():
	var env=forest_env
	var sun=scene.get_node("Sun")
	env.ambient_light_color=Color("#8ac7e4")
	env.ambient_light_energy=.71
	env.fog_density=.010
	env.fog_light_color=Color("#93adac")
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.tonemap_white=4.6
	env.fog_mode=Environment.FOG_MODE_DEPTH
	env.fog_depth_begin=3.8
	env.fog_depth_end=33.
	env.fog_depth_curve=1.48
	env.fog_density=.69
	env.fog_light_color=Color("#b1cddb")
	env.fog_light_energy=.86
	env.fog_sun_scatter=.19
	env.fog_sky_affect=.56
	env.adjustment_enabled=true
	env.adjustment_contrast=1.08
	env.adjustment_saturation=1.006
	var curve=Gradient.new()
	curve.offsets=PackedFloat32Array([0.,.14,.33,.54,.78,1.])
	curve.colors=PackedColorArray([Color("#050c12"),Color("#152738"),Color("#455052"),Color("#928e88"),Color("#dbcfca"),Color("#fffbf2")])
	var lut=GradientTexture1D.new()
	lut.gradient=curve
	env.adjustment_color_correction=lut
	sun.rotation=Vector3(-1.04,-.524,0)
	sun.light_energy=3.14
	sun.light_color=Color("#ffe4b9")
	sun.directional_shadow_max_distance=24.
	sun.directional_shadow_split_1=.24
	sun.shadow_bias=.035
	sun.shadow_normal_bias=.65
	sun.shadow_blur=3.3
	for pair in lights: pair[0].light_energy*=.42

	var center=Vector3(115,0,-2)-across*.62
	for v in [[.05,.18,23.,6.],[-1.1,-.45,17.,3.], [2.3,.1,25.,4.]]:
		var spot=SpotLight3D.new()
		scene.add_child(spot)
		var focus=center+forward*v[0]+across*v[1]
		spot.position=focus+Vector3(-1.4,3.3,1.38)
		spot.look_at(focus)
		spot.spot_range=7.
		spot.spot_angle=v[2]
		spot.spot_angle_attenuation=2.
		spot.spot_attenuation=.55
		spot.light_energy=v[3]*.36
		spot.light_color=Color("#ffdfaa")
		spot.shadow_enabled=true
		spot.shadow_blur=2.
		spot.shadow_bias=.025

var maps={}
var _decoder := Thread.new()

static func _decode_map(file: String) -> Image:
	var image := Image.new()
	var data := FileAccess.get_file_as_bytes(file)
	var result := image.load_webp_from_buffer(data) if file.ends_with(".webp") else image.load_png_from_buffer(data)
	if result != OK:
		push_error("Cannot decode woodland map " + file)
		return null
	image.generate_mipmaps()
	return image

func _exit_tree() -> void:
	if _decoder.is_started():
		_decoder.wait_to_finish()

# Only image decoding and mip generation run off the main thread. Publish
# finished textures one at a time on the same thread as the scene tree.
func _prepare_textures() -> void:
	var files := [_compact_map_path(dir+"moss/Velvet.png")]
	for id in ["bark","moss","trail","litter","stone"]:
		for key in (["B","N"] if id=="stone" else ["B","N","ORM"]):
			files.append(_map_path(id,key))
	for file in files:
		if _decoder.start(_decode_map.bind(file)) != OK:
			return # _texture() retains the direct-load path.
		await next_batch
		while _decoder.is_alive():
			await next_batch
		var image: Image = _decoder.wait_to_finish()
		maps[file] = ImageTexture.create_from_image(image)
		await next_batch

func _map_path(id,key):
	var path: String = dir+"surfaces/"+id+"_"+key+".png"
	# The compact export retains the original PNG for this map.
	if id == "bark" and key == "N":
		return path
	return _compact_map_path(path)

func _compact_map_path(path: String) -> String:
	if OS.has_feature("compact"):
		var webp := path.get_basename() + ".webp"
		if FileAccess.file_exists(webp):
			return webp
	return path

func _texture(file):
	if not maps.has(file):
		maps[file]=ImageTexture.create_from_image(_decode_map(file))
	return maps[file]

func tex(id,key):
	return _texture(_map_path(id,key))

var grove_rng=RandomNumberGenerator.new()
var view_axis=Vector3(.419,0,-.908)
var side_axis=Vector3(.908,0,.419)
func grove_pt(x,z):
	var p=Vector3(115,0,-2)-across*.62+side_axis*x+view_axis*z
	var h=opening.get_node("Terrain").data.get_height(p)
	p.y=h if is_finite(h) else 0.
	return p

func grove():
	var tree_finish=ShaderMaterial.new()
	tree_finish.shader=Shader.new()
	tree_finish.shader.code="""shader_type spatial;
render_mode cull_disabled;
varying vec3 pos;
varying float slope;
uniform sampler2D bark_grain:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
float rand2(vec2 p){
 vec3 a=fract(p.xyx*vec3(.1031,.103,.0973));
 a+=dot(a,a.yzx+33.33);
 return fract((a.x+a.y)*a.z);
}
float grain(vec2 p){
 vec2 i=floor(p),u=fract(p);
 u=u*u*(3.-2.*u);
 return mix(mix(rand2(i),rand2(i+vec2(1,0)),u.x),mix(rand2(i+vec2(0,1)),rand2(i+1.),u.x),u.y);
}
void vertex(){
 pos=VERTEX;
 slope=NORMAL.y;
 float angle=atan(pos.z,pos.x);
 float strand=angle*14.+1.3*sin(3.*angle+pos.y*2.3)+.71*sin(6.*angle-pos.y*4.2);
 float height=smoothstep(.17,.66,pos.y)*(1.-smoothstep(1.7,2.8,pos.y));
 float rib=.011*sin(5.*angle+pos.y*1.4)+.014*cos(strand)-.016*pow(.5+.5*sin(2.*strand),4.);
 VERTEX+=NORMAL*rib*height;
}
vec3 rock_palette(float hue){return mix(vec3(.043,.088,.012),vec3(.331,.355,.038),clamp(hue,0.,1.));}
uniform sampler2D nap_map:repeat_enable,filter_linear_mipmap;
vec4 nap_sample(vec3 q){
 vec2 st=q.xz+q.y*vec2(.47,.81);
 return mix(texture(nap_map,st*1.95),texture(nap_map,q.zy*1.67+q.x*vec2(-1.28,1.45)),.43);
}
vec3 coat_color(vec4 texel,float lightness){
 float g=.08+.51*texel.b+.26*lightness;
 vec3 c=rock_palette(g);
 return c*(.79+.30*texel.a)+vec3(.014,.015,.002)*smoothstep(.55,.94,texel.a);
}

void fragment(){
 float a=UV.x*TAU;
 float heading=atan(pos.z,pos.x);
 float axial=heading*2.546479+pos.y*.24+.41*sin(heading*3.+pos.y*1.8)+.24*sin(heading*7.-pos.y*2.7);

 float y=UV.y;
 float root=COLOR.b;
 float phase=dot(pos,vec3(2.7,.84,1.9));
 vec2 g=vec2(pos.x+pos.z*.75,pos.y-pos.z*.67);
 float slow=grain(g*3.2);
 float rough=grain(g*27.);
 float dust=grain(g*91.);
 float warp=.031*sin(a*3.+y*3.)+.014*sin(a*6.-y*6.)+.012*(slow-.5)+.006*sin(y*17.+a*2.);
 vec2 ring=vec2((UV.x-.616)*3.36,y-.731);
 ring.x+=.026*sin(ring.y*13.);
 float knot=length(ring*vec2(1.,.81))+.006*(rough-.5);
 vec3 eye=pos-vec3(-.65,1.08,-.16);
 knot=length(vec2(dot(eye.xz,vec2(.24,-.97)),eye.y*.69))+.009*rough;
 float strength=(1.-smoothstep(.043,.157,knot))*smoothstep(.12,.45,-pos.x);
 float flow=mix(4.7*pos.x+3.65*pos.z+.51*sin(pos.y*3.6)+.22*slow,axial+.25*slow,root);
 float anchored=(1.-smoothstep(.80,1.37,length(pos.xz)))*(1.-smoothstep(1.60,2.53,pos.y));
 float local=axial+.17*slow+.048*rough;
 float circle=heading*2.546479;
 vec2 stripe=vec2(local,pos.y*.86);
 float streak=grain(stripe*vec2(9.,6.));
 float chips=grain(stripe*vec2(21.,17.));
 float fine=grain(stripe*vec2(56.,32.));
 float fork=grain(stripe*vec2(3.,4.));
 local+=.17*fork+.048*streak+.018*chips;
 float furrow=abs(fract(local)-.5);
 float splinter=sin(6.283*(local*4.+.18*slow+.082*rough));

 float wave=flow+.085*sin(phase*4.+flow*6.283)+.064*rough;
 float valley=abs(fract(wave)-.5);
 float cut=(1.-smoothstep(.008,.102,valley))*(.35+.65*smoothstep(.12,.6,slow));
 float lip=exp(-abs(valley-.132)*17.);
 float fibre=sin(6.283*(wave*3.+.23*slow+.12*sin(y*14.)))*(1.-smoothstep(.025,.15,fwidth(flow)));
 float rootline=(1.-smoothstep(.008,.121,furrow))*(.36+.56*slow);
 cut=mix(cut,rootline,anchored);
 lip=mix(lip,exp(-abs(furrow-.162)*14.),anchored);
 fibre=mix(fibre,splinter,anchored);
 float value=.22+.32*mix(COLOR.r,.55,anchored)+.31*slow+.115*rough+.052*fibre+.065*dust+.105*lip-.232*cut;
 value=mix(value,.24+.29*smoothstep(.015,.09,knot)+.095*sin(knot*175.+1.)+.056*rough,strength);
 float small=abs(fract(2.*local+fork*.63+.09*rough)-.5);
 float crack=(1.-smoothstep(.013,.085,small))*smoothstep(.35,.69,streak);
 float relief=(.54*streak+.26*chips+.2*fine-.5);
 value+=.34*relief-.113*crack+.056*exp(-abs(small-.091)*24.);
 float bump=.009*(lip-cut)+.003*relief-.0025*crack;
 vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
 vec3 u=cross(dy,NORMAL),v=cross(NORMAL,dx);
 float det=dot(dx,u);
 vec3 grad=sign(det)*(dFdx(bump)*u+dFdy(bump)*v)/max(abs(det),1e-9);
 NORMAL=normalize(NORMAL-.64*grad/(1.+length(grad)));
 vec3 bark=mix(vec3(.067,.019,.012),vec3(.42,.17,.074),smoothstep(.015,1.,value));
 bark+=vec3(.066,.036,.012)*max(0.,fibre)*.36;
 float organic=grain(g*8.)*.36+rough*.19+dust*.11+slow*.34;
 float moss=smoothstep(.642,.79,organic+.15*slope+.052*root-.04*COLOR.r)*(1.-smoothstep(.08,.71,pos.y));
 vec4 pile_tex=nap_sample(pos); vec3 velvet=coat_color(pile_tex,.19+.35*organic);
 vec3 col=mix(bark,velvet*(.77+.34*dust),moss*smoothstep(.19,.65,pile_tex.b))*mix(.59,1.,smoothstep(-.03,.32,pos.y));
 // Break up the crosswise grain on sweeping branches.
 float limb=smoothstep(1.52,2.4,pos.y)*smoothstep(.18,.93,length(pos.xz));
 float grain_axis=pos.y-.46*length(pos.xz)-.28*pow(length(pos.xz),2.);
 float streaks=grain(vec2(grain_axis*13.,pos.x*1.3+pos.z*1.7)+slow*.48);
 col=mix(col,mix(vec3(.123,.045,.022),vec3(.36,.15,.066),.27*rough+.36*slow+.37*streaks),limb*.94);
 float ridge=sin(TAU*(local+.16*fork));
 float seam=abs(fract(local*.50+.21*slow+.18*root)-.5);
 float valleyAO=(1.-smoothstep(.01,.115,seam))*(1.-smoothstep(.45,1.65,pos.y));
 col*=1.-.24*valleyAO;
 col+=vec3(.046,.023,.009)*smoothstep(.65,.94,streak)*smoothstep(.29,.62,slow);
 float shade=smoothstep(.07,.47,pos.y+.13*slow);
 col*=.87+.14*shade+.07*ridge-.144*cut+.105*lip;
 float lichen=smoothstep(.54,.82,organic*.61+.32*pile_tex.b+.18*slope+.045*root)*(1.-smoothstep(.14,.86,pos.y));
 col=mix(col,velvet*.83,lichen*.91);
 // Mid-scale, flowing channels with finer irregular grain relief.
 float reach=length(pos.xz);
 float root_region=(1.-smoothstep(.18,.72,pos.y))*smoothstep(.45,.88,reach);
 float column=heading*2.228169+.216*sin(heading*3.+pos.y*2.3)+.115*sin(6.*heading-pos.y*4.2);
 float branchline=grain_axis*4.7+pos.z*2.9+pos.x*1.73+.29*slow;
 float current=column+.19*slow+.053*rough;
 float collar=smoothstep(1.31,2.04,pos.y);
 float branch_wood=grain(vec2(pos.y*8.7-3.24*reach+1.18*slow,pos.x+pos.z*1.6));
 float channel=abs(fract(current)-.5);
 vec2 stream=vec2(column*.105,pos.y*.44+.37*reach);
 vec3 grain_sample=texture(bark_grain,stream).rgb;
 float tint=smoothstep(.014,.22,grain_sample.r);
 float pocket=(1.-smoothstep(.012,.156,channel))*(.47+.53*streak);
 float edgeglow=exp(-abs(channel-.182)*19.);
 vec3 honey=mix(vec3(.064,.023,.014),vec3(.328,.141,.054),.19*streak+.37*slow+.44*tint);
 honey*=.87+.18*tint-.55*pocket+.18*edgeglow;
 honey=mix(honey,mix(vec3(.058,.021,.013),vec3(.285,.114,.05),.41*branch_wood+.18*tint+.28*slow+.13*rough),collar);
 float ridges=mix(.013*(edgeglow*.45-pocket),.007*branch_wood,collar)+.0036*tint+.0011*chips;
 vec3 relief_grad=sign(det)*(dFdx(ridges)*u+dFdy(ridges)*v)/max(abs(det),1e-9);
 NORMAL=normalize(NORMAL-.86*relief_grad/(1.+length(relief_grad)));
 honey*=mix(.85,1.16,smoothstep(.12,.84,tint));
 col=mix(col,honey,.76*(1.-strength*.74));
 float stain=smoothstep(.43,.73,.54*organic+.21*pile_tex.b+.18*max(slope,0.)+.14*root_region);
 col=mix(col,velvet*.72,stain*(1.-smoothstep(.19,.79,pos.y)));
 col*=.51+.49*smoothstep(-.035,.28,pos.y);
 ALBEDO=col;
 EMISSION=col*vec3(.083,.061,.041);
 ROUGHNESS=.76+.18*moss;
 SPECULAR=.19;
}
"""
	tree_finish.set_shader_parameter("nap_map",nap_atlas())
	tree_finish.set_shader_parameter("bark_grain",tex("bark","B"))
	var tree_index=0
	grove_rng.seed=127
	var up=Vector3.UP
	for entry in [[2.96,1.,.41,-1.],[-2.98,2.6,.29,1.],[3.54,5.35,.23,-1.],[-2.12,6.6,.44,1.],[2.65,9.6,.2,-1.],[-1.96,11.3,.16,1.],[3.4,13.1,.34,-1.]]:
		if batch_due():await next_batch
		var p=grove_pt(entry[0],entry[1])
		p.y+=bank_height(p)*.53
		var r=entry[2]
		var x=(side_axis*entry[3]).rotated(up,0. if entry[1]<1. else sin(entry[1]*1.7)*1.28)
		var f=view_axis
		var elbow=p+up*(1.15+r+(.0 if entry[1]<1. else .64+.57*cos(entry[1]*2.)))+x*.15
		var bend=elbow+up*.94+x*(r*1.34)
		var tip=bend+up*3.7-x*.52
		var fork=elbow+up*.56+x*.74+f*.21
		var end=fork+x*1.38+up*.78
		# The artist's sculpt replaces the old scaffold in full. Continue
		# its original random stream for seedlings around the frozen roots.
		for j in 12*3+8*2:
			grove_rng.randf()
		await grow_crown(tree_index,p,x,f,elbow,bend,tip,fork,end)
		if batch_due():await next_batch
		var timber=await organic_mesh(tree_index)
		var tree_obj=install(timber,tree_finish)
		tree_obj.position=p
		tree_obj.name="Timber"+str(tree_index)
		if batch_due():await next_batch
		dress(tree_obj,tree_index)
		tree_index+=1
	for e in [[-1.79,-.98,.81],[1.52,-1.07,.92],[2.12,-.46,.53],[-2.,.38,.58],[1.92,1.9,.65],[-2.28,2.73,.43],[2.1,3.9,.95],[-2.47,5.,.58],[1.8,6.4,.83]]:
		for j in 7:
			var q=grove_pt(e[0]+grove_rng.randf_range(-.3,.3),e[1]+grove_rng.randf_range(-.44,.44))
			var size=e[2]*grove_rng.randf_range(.46,1.19)
			place_plant(scene,1,q.x,q.y-.035,q.z,j*2.4,Vector3.ONE*size)
		if e[1]>1.:
			var q=grove_pt(e[0]*1.28,e[1])
			place_plant(scene,2,q.x,q.y-.07,q.z,1.1,Vector3.ONE*e[2]*1.3)
var litter_rng=RandomNumberGenerator.new()
var floor_batch=SurfaceTool.new()
func rr(a,b):
	return litter_rng.randf_range(a,b)
func face(a,b,c,col):
	var n=(c-a).cross(b-a).normalized()
	for v in [a,b,c]:
		floor_batch.set_color(col.srgb_to_linear())
		floor_batch.set_normal(n)
		floor_batch.add_vertex(v)

var fungi=[]
var serial=0
func fungus(p,h):
	story_cap(p,h)
	serial+=1
	for unused in 4: rr(0,1)

var leafmat
func autumn(st,p,v,w,col):
	var grid=[]
	var seedval=col.r*27.+p.x*.24
	var span=v.length()
	var side=w.normalized()*maxf(w.length(),span*(.43+.10*cos(seedval)))
	var over_ground=p.length()>2.
	var ground_y=soil_y(p) if over_ground else 0.
	for i in 17:
		var t=i/16.
		var row=[]
		for j in 7:
			var a=j/3.-1.
			var curve=pow(maxf(.0001,sin(PI*t)),.67)*(1.14-.33*t+.064*sin(5.*PI*t+seedval)+.06*sin(22.*t+a)*sin(seedval)+.027*cos(41.*t))
			var lift=.24*a*a*curve+.26*pow(t*2.-1.,2.)+.14*sin(t*4.+seedval)*a*curve
			var pt=p+v*(2.*t-1.)+side*(a*curve+.19*sin(PI*t)*sin(seedval))+Vector3.UP*lift*span
			if over_ground:pt.y+=soil_y(pt)-ground_y
			var normal=(Vector3.UP-side.normalized()*(a*.57+.16*sin(t*4.+seedval))-v.normalized()*(t-.5)*.86).normalized()
			row.append([pt,Vector2(a,t),normal])
			if i and j:
				for u in [grid[i-1][j-1],row[j-1],row[j],grid[i-1][j-1],row[j],grid[i-1][j]]:
					st.set_uv(u[1])
					st.set_color(col)
					st.set_normal(u[2])
					st.add_vertex(u[0])
		grid.append(row)
	# Petiole travels with both static and wind-driven blades.
	var heel=p-v+Vector3.UP*.26*span
	var end=heel-v*.32+side*.094-Vector3.UP*.05*span
	for q in [heel+side*.053,heel-side*.053,end-side*.026,end-side*.026,end+side*.026,heel+side*.053]:
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(.5,.11))
		st.set_color(col.darkened(.34))
		st.add_vertex(q)
func leaf_material():
	var m=ShaderMaterial.new()
	m.shader=Shader.new()
	m.shader.code="""shader_type spatial;
render_mode cull_disabled;
uniform float phase;
uniform sampler2D bed:filter_linear,repeat_disable;
void vertex(){
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 vec2 map_uv=(p.xz-vec2(112.,-8.))/vec2(7.,9.);
 float level=textureLod(bed,map_uv,0.).r;
 VERTEX.y+=max(0.,level-p.y)*.99;
 VERTEX.y+=pow(UV.y,3.)*.005*(.5+.5*sin(3.8*phase+dot(p.xz,vec2(3.,2.))));
}
void fragment(){
 float u=abs(UV.x);
 float t=UV.y;
 float rib=1.-smoothstep(.009,.058+fwidth(u),u);
 float wave=fract((t-.254*u-.092*u*u)*6.2+.06*sin(t*18.));
 float veins=(1.-smoothstep(.01,.058+fwidth(t),abs(wave-.5)))*(1.-smoothstep(.6,.94,u));
 vec3 dye=pow(COLOR.rgb,vec3(2.1));
 float amber=smoothstep(.29,.65,COLOR.g);
 float shade=.5+.5*cos(11.*t+2.*u+COLOR.r*7.);
 float grain=.5+.5*sin(48.*t+8.*sin(14.*u))*cos(23.*u+7.*t);
 dye=mix(dye*vec3(.71,.52,.51),vec3(.46,.075,.014),.44*(1.-amber));
 dye*=.85+.12*shade+.11*grain;
 dye=mix(dye,vec3(.25,.048,.008),.29*smoothstep(.66,1.,u+.1*grain));

 ALBEDO=dye*(.7+.44*t+.082*sin(14.*u+8.*t))+vec3(.22,.113,.037)*(.87*rib+.42*veins+.38*smoothstep(.89,1.,u));
 ROUGHNESS=.74;
 BACKLIGHT=ALBEDO*.37;
}"""
	m.set_shader_parameter("bed",bed_map)
	winds.append(m)
	return m

func moss_form():
	var sphere=SphereMesh.new()
	sphere.radial_segments=32
	sphere.rings=16
	var arr=sphere.get_mesh_arrays()
	var points=arr[Mesh.ARRAY_VERTEX]
	for i in points.size():
		var p=points[i]
		var wave=sin(16.*p.x+cos(12.*p.z))*.16+.11*cos(21.*p.z-4.*p.x)+.055*sin(47.*p.x+31.*p.z)
		points[i]=p*(1.+wave*.48)
	arr[Mesh.ARRAY_VERTEX]=points
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return mesh

func floor_detail():
	litter_rng.seed=322
	floor_batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	var carpet=shape_lib.new()
	for e in [[1.56,.5],[1.34,.22],[1.65,1.03],[1.92,1.19],[1.14,.85],[.92,-1.18],[-.72,-.38],[-1.16,1.36],[1.07,2.34],[-.83,3.25],[1.14,4.52]]:
		var pads=[]
		for j in 22:
			var radius=rr(.042,.193)
			var pt=grove_pt(e[0]+rr(-.26,.26),e[1]+rr(-.2,.2))
			var thick=rr(.56,.96)
			var a=rr(0,TAU)
			pt.y=soil_y(pt)-radius*.12
			pads.append([pt,radius*Vector3(1.04,.41*thick,.86),a])

		for j in 6:
			var pt=grove_pt(e[0]+rr(-.38,.38),e[1]+rr(-.25,.25))
			var r=rr(.085,.194)
			stonelet(pt,r*.61,rr(0,TAU))
	if building:await next_batch
	load_bed("Soil")
	for e in [[.87,-1.24,.165],[1.18,.62,.208],[1.57,1.2,.168],[-.86,.08,.137],[-1.21,1.78,.197],[.85,2.56,.142],[-.87,4.13,.19]]:
		if batch_due():await next_batch
		for off in [[0.,0.,1.],[-.134,.044,.65],[.12,-.06,.74],[-.053,-.109,.43]]:
			fungus(grove_pt(e[0]+off[0],e[1]+off[1])+Vector3.UP*.044,e[2]*off[2])
	var curled=SurfaceTool.new()
	curled.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 115:
		if batch_due():await next_batch
		var x=rr(-1.24,1.35)
		var z=rr(-1.75,4.75)
		var p=grove_pt(x,z)+Vector3.UP*.027
		p.y=soil_y(p)+.002
		var r=rr(.025,.105)
		stonelet(p,r*.49,rr(0,TAU))
		var d=side_axis.rotated(Vector3.UP,rr(0,TAU))*rr(.036,.107)
		var w=d.cross(Vector3.UP)*rr(.14,.36)
		var gold=Color("#94512d").lerp(Color("#e7a944"),rr(0.,1.))
		for u in 5:ground_shade(p+d*(.82+.21*u),d.length()*.5,.37)
		autumn(curled,p+d*1.21,d*.76,w,gold)
	bed_map=ImageTexture.create_from_image(bed_img)
	if batch_due():await next_batch
	curled.generate_tangents()
	var fallen=MeshInstance3D.new()
	fallen.mesh=curled.commit()
	fallen.material_override=leaf_material()
	scene.add_child(fallen)
	for j in 28:
		if batch_due():await next_batch
		var p=grove_pt(rr(-1.2,1.35),rr(-1.55,4.45))+Vector3.UP*.036
		p.y=soil_y(p)+.002
		if j==0: p=grove_pt(.12,-1.14)+Vector3.UP*.036
		var d=side_axis.rotated(Vector3.UP,rr(-1.3,1.3))*rr(.18,.49)
		var bend=d.cross(Vector3.UP)*rr(.13,.33)
		var knot=p+d*.52+Vector3.UP*.009
		if (p-grove_pt(0.,0.)).dot(view_axis)<1.45:make_stick(p,d,bend,j)
	if building:await next_batch
	load(dir+"heartwood/windfall.gd").new().build(self)
	if batch_due():await next_batch
	finish_debris()
	shadow_img.generate_mipmaps()
	soil.set_shader_parameter("contact_tex",ImageTexture.create_from_image(shadow_img))

var grass_models=[]
func live_material(_grass):
	var mat=ShaderMaterial.new()
	mat.shader=Shader.new()
	var shared=LEAF_WIND
	mat.shader.code=shared+"""
varying vec3 local_pos;
void vertex(){
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 local_pos=VERTEX;
 float tip=clamp(VERTEX.y*3.2,0.,1.);
 float gust=breeze(p,phase);
 vec3 shift=vec3(.91,-.19*gust,.41)*gust*tip*tip*.104;
 shift+=parting(p,.87*smoothstep(0.,.39,VERTEX.y));
 VERTEX+=inverse(mat3(MODEL_MATRIX))*shift;
}
void fragment(){
 float t=clamp(UV.y,0.,1.);
 float x=abs(UV.x*2.-1.);
 float edge=smoothstep(.70,1.,x);
 float rib=exp(-x*18.);
 float grain=cos(UV.x*67.+1.4*sin(8.*t))*(1.-smoothstep(.01,.08,fwidth(UV.x)));
 vec3 c=mix(vec3(.043,.078,.014),vec3(.328,.424,.074),smoothstep(.02,.77,t));
 c=mix(c,vec3(.73,.59,.129),.68*smoothstep(.61,1.,t));
 c*=COLOR.rgb*(.94+.10*edge+.06*grain);
 c+=vec3(.052,.043,.008)*(rib+.35*edge)*t;
 ALBEDO=c;
 BACKLIGHT=c*vec3(1.15,.86,.34);
 ROUGHNESS=.69;
 SPECULAR=.22;
 EMISSION=c*vec3(.29,.29,.14);
}
"""
	winds.append(mat)
	return mat

func prep_grass():
	for i in 8:
		var gen=load(dir+"understory/two_tuft6.gd").new()
		grass_models.append(gen.sedge(i))

func foliage_batch(mesh,poses,mat):
	if poses.is_empty(): return
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=mesh
	mm.instance_count=poses.size()
	for i in poses.size(): mm.set_instance_transform(i,poses[i])
	var obj=MultiMeshInstance3D.new()
	obj.multimesh=mm
	obj.material_override=mat
	scene.add_child(obj)

func branchwork():
	for k in range(1,4):
		var near=[]
		var distant=[]
		for tr in groups[k]:
			if tr.origin.distance_to(Vector3(115,2,-2))<10.:near.append(tr)
			else:distant.append(tr)
		groups[k]=distant
		foliage_batch(sprays[k],near,shrub_shader_lod)
	var fringe=[]
	for j in 18:
		var pt=grove_pt(-3.1-.68*sin(j*4.),-.38+j*.39)+Vector3.UP*(1.97+.45*cos(j*2.6))
		fringe.append(Transform3D(Basis(Vector3.UP,j*2.4).scaled(Vector3(.98,.69,.94)),pt))
	foliage_batch(sprays[2],fringe,shrub_shader_lod)
	var gen=RandomNumberGenerator.new()
	gen.seed=9172
	for e in [[-1.91,1.45,.71,.69,13],[-2.11,2.32,1.29,.52,9],[2.21,2.5,.91,.67,12],[-1.6,4.65,.67,.83,14],[1.74,5.42,1.44,.55,9],[-1.65,7.3,1.05,.66,13],[2.32,7.7,.88,.8,8],[-1.9,.13,.55,.52,7],[1.62,2.07,.42,.41,6],[1.94,2.36,.57,.34,7],[-1.36,1.89,.41,.46,7]]:
		var p=grove_pt(e[0]+.24*signf(e[0]),e[1])-Vector3.UP*.05
		var leafset=[]
		var canes=[]
		var habit=posmod(int(round(e[1]*10.))+int(e[0]*4.),3)
		var lean=side_axis*.20*sin(e[1]*4.27)+view_axis*.14*cos(e[0]*8.)
		var bias=side_axis*gen.randf_range(-.19,.19)+lean
		for j in e[4]:
			var angle=j*2.4+gen.randf_range(-.34,.34)
			var out=Vector3(cos(angle),0,sin(angle))
			var lateral=out.cross(Vector3.UP)
			var reach=gen.randf_range(.21,1.)
			var lobe=.5+.5*cos(angle*2.+e[1]*2.38)
			var gap=smoothstep(.38,.95,cos(angle+e[1]*4.66))
			var spread=out*reach*e[3]*[1.33,.94,1.09][habit]*(.87+.34*lobe-.25*gap)
			var h=e[2]*gen.randf_range(.83,1.27)*(1.14-reach*.43)
			h*=[.77,1.12,1.02][habit]*(.86+.31*lobe-.29*gap)
			h*=1.17+.063*sin(angle*3.+e[0])
			if j==1 or j==4:h*=1.09
			var a=p+spread*.18
			var b=a+spread*.21+Vector3.UP*h*.46
			var c=p+spread*.61+Vector3.UP*h*(.75+.16*lobe)+bias*.56+lateral*.087*sin(j*2.+e[0])
			var d=p+spread+Vector3.UP*h+bias*(1.+.41*lobe)
			canes.append([[a,b,c,d],[.017,.011,.007,.0038]])
			for k in 5:
				var u=.14+k*.185
				var foot=b.lerp(c,2.*u) if u<.5 else c.lerp(d,2.*u-1.)
				var axis=(out*.54+lateral*(-1. if k%2 else 1.)+Vector3.UP*gen.randf_range(.14,1.24)).normalized()
				var length_=gen.randf_range(.18,.38)*min(1.,e[2]+.25)
				var end=foot+axis*length_
				canes.append([[foot,end],[.005,.0031]])
				if (k==4 and j%3==0) or (k==2 and j%7==1 and e[1]<4.8):
					fruit_cluster(end,axis,j+int(e[1]*13)+k,canes)
				for z in 6:
					var stem=foot.lerp(end,z*.18)
					var v=axis.cross(Vector3.UP).normalized()*(-1. if z%2 else 1.)
					var direction=(v+axis*(.31+z*.18)+Vector3.UP*(gen.randf_range(-.76,.58)+.25*sin(j+z*2.1))).normalized()
					var size=gen.randf_range(.074,.139)*(1.-z*.041)*(.83+.22*lobe+.13*sin(e[1]*3.+k))
					var wide=direction.cross(Vector3.UP).normalized().rotated(direction,gen.randf_range(-.88,.88))
					var shade=gen.randf_range(.67,1.06)*(.52+u*.63)+.09*cos(angle*2.8+z)
					leafset.append([stem,direction,size*1.34,size*[.65,.555,.62][habit],Color("#164532").lerp(Color("#b8cf49"),clampf(shade-.245,0.,1.)),atan2(wide.z,wide.x)+z])
				if k==3 or (k==1 and j%4==0):gen.randf()
		if batch_due():await next_batch
		await bush_patch(leafset,p,canes)
	finish_fruit()

const LEAF_WIND = """shader_type spatial;
render_mode cull_disabled;
uniform float phase;
float breeze(vec3 p,float t){
 vec2 q=p.xz-vec2(115.,-2.);
 float u=t-dot(q,vec2(.43,.19))-.085*p.y;
 float gust=smoothstep(-.38,.88,sin(u*1.58)+.31*sin(u*2.7+.8));
 return .13+.68*gust+(.18+.14*gust)*sin(3.9*u+.43*q.y)+.095*sin(6.2*u+q.x*.6);
}

uniform vec3 shoe_a; uniform vec3 shoe_b;
uniform vec3 body_pos;
uniform vec3 wake_pos;
uniform vec3 branch_lag;
uniform vec3 palm_l; uniform vec3 palm_r; uniform vec3 elbow_l; uniform vec3 elbow_r;
uniform vec2 brush_strength;
uniform vec2 push_l;
uniform vec2 push_r;
vec2 brush_arm(vec3 p, vec3 elbow, vec3 palm, vec2 brush_dir) {
 vec3 arm=palm-elbow;
 float t=clamp(dot(p-elbow,arm)/max(.0001,dot(arm,arm)),0.,1.);
 vec3 offset=p-(elbow+t*arm);
 float weight=1.-smoothstep(.045,.32,length(offset));
 return brush_dir*weight*mix(.46,1.,t);
}
uniform vec3 hand_a;
uniform vec3 hand_b;
uniform vec3 impact;
uniform float age;
vec2 softdir(vec2 d){return d*inversesqrt(dot(d,d)+.021);}
vec3 parting(vec3 p,float flex){
 if(body_pos.x<50. || distance(p,body_pos)>2.15)return vec3(0.);
 vec3 d=p-body_pos;
 float h=smoothstep(-.33,.09,d.y)*(1.-smoothstep(.76,1.22,d.y));
 vec2 side=vec2(.61,.79);
 vec2 r=d.xz;
 vec2 outdir=softdir(r*.56+side*dot(side,r)*.94);
 vec2 push=outdir*(1.-smoothstep(.08,.67,length(r)))*h*.29;
 vec3 a=p-hand_a,b=p-hand_b;
 vec3 f=p-shoe_a,g=p-shoe_b;
 push+=.084*(softdir(a.xz)*(1.-smoothstep(.03,.43,length(a)))+softdir(b.xz)*(1.-smoothstep(.03,.43,length(b))));
 push+=.104*(softdir(f.xz)*(1.-smoothstep(.03,.47,length(f)))+softdir(g.xz)*(1.-smoothstep(.03,.47,length(g))));
 vec3 trail=p-wake_pos;
 push+=softdir(trail.xz)*.108*(1.-smoothstep(.12,.73,length(trail.xz)))*smoothstep(-.34,.05,trail.y)*(1.-smoothstep(.58,1.,trail.y));
 vec2 radial=p.xz-impact.xz;
 float radius=length(radial);
 float u=max(0.,age-radius*.175);
 float bend=sin(u*7.9)*exp(-u*3.05)*smoothstep(0.,.056,u);
 float ripple=bend*(1.-smoothstep(.49,1.78,radius))*(1.-smoothstep(.38,1.32,p.y-impact.y));
 push+=softdir(radial)*.36*ripple;
 // Sustained brush as the body moves past, followed by a small reverse swing.
 push+=brush_strength.x*brush_arm(p,elbow_l,palm_l,push_l)+brush_strength.y*brush_arm(p,elbow_r,palm_r,push_r);
 vec3 lag=p-branch_lag;
 float near_step=smoothstep(.16,.45,age)*(1.-smoothstep(1.4,2.1,length(d)));
 float reach=(1.-smoothstep(.23,1.16,length(trail.xz)))*smoothstep(-.19,.12,trail.y)*(1.-smoothstep(.7,1.15,trail.y));
 float release_weight=(1.-smoothstep(.19,1.16,length(lag.xz)))*smoothstep(-.19,.12,lag.y)*(1.-smoothstep(.7,1.15,lag.y));
 push+=near_step*(.255*reach*softdir(trail.xz)-.105*release_weight*softdir(lag.xz));
 float len=length(push);
 push*=.43/(.43+len*.64);
 return vec3(push.x,-.46*length(push)*smoothstep(.015,.22,p.y),push.y)*flex;
}

"""

var fruits=[[],[],[]]
func fruit_cluster(tip,axis,index,canes):
	var base=tip+axis*.026-Vector3.UP*.022
	canes.append([[tip,base],[.004,.0035]])
	for i in range(3+absi(index)%4):
		var a=index+i*2.4
		var offset=Vector3(cos(a),0,sin(a))*(.032+.006*sin(index)) if i>0 else Vector3.ZERO
		var point=base+offset-Vector3.UP*(.016+.011*(i%3)+(.041 if i==0 else 0.))
		canes.append([[base,point],[.0034,.0029]])
		var size=.053+.012*sin(i*7.3+index*4.)
		fruits[absi(index+i*7)%3].append(Transform3D(Basis(Vector3.RIGHT,sin(a)*.4).scaled(Vector3(size,size*1.09,size)),point))
func finish_fruit():
	var ball=SphereMesh.new()
	ball.radial_segments=12
	ball.rings=7
	for i in 3:
		var m=ShaderMaterial.new()
		m.shader=Shader.new()
		m.shader.code="""shader_type spatial;
uniform float phase;
float breeze(vec3 p,float t){
 vec2 q=p.xz-vec2(115.,-2.);
 float u=t-dot(q,vec2(.43,.19))-.085*p.y;
 float gust=smoothstep(-.38,.88,sin(u*1.58)+.31*sin(u*2.7+.8));
 return .13+.68*gust+(.18+.14*gust)*sin(3.9*u+.43*q.y)+.095*sin(6.2*u+q.x*.6);
}

uniform vec3 shoe_a;
uniform vec3 shoe_b;
uniform vec3 body_pos;
uniform vec3 wake_pos;
uniform vec3 branch_lag;
uniform vec3 palm_l; uniform vec3 palm_r; uniform vec3 elbow_l; uniform vec3 elbow_r;
uniform vec2 brush_strength;
uniform vec2 push_l;
uniform vec2 push_r;
vec2 brush_arm(vec3 p, vec3 elbow, vec3 palm, vec2 brush_dir) {
 vec3 arm=palm-elbow;
 float t=clamp(dot(p-elbow,arm)/max(.0001,dot(arm,arm)),0.,1.);
 vec3 offset=p-(elbow+t*arm);
 float weight=1.-smoothstep(.045,.32,length(offset));
 return brush_dir*weight*mix(.46,1.,t);
}
uniform vec3 hand_a;
uniform vec3 hand_b;
uniform vec3 impact;
uniform float age;
vec2 softdir(vec2 d){return d*inversesqrt(dot(d,d)+.021);}
vec3 parting(vec3 p,float flex){
 if(body_pos.x<50. || distance(p,body_pos)>2.15)return vec3(0.);
 vec3 d=p-body_pos;
 float h=smoothstep(-.33,.09,d.y)*(1.-smoothstep(.76,1.22,d.y));
 vec2 side=vec2(.61,.79);
 vec2 r=d.xz;
 vec2 outdir=softdir(r*.56+side*dot(side,r)*.94);
 vec2 push=outdir*(1.-smoothstep(.08,.67,length(r)))*h*.29;
 vec3 a=p-hand_a,b=p-hand_b;
 vec3 f=p-shoe_a,g=p-shoe_b;
 push+=.084*(softdir(a.xz)*(1.-smoothstep(.03,.43,length(a)))+softdir(b.xz)*(1.-smoothstep(.03,.43,length(b))));
 push+=.104*(softdir(f.xz)*(1.-smoothstep(.03,.47,length(f)))+softdir(g.xz)*(1.-smoothstep(.03,.47,length(g))));
 vec3 trail=p-wake_pos;
 push+=softdir(trail.xz)*.108*(1.-smoothstep(.12,.73,length(trail.xz)))*smoothstep(-.34,.05,trail.y)*(1.-smoothstep(.58,1.,trail.y));
 vec2 radial=p.xz-impact.xz;
 float radius=length(radial);
 float u=max(0.,age-radius*.175);
 float bend=sin(u*7.9)*exp(-u*3.05)*smoothstep(0.,.056,u);
 float ripple=bend*(1.-smoothstep(.49,1.78,radius))*(1.-smoothstep(.38,1.32,p.y-impact.y));
 push+=softdir(radial)*.36*ripple;
 // Sustained brush as the body moves past, followed by a small reverse swing.
 push+=brush_strength.x*brush_arm(p,elbow_l,palm_l,push_l)+brush_strength.y*brush_arm(p,elbow_r,palm_r,push_r);
 vec3 lag=p-branch_lag;
 float near_step=smoothstep(.16,.45,age)*(1.-smoothstep(1.4,2.1,length(d)));
 float reach=(1.-smoothstep(.23,1.16,length(trail.xz)))*smoothstep(-.19,.12,trail.y)*(1.-smoothstep(.7,1.15,trail.y));
 float release_weight=(1.-smoothstep(.19,1.16,length(lag.xz)))*smoothstep(-.19,.12,lag.y)*(1.-smoothstep(.7,1.15,lag.y));
 push+=near_step*(.255*reach*softdir(trail.xz)-.105*release_weight*softdir(lag.xz));
 float len=length(push);
 push*=.43/(.43+len*.64);
 return vec3(push.x,-.46*length(push)*smoothstep(.015,.22,p.y),push.y)*flex;
}

uniform vec3 berry:source_color;
void vertex(){
 vec3 pos=MODEL_MATRIX[3].xyz;
 float k=clamp(pos.y,0.,1.3);
 float wave=breeze(pos,phase-.15);
 VERTEX+=inverse(mat3(MODEL_MATRIX))*(vec3(.052,-.007,.024)*wave*k*k+parting(pos,smoothstep(.02,.43,pos.y)*.86));
}
void fragment(){
 float rim=smoothstep(.85,.93,UV.y+.022*cos(UV.x*31.416));
 ALBEDO=mix(berry*mix(1.12,.62,UV.y),vec3(.052,.017,.008),rim);
 ROUGHNESS=.38+.26*rim;
 SPECULAR=.36;
 BACKLIGHT=berry*.17;
}"""
		m.set_shader_parameter("berry",Color(["#ed3345","#b21d3c","#ff6641"][i]))
		winds.append(m)
		foliage.add_set(4,fruit_meshes,m,fruits[i],1.)
var shape_lib=load(dir+"finishwalk/two_story_shapes.gd")
var spring_mat
func spring_mesh(builder,react=true,is_outcrop=false):
	var obj=MeshInstance3D.new()
	obj.mesh=builder.finish()
	scene.add_child(obj)
	if react:
		if spring_mat==null:
			spring_mat=ShaderMaterial.new()
			spring_mat.shader=Shader.new()
			var code=LEAF_WIND
			spring_mat.shader.code=code+"""
void vertex(){
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 float flex=COLOR.a;
 float f=breeze(p,phase-.1);
 float k=smoothstep(.018,.44,p.y);
 VERTEX+=inverse(mat3(MODEL_MATRIX))*(vec3(.052,-.007,.024)*f*k*k+parting(p,k*.86))*flex;
}
void fragment(){
 ALBEDO=COLOR.rgb;
 ROUGHNESS=.61;
 SPECULAR=.25;
 BACKLIGHT=COLOR.rgb*vec3(.42,.39,.22);
 float lip=1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.);
 float gleam=lip*lip;
 float topLight=clamp((INV_VIEW_MATRIX*vec4(NORMAL,0.)).y*.5+.5,0.,1.);
 ALBEDO*=mix(vec3(.74,.87,1.16),vec3(1.09,1.02,.91),topLight);
 ALBEDO+=vec3(.043,.032,.005)*topLight*gleam;
 BACKLIGHT=ALBEDO*vec3(1.3,1.01,.39)*(.68+.86*gleam);
 ROUGHNESS=.73-.19*topLight-.088*gleam;
 SPECULAR=.28;
 EMISSION=ALBEDO*vec3(.12,.094,.025)*gleam;

 float bladeMask=step(.0001,UV.y);
 float span=abs(UV.x);
 float midrib=(1.-smoothstep(.02,.115+fwidth(span),span))*(1.-smoothstep(.69,.96,UV.y));
 float veins=abs(fract(4.35*UV.y-.87*span-.32*span*span)-.5);
 float vein=(1.-smoothstep(.025,.082,veins))*(1.-smoothstep(.13,.48,fwidth(UV.y)*4.35));
 float edgeLight=smoothstep(.72,.99,span);
 ALBEDO*=1.+bladeMask*(.16*UV.y-.12+.092*edgeLight);
 ALBEDO+=vec3(.077,.068,.011)*bladeMask*(.65*midrib+.25*vein+.26*edgeLight);
 EMISSION=ALBEDO*(.026+.044*gleam)+vec3(.021,.016,.002)*edgeLight;
}"""
			winds.append(spring_mat)
		obj.material_override=spring_mat
	else:
		var mat=ShaderMaterial.new()
		mat.shader=Shader.new()
		mat.shader.code="""shader_type spatial;
render_mode cull_disabled;
uniform bool bedrock=false;
uniform sampler2D fluff:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D creases:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
varying vec3 world;
varying float slope;
void vertex(){
 world=VERTEX;
 slope=NORMAL.y;
 if(COLOR.g>COLOR.r*1.1)NORMAL=normalize(NORMAL*.46+vec3(0.,.66,0.));
}
vec3 rock_palette(float hue){return mix(vec3(.043,.088,.012),vec3(.331,.355,.038),clamp(hue,0.,1.));}
uniform sampler2D nap_map:repeat_enable,filter_linear_mipmap;
vec4 nap_sample(vec3 q){
 vec2 st=q.xz+q.y*vec2(.47,.81);
 return mix(texture(nap_map,st*1.95),texture(nap_map,q.zy*1.67+q.x*vec2(-1.28,1.45)),.43);
}
vec3 coat_color(vec4 texel,float lightness){
 float g=.08+.51*texel.b+.26*lightness;
 vec3 c=rock_palette(g);
 return c*(.79+.30*texel.a)+vec3(.014,.015,.002)*smoothstep(.55,.94,texel.a);
}

void fragment(){
 float fuzz=.5+.34*sin(dot(world,vec3(218.,83.,-147.)))*cos(world.z*170.+world.y*72.)*(1.-smoothstep(.003,.009,length(fwidth(world))));
 float moss=smoothstep(.001,.038,COLOR.g-COLOR.r*.975);
 float light=mix(.58,1.09,smoothstep(-.48,.88,slope));
 float dapple=.5+.23*cos(world.x*88.+cos(world.z*71.))+.25*sin(world.z*63.+world.y*81.);
 ALBEDO=COLOR.rgb*light*(.96+moss*((fuzz-.5)*.19+.36*(dapple-.5))+.07*dapple);
 vec2 coord=world.xz+world.y*vec2(.28,.66);
 float nap=texture(fluff,coord*2.74).g;
 float tip=texture(fluff,coord*4.25).g;
 float stone=texture(creases,coord*2.3).r;
 ALBEDO*=mix(.88+.2*smoothstep(.02,.34,stone),.61+.58*smoothstep(.02,.264,nap+.36*tip),moss);
 ALBEDO+=vec3(.034,.026,.002)*moss*smoothstep(.07,.24,tip);
 float velvetFade=1.-smoothstep(.0017,.0056,length(fwidth(world)));
 float grainA=sin(dot(world,vec3(841.,313.,566.))+sin(world.x*411.))*cos(dot(world,vec3(-413.,712.,694.)));
 float grainB=texture(fluff,coord*13.).g;
 ALBEDO*=1.+moss*velvetFade*(.18*grainA+.36*(grainB-.14));
 ALBEDO*=1.+moss*(.09*sin(67.*world.x+46.*world.z)*cos(39.*world.z+21.*world.y)+.24*(tip-.14));
 if(bedrock){
 vec2 vein_uv=vec2(coord.x,world.z-.84*world.y);
 float ore=smoothstep(.024,.23,texture(creases,vein_uv*1.3).r);
 float weather=smoothstep(.023,.27,stone);
 float fissure=abs(sin(23.*coord.x+14.*coord.y+nap*.78));
 float cleft=(1.-smoothstep(.013,.088,fissure))*smoothstep(.17,.74,ore);
 vec3 mineral=mix(vec3(.117,.086,.089),vec3(.42,.332,.26),.49*ore+.35*weather+.16*dapple);
 ALBEDO=mix(mineral*(.78+.31*weather-.33*cleft),coat_color(nap_sample(world),.23+.38*dapple)*(.65+.46*dapple+.59*tip),moss)*light;
 BACKLIGHT=ALBEDO*(.11+.16*moss);
 EMISSION=ALBEDO*(.061-.023*moss);
 } else {
 ALBEDO=mix(ALBEDO,coat_color(nap_sample(world),.23+.38*dapple)*light,moss);
 BACKLIGHT=ALBEDO*(.11+.16*moss);
 EMISSION=COLOR.rgb*(.046+.052*moss);
 }
 ROUGHNESS=.78;
 SPECULAR=.21;
}"""
		mat.set_shader_parameter("nap_map",nap_atlas())
		if is_outcrop:mat.shader.code=terraces.rock_code(mat.shader.code)
		mat.set_shader_parameter("bedrock",is_outcrop)
		mat.set_shader_parameter("fluff",tex("moss","B"))
		mat.set_shader_parameter("creases",tex("stone" if is_outcrop else "bark","B"))
		obj.material_override=mat

func spring_garden():
	var g=RandomNumberGenerator.new()
	g.seed=1883
	var up=Vector3.UP
	var colors=["#fff5cf","#ffaeb8","#fff9ed","#ff7e93","#ecc5ff"]
	# Islands get smaller towards the clear centre of the crossing.
	for spec in [[-.98,-1.48,0],[-1.07,-.73,1],[.66,-1.11,0],[1.15,-.76,3],[1.38,.27,0],[-1.22,.84,2],[1.04,1.15,1],[-.86,1.91,0],[.78,2.66,2],[-1.12,3.13,3],[1.25,3.7,1],[-.85,4.25,2],[1.31,5.04,0],[-1.5,6.1,1]]:
		var x=spec[0]
		if x==.66 or x==1.15: continue
		var z=spec[1]
		if z<0 and x<0:x-=.79 if z< -1. else .55
		if z>0 and x>0:x+=.19
		if z>3. and x<0:x-=.14
		var records=[]
		for j in 9:
			var a=j*2.4
			var r=.104*sqrt(j)*(.91+.31*sin(a*2.))
			var pt=grove_pt(x+cos(a)*r,z+sin(a)*r)+up*.012
			add_trail_clover(records,pt,g.randf_range(.078,.194)*(1.19 if j==0 else 1.),a+.7,g)
		if batch_due():await next_batch
		await clover_bed(records)
		var flowers=[]
		for j in 6:
			var pt=grove_pt(x+.088*sqrt(j)*cos(j*2.4),z+.091*sqrt(j)*sin(j*2.4))+up*.015
			if z< -1.3:pt-=side_axis*.17
			var h=g.randf_range(.182,.328)
			var angle=j*2.4+.31*x
			var dir_=Vector3(cos(angle),0,sin(angle))
			var head=pt+up*h+dir_*h*.29
			if j<3+posmod(int(13.*z),3):
				flowers.append([pt-up*.03,head,Basis(dir_,.60+.46*sin(4.*angle)),angle,j,clampf(h*5.1,.83,1.56),float(spec[2] if j!=4 else 2),true])
		daisies.add_patch(flowers,[Transform3D.IDENTITY],"Trail")
		if absf(x)>.83:
			var radius=0.
			for j in 6:radius+=g.randf_range(.24,.54)/6.
			var base=grove_pt(x*1.12,z+.205)-up*.012
			fern_sets[posmod(int(z*5.),3)].append(Transform3D(Basis(up,x+z).scaled(Vector3.ONE*radius/.405),base))
	for i in 38:
		var pt=route(g.randf_range(-2.,14.))+across*g.randf_range(-.37,.38)
		if absf((pt-Vector3(115,0,-2)).dot(forward))<.39: continue
		for j in 6:
			var out=Vector3(cos(j*2.4),0,sin(j*2.4))
			var blade_h=g.randf_range(.044,.107)
			if j==0 and absf(trail_clearance(pt))>.29:
				nearby_grass.append(Transform3D(Basis(up,i*2.4).scaled(Vector3(1.16,.91,1.16)*(.32+blade_h+.071*sin(i*3.7))),pt-up*.019+across*signf(trail_clearance(pt))*.042))
	var stones=shape_lib.new()
	for spec in [[-1.19,-.38,.29],[1.34,.91,.28],[-.84,2.36,.36],[-.95,2.77,.245],[-1.93,-1.34,.192],[1.21,3.24,.43]]:
		var p=grove_pt(spec[0],spec[1])
		var r=spec[2]
		outcrop(stones,p,r)
	spring_mesh(stones,false,true)

var caps
func story_cap(p,h):
	if p.distance_to(grove_pt(.82,-1.12))<.55:return
	if caps==null:caps=shape_lib.new()
	p.y=soil_y(p)-.017
	ground_shade(p,h*.52,.71)
	var up=Vector3.UP
	var lean=Vector3(cos(serial*2.4),0,sin(serial*2.4))
	var axis=(up+lean*(.08+.14*abs(sin(serial)))+side_axis*.155).normalized()
	var x=axis.cross(Vector3.FORWARD).normalized()
	var z=axis.cross(x)
	var head=p+axis*h*.786
	var rad=h*(.56+.064*sin(serial*1.8))
	var high=h*(.493+.101*cos(serial*2.67))
	var col=Color("#922023").lerp(Color("#f95523"),.44+.42*sin(serial*3.9))
	var cream=Color("#ffe3ae")
	var n=56
	var start=caps.count
	for pair in [[-.03,.15],[.067,.206],[.21,.228],[.39,.188],[.53,.154],[.77,.22]]:
		for k in n:
			var a=TAU*k/n
			var pt=p+axis*h*pair[0]+(x*cos(a)+z*sin(a))*h*pair[1]
			caps.point(pt,cream.darkened(.29*pow((pair[0]-.28)*2.9,2.)+.04*cos(12.*a+pair[0]*4.)),1.)
		if caps.count>start+n:caps.join_rings(caps.count-2*n,n)
	var shape=[[.12,-.04],[.53,-.14],[.87,-.075],[.965,-.034],[1.,.092],[.963,.32],[.84,.61],[.64,.84],[.37,.966],[.15,1.01],[.001,1.02]]
	for j in shape.size():
		var pair=shape[j]
		for k in n:
			var a=TAU*k/n
			var out=x*cos(a)+z*sin(a)
			var pt=head+out*rad*pair[0]*(1.+.03*sin(3.*a+serial)+.016*cos(5.*a))+axis*high*(pair[1]+.058*sin(a*4.+serial)*pow(pair[0],3.))
			var tint=cream if j<3 else col.lerp(Color("#ffae46"),.35 if j==3 else .13*pair[1])
			if j>=3:
				var light=smoothstep(-.12,1.,pair[1])
				tint=tint.darkened(.21*(1.-light)).lerp(Color("#ff9146"),.26*light+.045*cos(17.*a+serial))
			caps.point(pt,tint,1.)
		if j:caps.join_rings(caps.count-2*n,n)
	for k in 32:
		var a=k*TAU/32.
		var radial=x*cos(a)+z*sin(a)
		var edge=head+radial*rad*.91-axis*high*.082
		caps.stem(head+radial*rad*.3-axis*high*.104,edge,h*.009,Color("#cb814e"),[1.,1.])
	for k in 35:
		var a=k*TAU/35.
		var out=x*cos(a)+z*sin(a)
		var start_pt=head+out*rad*.29-axis*high*.106
		var mid=head+out*rad*.57-axis*high*.152
		var edge=head+out*rad*.89-axis*high*(.075-.038*sin(a*4.+serial))
		caps.stem(start_pt,mid,h*.012,cream,[1.,1.])
		caps.stem(mid,edge,h*.013,cream,[1.,1.])
	for j in 16:
		var a=j*2.4+serial
		var r=sqrt((j+.31)/19.)
		var out=x*cos(a)+z*sin(a)
		var k=shape.size()-1
		while k>4 and shape[k-1][0]<r:k-=1
		var t=inverse_lerp(shape[k][0],shape[k-1][0],r)
		var y=lerpf(shape[k][1],shape[k-1][1],t)+.058*sin(4.*a+serial)*pow(r,3.)
		var pos=head+out*rad*r*(1.+.03*sin(3.*a+serial)+.016*cos(5.*a))+axis*high*y
		var size=h*(.048+.029*cos(3.86*j+serial))
		var normal=(axis+out*(shape[k][1]-shape[k-1][1])*high/((shape[k-1][0]-shape[k][0])*rad)).normalized()
		var across=out.cross(axis)
		var along=normal.cross(across)
		var first=caps.count
		for ring in 5:
			var u=ring*PI*.25
			for l in 12:
				var a2=TAU*l/12.
				var dir=across*cos(a2)+along*sin(a2)*.91
				caps.point(pos+size*(dir*sin(u)-normal*.4*cos(u)),Color("#fff1c9"),1.)
			if ring:caps.join_rings(first+(ring-1)*12,12)

var botanical=load(dir+"broadleaf/mesh3.gd")
var grass_patch
var petal_material
var bed_origin
var brng=RandomNumberGenerator.new()
var green=Color("#7dad29")
var up_=Vector3.UP
func local_pt(x,z,h=0.):
	return bed_origin-view_axis*x+side_axis*z+up_*h
func install(mesh,mat):
	var m=MeshInstance3D.new()
	scene.add_child(m)
	m.mesh=mesh
	m.material_override=mat
	return m
func study_phase(t,p):
	fruit_mat.set_shader_parameter("clock",t)
	grass_patch.set_impact_sphere(p+up_*.18,.31)
	grass_patch.set_wind(Vector2(.91,.41),.12+.22*gust_at(bed_origin,t*TAU/6.))
	petal_material.set_shader_parameter("clock",t)
func plant_grass():
	grass_patch=GrassPatchRenderer.new()
	scene.add_child(grass_patch)
	for broad in [true,false]:
		var settings=GrassPatchSettings.new()
		settings.mesh=load(dir+"understory/two_tuft6.gd").new().tuft(broad)
		var mat=ShaderMaterial.new()
		mat.shader=Shader.new()
		mat.shader.code=GrassDefaults.SHADER.code.replace("NORMAL = vec3(0.0, 1.0, 0.0);","NORMAL=normalize(NORMAL*.46+vec3(0.,.78,0.));").replace("ALBEDO = color;","ALBEDO=color; BACKLIGHT=color*vec3(.95,.78,.31); EMISSION=color*vec3(.025,.055,.083);").replace("0.95;","0.63;")
		mat.set_shader_parameter("wind_bend",.077 if broad else .039)
		mat.set_shader_parameter("leaf_color",Color("#387b31" if broad else "#569336"))
		mat.set_shader_parameter("tip_color",Color("#bed850"))
		mat.shader.code=mat.shader.code.replace("specular_disabled","specular_schlick_ggx").replace("NORMAL*.46+vec3(0.,.78,0.)","NORMAL*.57+vec3(0.,.75,0.)").replace("vec3(.95,.78,.31)","vec3(.98,.65,.18)").replace("ALBEDO=color;", """
			float margin=smoothstep(.342,.494,abs(blade_u-.5));
			float fiber=cos(56.*blade_u+1.5*sin(height*4.))*(1.-smoothstep(.01,.055,fwidth(blade_u)));
			color*=mix(.64,1.02,COLOR.r)*(.98+.043*fiber+.13*ridge+.13*margin);
			float sweep=smoothstep(.18,.74,height);
			float grazing=pow(1.-abs(dot(NORMAL,VIEW)),2.);
			float warm=sweep*(.105*margin+.024*ridge+.078*grazing)*(.62+.55*tint);
			float facing=clamp((INV_VIEW_MATRIX*vec4(NORMAL,0.)).y,0.,1.);
			float glint=.19+.81*smoothstep(.14,.83,facing)*(.45+.55*tint);
			color.r*=1.-.21*sweep*(1.-glint);
			color+=vec3(.056,.049,.004)*sweep+vec3(1.,.59,.045)*warm*(.62+.74*glint);
			SPECULAR=.16+.12*margin;
			ALBEDO=color;
		""").replace("0.63;","0.52;")
		mat.set_shader_parameter("root_color",Color("#214823"))
		mat.set_shader_parameter("leaf_color",Color("#739b34" if broad else "#729631"))
		mat.set_shader_parameter("tip_color",Color("#efd35e" if broad else "#c7c952"))

		settings.material=mat
		var poses:Array[Transform3D]=[]
		var pockets=[Vector2(.695,-.365),Vector2(.966,-.15),Vector2(.19,-.473),Vector2(-.228,-.467),Vector2(-.675,-.333),Vector2(-.88,-.15)]
		for i in (150 if broad else 1100):
			var x=brng.randf_range(-.94,.94)+.067*sin(i*.57)
			var z=brng.randf_range(-.59,.85)
			if absf(x)<.52 and z<.38 and broad: continue
			if absf(x)<.46 and z<.24 and z>-.4: continue
			var size=brng.randf_range(.56,1.31)
			if broad:
				var berry_dist=Vector2(x-.393,z+.14).length()
				size*=.49+.51*smoothstep(.38,.68,berry_dist)
				if x<-.49 and z<.14: size*=.71
			if z<-.27: size*=.38+.21*cos(21.*x)
			var point=Vector2(x,z)
			var dist=1.
			var centre=point
			for pocket in pockets:
				var delta=point-pocket
				var r=Vector2(delta.x,delta.y*1.46).length()
				if r<dist:
					dist=r
					centre=pocket
			var field=.5+.25*sin(17.*x+5.*z+.8*sin(z*14.))+.25*cos(z*15.-7.*x)
			var cluster=maxf(1.-smoothstep(.034,.226,dist),field*smoothstep(-.33,.19,z))
			if cluster<.26 and (broad or i%4!=1):continue
			if broad and dist<.125:continue
			if z<-.25:point=point.lerp(centre,.21*cluster)
			size*=.67+.55*cluster
			if not broad and z<-.29:size*=1.18
			poses.append(Transform3D(Basis(up_,i*2.4).scaled(Vector3.ONE*size),grove_pt(.82+point.y,-1.12-point.x)+up_*.011))
		if broad:
			for j in pockets.size():
				var point=pockets[j]
				var m=[.72,.79,.45,.56,.69,.64][j]
				poses.append(Transform3D(Basis(up_,j*1.99+.65).scaled(Vector3.ONE*m),grove_pt(.82+point.y,-1.12-point.x)+up_*.007))
		else:
			for j in pockets.size():
				var anchor=pockets[j]
				for k in 17:
					var u=k/17.
					var a=2.4*k+1.72*j
					var pos=anchor+Vector2(cos(a),.73*sin(a))*(.042+.131*sqrt(u))
					var m=(.87-.42*u+.19*cos(5.*a))*(.83 if j==2 else 1.)
					poses.append(Transform3D(Basis(up_,a).scaled(Vector3.ONE*m),grove_pt(.82+pos.y,-1.12-pos.x)+up_*.011))
		reach.tufts(poses,broad)
		if broad:poses.append_array(nearby_grass)
		else:poses.append_array(fine_verge)

		grass_patch.configure_transforms(&"ribbons" if broad else &"fine",poses,settings)
func sprout_shader():
	var m=ShaderMaterial.new()
	m.shader=Shader.new()
	m.shader.code="""shader_type spatial;
render_mode cull_disabled;
uniform float clock;
varying vec3 pos;
void vertex(){
 pos=VERTEX;
 float k=smoothstep(.04,.67,pos.y);
 VERTEX.xz+=vec2(.015,.008)*k*(sin(clock*2.8+pos.x*.8)+.44*sin(clock*4.2+pos.z));
}
void fragment(){
 float x=abs(UV.x);
 float t=UV.y;
 float mid=1.-smoothstep(.006,.036,x);
 float veins=1.-smoothstep(.01,.056,abs(fract((t-x*.34-x*x*.14)*7.+.5)-.5));
 float margin=smoothstep(.69,.97,x);
 float grain=sin(pos.x*560.+pos.z*348.)*sin(pos.y*820.+pos.z*327.);
 vec3 leaf=COLOR.rgb*(.98+.034*grain+.063*sin(pos.x*109.+pos.z*89.));
 if(x<1.32){
  leaf+=vec3(.128,.142,.035)*(mid*.77+veins*.47*smoothstep(.03,.14,x)+margin*.65);
  float cells=sin(pos.x*229.+pos.y*303.)*cos(pos.z*269.+t*6.);
  float capillaries=pow(.5+.5*cos(142.*t+29.*x+1.3*cells),6.);
  leaf*=.88+.084*sin(20.*t+5.*x)+.061*cells+.079*capillaries;
  NORMAL=normalize(NORMAL+vec3(.024*grain,.033*cells,.043*veins));
 }
 float green=smoothstep(.01,.11,leaf.g-leaf.r*.84)*step(x,1.3);
 float wind=sin(clock*2.8+pos.x*.8)+.44*sin(clock*4.2+pos.z);
 NORMAL=normalize(NORMAL+green*vec3(.055*wind,.039*cos(clock*2.1+pos.z*19.),.0));
 float edge=clamp(margin+smoothstep(.86,1.,t),0.,1.);
 float grazing=pow(1.-abs(dot(NORMAL,VIEW)),2.);
 ALBEDO=leaf*mix(vec3(.85,.86,.94),vec3(.65,.80,1.07),green);
 ROUGHNESS=mix(.47,.375+.032*grain+.065*veins,green);
 SPECULAR=.31+.026*green;
 BACKLIGHT=leaf*mix(vec3(.64,.58,.41),vec3(1.24,1.08,.39)*(.66+.98*edge),green);
 EMISSION=leaf*vec3(.044,.083,.135)*green*(1.+grazing);
 if(x>=2.98){
  float bell=1.-step(3.95,x);
  float fold=clamp((x-3.)/.7,0.,1.);
  float line=pow(.5+.5*cos(29.*x+sin(t*6.)*.63),9.);
  float vein=exp(-abs(x-4.5)*35.);
  float pleat=smoothstep(.05,.27,fold)*(1.-smoothstep(.28,.57,fold));
  vec3 violet=COLOR.rgb*vec3(.98,.89,.97)*(.94+.083*line+.018*grain-.087*pleat);
  float rim=smoothstep(.91,.992,t);
  float lift=smoothstep(.16,.96,t);
  vec3 cream=mix(vec3(.48,.278,.158),vec3(.752,.722,.688),lift);
  cream*=.91+.062*smoothstep(.28,.43,abs(x-4.5))+.048*line-.075*vein;
  ALBEDO=mix(cream,violet,bell);
  EMISSION=mix(vec3(.047,.036,.03),vec3(.055,.021,.063)+violet*.127,bell);
  BACKLIGHT=ALBEDO*mix(vec3(.19,.135,.11),vec3(.65,.38,.53),bell)*(.48+.41*rim);
  SPECULAR=.235;
  ROUGHNESS=.61;
 }

 if(x>6. && x<8.){
  float u=clamp(x-6.5,0.,1.);
  float rib=pow(1.-u,3.);
  float silk=pow(.5+.5*cos(u*39.+.84*sin(t*8.+u*5.)),6.);
  float fine=sin(117.*u+4.*t+sin(8.*t));
  float flow=sin(u*21.+sin(t*8.)*.56+cos(16.*t+u*3.)*.17);
  float thread=pow(.5+.5*flow,12.)*smoothstep(.08,.45,t);
  float light=clamp(dot(NORMAL,normalize((VIEW_MATRIX*vec4(-.72,.68,-.4,0.)).xyz)),0.,1.);
  float rim=smoothstep(.84,1.,t);
  vec3 dye=COLOR.rgb*vec3(.92,.91,1.02);
  ALBEDO=dye*(.92+.05*silk-.17*rib+.026*fine+.018*grain+.185*thread);
  float soft=pow(clamp(1.-abs(dot(NORMAL,VIEW)),0.,1.),2.);
  BACKLIGHT=dye*vec3(.88,.51,.69)*(.37+.36*rim+.26*soft);
  EMISSION=vec3(.032,.013,.05)+dye*(.125+.098*soft)+vec3(.108,.058,.045)*rim+vec3(.34,.152,.065)*pow(soft,.65)*(.18+.82*light);
  ROUGHNESS=.48+.12*rib;
  SPECULAR=.25;
 }

 if(x>8.){
  float fuzz=pow(1.-clamp(abs(dot(VIEW,NORMAL)),0.,1.),3.);
  ALBEDO=COLOR.rgb*vec3(.76,.81,.57)*(.96+.045*grain);
  EMISSION=vec3(.12,.076,.016)*fuzz;
  BACKLIGHT=ALBEDO*vec3(.84,.62,.24);
  SPECULAR=.19;
  ROUGHNESS=.7;
 }

 if(UV.x>10.){
  float s=UV.x-12.;
  float a=abs(s);
  float f=clamp(t,0.,1.);
  float y=(f-.36*a-.074*a*a+.022*sin(f*14.+s*2.))*5.;
  float w=max(.016,.7*fwidth(y));
  float b=abs(fract(y+.5)-.5);
  float branch=(1.-smoothstep(.002,w+.009,b))*smoothstep(.025,.16,a)*(1.-smoothstep(.5,.94,a))*smoothstep(.01,.6,y);
  float twig=(1.-smoothstep(.002,.04,abs(fract((a+.36*f)*11.+.5)-.5)))*(1.-smoothstep(.05,.37,b));
  float fork=abs(fract(y*2.2+a*2.8+.075*sin(a*30.+y))-.5);
  twig+=.88*(1.-smoothstep(.004,.065,fork))*(1.-smoothstep(.2,.54,b));
  float rib=(1.-smoothstep(.001,.017+.7*fwidth(a),a))*(1.-smoothstep(.05,.83,f));
  float radius=pow(max(.0001,sin(PI*f)),.51)*(.43+1.06*f);
  float edge=smoothstep(.78,1.04,a/max(.001,radius));
  float facing=clamp(abs(dot(NORMAL,VIEW)),0.,1.);
  float fringe=pow(1.-facing,2.);
  float texture_detail=sin(pos.x*1882.+sin(pos.z*1053.)*1.9)*cos(pos.z*1620.+pos.y*1384.);
  vec3 dye=COLOR.rgb*vec3(.58,.69,.91)*(.84+.18*f+.12*edge+.048*texture_detail+.05*grain);
  dye+=vec3(.088,.09,.021)*(.55*rib+.35*branch+.17*twig);
  float crease=exp(-a*7.)*(1.-smoothstep(.24,.86,f));
  dye*=.99-.24*crease+.042*texture_detail;
  float border=pow(1.-facing,3.)+.31*edge;
  ALBEDO=dye;
  SPECULAR=.21;
  ROUGHNESS=.47+.034*texture_detail;
  BACKLIGHT=dye*vec3(.75,.62,.26)*(.23+.68*edge);
  EMISSION=dye*vec3(.103,.128,.042)+vec3(.34,.213,.019)*border;
 }

 if(UV.x>14.){
  float side=UV.x-16.;
  float a=abs(side);
  float span=pow(max(.0001,sin(t*PI)),.55)*(.64+.54*t);
  float u=clamp(a/max(span,.001),0.,1.);
  float edge=smoothstep(.77,1.,u);
  float fold=exp(-a*6.);
  float rib=exp(-a*39.)*(1.-smoothstep(.5,1.,t));
  float vein=abs(fract((t-.53*a-.085*a*a)*7.)-.5);
  float thin=(1.-smoothstep(.004,.029+fwidth(vein),vein))*smoothstep(.04,.18,a)*(1.-smoothstep(.72,1.,u));
  float fibre=sin(68.*u+3.*sin(10.*t+u)+.55*grain);
  float sheen=pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),3.);
  vec3 dye=COLOR.rgb*vec3(.73,.81,.88)*(.91+.018*fibre+.031*grain-.18*fold);
  dye+=vec3(.115,.132,.019)*(.79*rib+.46*thin+.42*edge);
  ALBEDO=dye;
  ROUGHNESS=.49+.044*grain;
  SPECULAR=.2;
  BACKLIGHT=dye*vec3(.84,.72,.31)*(.43+.64*edge);
  EMISSION=dye*.08+vec3(.184,.12,.018)*(sheen+.18*edge);
 }

}"""
	return m
func botany(rock):
	brng.seed=891
	bed_origin=grove_pt(.82,-1.12)+up_*.018
	plant_grass()
	var rim=SpotLight3D.new()
	scene.add_child(rim)
	rim.position=local_pt(.59,1.16,.81)
	rim.look_at(bed_origin)
	rim.spot_range=2.8
	rim.spot_angle=37.
	rim.light_energy=2.4
	rim.light_color=Color("#ffd18a")
	rim.shadow_enabled=true
	rim.shadow_bias=.012
	rim.shadow_normal_bias=.22
	rim.shadow_blur=1.75
	forest_env.ambient_light_energy=.36
	if building:await next_batch
	stone_study(rock)
	var herbs=botanical.new()
	brng.seed=222
	for i in 95:
		var p=local_pt(brng.randf_range(-.81,.81),brng.randf_range(-.47,-.29),.004)
		var r=brng.randf_range(.003,.019)
		herbs.ball(p,Vector3(1.,.58,.81)*r,Color("#6a4731").lerp(Color("#cba67e"),brng.randf()),6)
	for entry in [[.128,-.397,.235,1.4],[-.058,-.321,.108,2.6],[.235,-.297,.116,.58],[.328,-.04,.388,.3],[.524,.085,.36,1.37],[-.507,-.292,.224,4.15],[.198,-.412,.096,2.16],[.022,-.335,.093,.45],[.46,-.035,.267,2.05]]:
		if batch_due():await next_batch
		herbs.rosette(local_pt(entry[0],entry[1],-.006),entry[2],entry[3])

	brng.seed=191
	var dew=botanical.new()
	var garden=[]
	var seat_gen=clover_source.new()
	var sun=Color("#ffb318")
	for j in 27:
		var a=j*2.4
		var r=.047*sqrt(j)
		var base=local_pt(-.334+cos(a)*r,-.096+sin(a)*r*1.24-(.215 if j==0 else .07),-.014)
		var tip=base+up_*(.234 if j==0 else brng.randf_range(.072,.185))-side_axis*.039
		var leaves=[]
		garden.append([base,tip,.008 if j==0 else .0048,a,leaves])
		for k in 3:
			var out=-view_axis.rotated(up_,a+k*TAU/3.+.41)
			var d=out*(.096 if j==0 else .066+.016*cos(a+1.7*k))+up_*((.026+.019*sin(k+j)+.015*out.dot(side_axis) if j else .019+.048*out.dot(side_axis)))
			var tint=Color("#155132").lerp(Color("#98bb26"),brng.randf_range(.02,.68))
			if not j:tint=Color("#6f9f26").lerp(Color("#457e24"),.46+.36*sin(k))
			var curl=.54+.60*maxf(0.,-out.dot(side_axis))+.17*sin(k+j)
			leaves.append([d,tint,curl])
			var span=pow(sin(PI*.49),.51)*(.43+1.06*.49)
			var seat=seat_gen.clover_pt(tip,d,up_.cross(d).normalized()*d.length()*.698,.49,0.,span,curl)
			if (j==0 and k==1) or (j>0 and (j*7+k*3)%11==0):
				var radius=.003+.003*brng.randf()
				dew.ball(seat+up_*radius*.53,Vector3(radius,radius*.84,radius),Color.WHITE)

	if building:await next_batch
	await clover_bed(garden)
	for j in 6:
		var a=j*2.4
		if batch_due():await next_batch
		var x=[.26,.39,.47,.319,-.47,-.56][j]
		var z=.098+.118*cos(a)
		var foot=local_pt(x,z)
		var top=foot+up_*[.545,.443,.598,.682,.45,.56][j]-side_axis*.124
		herbs.arch(foot,top,side_axis,view_axis,a)
		herbs.blossom(top,.86+.19*sin(a),a)
	for j in 10:
		var a=j*2.4
		var foot=local_pt(-.164+.112*cos(a+.43) if j<6 else .495+.083*cos(a),-.266+.104*sin(a))
		var tip=foot+up_*(.175+.053*sin(7.*j))+view_axis*.028*cos(a)
		var tilt=Basis(view_axis,-.72+.31*cos(j)+.11*sin(a))
		daisies.add_patch([[foot,tip,tilt,a,j,1.,0.,false]],[Transform3D.IDENTITY],"Garden")
	fruit_mat=ShaderMaterial.new()
	fruit_mat.shader=Shader.new()
	fruit_mat.shader.code=load(dir+"strawberries/skin6.gdshader").code
	if building:await next_batch
	var fruit_gen=load(dir+"strawberries/fruit6.gd").new()
	var plant_node=install(fruit_gen.build(),fruit_mat)
	plant_node.name="WildStrawberries"
	plant_node.transform=Transform3D(fr_axes,local_pt(.296,-.179,.145))
	# A small second harvest catches the light beyond the turn.
	var harvest=install(plant_node.mesh,fruit_mat)
	harvest.name="StrawberryBank"
	harvest.transform=Transform3D(fr_axes.rotated(Vector3.UP,.49).scaled(Vector3.ONE*1.17),grove_pt(1.32,2.81)+up_*.225)
	petal_material=sprout_shader()
	if batch_due():await next_batch
	install(herbs.finish(),petal_material)
	var daisy_mat=ShaderMaterial.new()
	daisy_mat.shader=Shader.new()
	var shared=LEAF_WIND
	daisy_mat.shader.code=shared+FileAccess.get_file_as_string(dir+"daisies/Bloom.inc")
	winds.append(daisy_mat)
	if building:await next_batch
	daisies.build(load(dir+"daisies/Model.gd"),daisy_mat)
	daisies.update_lod(cam)
	var glass=ShaderMaterial.new()
	glass.shader=Shader.new()
	glass.shader.code=clover_mat.shader.code.split("void fragment")[0]+"""
void fragment(){
 float rim=pow(1.-max(dot(NORMAL,VIEW),0.),2.);
 ALBEDO=vec3(.24,.52,.26);
 ALPHA=.36+rim*.61;
 ROUGHNESS=.07;
 SPECULAR=1.;
 EMISSION=vec3(.94,1.,.9)*(smoothstep(.952,.98,dot(NORMAL,normalize(vec3(-.46,.54,.65))))+.51*rim);
}"""
	winds.append(glass)
	install(dew.finish(),glass)
	dew_mat=glass
var dew_mat
func stone_study(rock):
	var stone=ShaderMaterial.new()
	stone.shader=Shader.new()
	stone.shader.code="""shader_type spatial;
render_mode cull_disabled;
uniform sampler2D stone_map:source_color;
uniform sampler2D stone_n:hint_normal;
vec3 rock_palette(float hue){return mix(vec3(.043,.088,.012),vec3(.331,.355,.038),clamp(hue,0.,1.));}
uniform sampler2D nap_map:repeat_enable,filter_linear_mipmap;
vec4 nap_sample(vec3 q){
 vec2 st=q.xz+q.y*vec2(.47,.81);
 return mix(texture(nap_map,st*1.95),texture(nap_map,q.zy*1.67+q.x*vec2(-1.28,1.45)),.43);
}
vec3 coat_color(vec4 texel,float lightness){
 float g=.08+.51*texel.b+.26*lightness;
 vec3 c=rock_palette(g);
 return c*(.79+.30*texel.a)+vec3(.014,.015,.002)*smoothstep(.55,.94,texel.a);
}

uniform vec3 base_pt;
uniform sampler2D moss_map:source_color,repeat_enable;
varying vec3 wp;
varying vec3 wn;
void vertex(){
 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
 vec3 c=texture(stone_map,UV).rgb;
 vec3 m=texture(moss_map,wp.xz*2.3).rgb;
 float f=.24*sin(wp.x*32.+sin(wp.z*46.))+.22*cos(wp.z*27.+wp.x*9.);
 float x=dot(wp-base_pt,vec3(-.419,0.,.908));
 float trail=pow(.5+.5*cos(38.*x+1.28*sin(x*19.)+wp.y*5.),2.);
 float matting=(wp.y-base_pt.y)*3.1+.28*wn.y+.44*trail+f*.31;
 float cover=smoothstep(.79,1.15,matting+m.g*.3);
 float patina=texture(stone_map,UV*3.7).r;
 float strata=sin(55.*wp.y+17.*wp.x-14.*wp.z+patina*2.8);
 float vein=smoothstep(.83,.96,strata)*smoothstep(.09,.24,c.r);
 float dark=1.-smoothstep(.04,.17,c.r+patina*.24);
 ALBEDO=mix(vec3(.046,.028,.031)+vec3(.88,.76,.74)*dot(c,vec3(.3,.5,.2)),coat_color(nap_sample(wp),.39),cover);
 ALBEDO*=mix(.66,1.03,smoothstep(.032,.25,wp.y-base_pt.y))*(.81+.41*patina-.26*dark);
 ALBEDO+=vec3(.026,.021,.016)*vein*(1.-cover);
 NORMAL_MAP=texture(stone_n,UV).rgb;
 NORMAL_MAP_DEPTH=mix(.76,.31,cover);
 ROUGHNESS=.77;
}"""
	stone.set_shader_parameter("nap_map",nap_atlas())
	stone.set_shader_parameter("base_pt",bed_origin)
	stone.set_shader_parameter("stone_map",tex("stone","B"))
	stone.set_shader_parameter("stone_n",tex("stone","N"))
	stone.set_shader_parameter("moss_map",tex("moss","B"))
	var obj=install(rock,stone)
	obj.name="DaisyLedge"
	obj.basis=Basis(up_,.87).scaled(Vector3(1.11,.61,.87))
	# The uphill lip carries the moss, while the lower face shows stone
	# below the flowers. Tilt the cover and mineral together.
	obj.basis=Basis(Vector3(.94,0,-.35).normalized(),-.39)*obj.basis
	var pile_origin=local_pt(.004,.099,.092)
	obj.position=pile_origin
	var fill=OmniLight3D.new()
	scene.add_child(fill)
	fill.position=pile_origin-side_axis*.63-view_axis*.22+up_*.11
	fill.light_color=Color("#ffe4b9")
	fill.light_energy=.25
	fill.omni_range=1.05
	fill.omni_attenuation=1.
	fill.light_cull_mask=512
	var side_light=DirectionalLight3D.new()
	scene.add_child(side_light)
	side_light.rotation=Vector3(-.32,-1.99,0)
	side_light.light_energy=.42
	side_light.light_color=Color("#ffe7ba")
	side_light.light_cull_mask=512
	obj.layers=512
	var layer=carpet("Rock",0,pile_origin)
	layer.basis=obj.basis

var fern_origin
var fr_axes=Basis(-view_axis,Vector3.UP,-side_axis)
var fern_mat
func stage_fern():
	fern_sets[0].append(Transform3D(fr_axes,fern_origin))

var bush_mat
var bush_origin
func stage_bush():
	bush_origin=local_pt(1.064,.158,-.032)
	for spec in [[Vector3(-1.1,1.91,.93),5.7,26.],[Vector3(.85,1.65,-.83),7.9,27.]]:
		var light=SpotLight3D.new()
		scene.add_child(light)
		light.position=bush_origin+fr_axes*spec[0]
		light.look_at(bush_origin+Vector3.UP*.44)
		light.spot_range=3.35
		light.spot_angle=spec[2]
		light.light_energy=.58*spec[1]
		light.light_color=Color("#ffe4ae")
		light.shadow_enabled=true
		light.shadow_bias=.014
		light.shadow_normal_bias=.26
	for k in 3:
		var p=bush_origin+fr_axes*[Vector3.ZERO,Vector3(-.73,0,-.185),Vector3(.633,0,.45)][k]
		var scale_=[1.,.76,.78][k]

		shrub_sets[k].append(Transform3D(fr_axes.scaled(Vector3.ONE*scale_),p))

var fruit_mat

var wood_count
var growth
var tree_base
var order
func carve(nodes,widths):
	var id=order
	order+=1
	var ref=Vector3(.41,.07,.91)
	var distance=0.
	var last=nodes[0]
	var quality=10 if id<3 else 7
	var cols=64 if id==0 else (36 if id<3 else 24)
	if wood_detail>0:
		quality=3 if wood_detail==1 else 1
		cols=(21 if id==0 else 9) if wood_detail==1 else 10
	if id==0:wood_count=0
	var start=wood_count
	for i in (nodes.size()-1)*quality+1:
		var k=mini(i/quality,nodes.size()-2)
		var t=i/float(quality)-k
		var a=nodes[maxi(0,k-1)]
		var b=nodes[k]
		var c=nodes[k+1]
		var d=nodes[mini(k+2,nodes.size()-1)]
		var p=b.cubic_interpolate(c,a,d,t)
		var axis=(b.cubic_interpolate(c,a,d,t+.002)-b.cubic_interpolate(c,a,d,t-.002)).normalized()
		ref=ref.slide(axis).normalized()
		var right=axis.cross(ref)
		var r=cubic_interpolate(widths[k],widths[k+1],widths[maxi(0,k-1)],widths[mini(k+2,nodes.size()-1)],t)
		distance+=p.distance_to(last)
		last=p
		for j in cols+1:
			var angle=j*TAU/cols
			var radial=ref*cos(angle)+right*sin(angle)
			var turn=angle+.105*sin(distance*1.75+tree_base.x)+.11*distance
			var flute=.052*cos(5.*turn)+.044*sin(3.*turn+tree_base.z)+.026*sin(9.*turn+.73)
			if id==0:flute+=.138*pow(.5+.5*sin(7.*angle+tree_base.z),3.)*(1.-smoothstep(0.,1.24,distance))
			var grooves=(8. if id>=3 else 16.)
			var wave=angle*grooves+sin(angle*3.+distance*1.68)*grooves*.19+sin(angle*6.-distance*3.36)*grooves*.088
			flute-=.022*pow(.5-.5*cos(wave),3.)
			var q=p-tree_base+radial*r*(1.+flute)
			growth.set_uv(Vector2(j/float(cols),distance*.56))
			growth.set_color(Color(clampf(.48+3.*flute,0.,1.),clampf(r/.6,0.,1.),1. if id>=3 else 0.))
			growth.add_vertex(q)
			wood_count+=1
			if j and i:
				var v=start+(i-1)*(cols+1)+j-1
				for index in [v,v+cols+1,v+cols+2,v,v+cols+2,v+1]:growth.add_index(index)
func on_earth(pt,height):
	var y=opening.get_node("Terrain").data.get_height(pt)
	pt.y=(y if is_finite(y) else tree_base.y)+.026+height
	return pt

func organic_mesh(id):
	var label := "trunk%d"%id
	var saved := nursery.models(label)
	if not saved.is_empty():return saved.front()
	var file=FileAccess.open(dir+"heartwood/oak"+str(id)+".meshbin",FileAccess.READ)
	var n=file.get_32()
	var faces=file.get_32()
	var raw=file.get_buffer(n*12).to_float32_array()
	var indices=file.get_buffer(faces*12).to_int32_array()
	var builder=SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		if i % 512 == 0 and batch_due():await next_batch
		var p=Vector3(raw[i*3],raw[i*3+1],raw[i*3+2])
		if id>=2:p=lean_tree(id,p)
		var root=(1.-smoothstep(.36,.92,p.y))*smoothstep(.36,.81,Vector2(p.x,p.z).length())
		builder.set_color(Color(.53,.8,root))
		builder.set_uv(Vector2(p.x*.51+p.z*.33,p.y*.55))
		builder.add_vertex(p)
	for i in indices.size():
		if i % 12288 == 0 and batch_due():await next_batch
		builder.add_index(indices[i])
	if batch_due():await next_batch
	builder.generate_normals()
	if batch_due():await next_batch
	var mesh=builder.commit()
	nursery.remember(label,[mesh])
	return mesh

func dress(obj,id):
	# Materials belong on this instance. A second woodland can safely use
	# the same trunk without sharing the first camera's uniforms.
	carpet("Root"+str(id),3,obj.position)

var crown_materials=[]
func grow_crown(index,p,x,f,elbow,bend,tip,fork,end):
	var label := "crown%d"%index
	var tiers := nursery.models(label)
	if tiers.is_empty():
		for tier in (1 if index<2 else 3):
			var g=load(dir+"finishwalk/two_crown.gd").new()
			g.lod=tier
			tiers.append(await g.make(index,x,f,elbow-p,bend-p,tip-p,fork-p,end-p,self))
		nursery.remember(label,tiers)
	var mat=ShaderMaterial.new()
	mat.shader=load(dir+"finishwalk/two_spring.gdshader")
	crown_materials.append(mat)
	var tree=install(tiers.front(),mat)
	tree.position=p
	tree.name="Canopy"+str(index)
	# Keep the two trees framing the crossing continuous during a
	# camera handover. Their leaf silhouettes are visible from both sides.
	if index<2:return
	var controller=load(dir+"boughs/levels.gd").new()
	controller.tiers=tiers
	controller.centre=tree.mesh.get_aabb().get_center()
	tree.add_child(controller)

var grove_ready=false
func set_grove_light(phase,shot):
	var key=scene.get_node("Sun")
	key.light_energy=3.05
	if grove_ready:
		if 3==3:sway_shade(phase)
		return
	grove_ready=true
	key.light_color=Color("#ffdd9f" if 3==1 else "#ffdfa6")
	key.shadow_enabled=true
	key.directional_shadow_max_distance=18. if 3==1 else 27.
	key.directional_shadow_split_1=.31 if 3==1 else .215
	key.shadow_blur=1.85
	key.shadow_normal_bias=.43
	var env=forest_env
	env.ambient_light_color=Color("#89b9eb")
	env.ambient_light_energy=.45
	env.fog_light_color=Color("#a5bfd9")
	env.fog_light_energy=.72
	env.fog_depth_begin=4.6
	env.tonemap_exposure=.94


	if 3==3:
		key.shadow_blur=2.35
		soft_light(key,env)
		env.fog_depth_begin=5.1
		env.fog_depth_end=30.
		env.fog_depth_curve=1.32
		env.fog_density=.765
		env.fog_light_color=Color("#afc9e6")
		env.fog_light_energy=.79
		env.fog_sun_scatter=.13



		add_shade(key)
		sway_shade(phase)
var screens=[]
func add_shade(key):
	var rng=RandomNumberGenerator.new()
	rng.seed=3618
	for i in range(29):
		var foot=grove_pt(rng.randf_range(-2.7,2.7),rng.randf_range(-2.55,2.05))
		var base=foot+key.global_basis.z*rng.randf_range(3.25,4.28)
		var fan=SurfaceTool.new()
		fan.begin(Mesh.PRIMITIVE_TRIANGLES)
		var heading=rng.randf_range(0.,TAU)
		for j in range(8):
			var angle=heading+j*2.4+rng.randf_range(-.32,.32)
			var axis=Vector3(cos(angle),0.,sin(angle))
			var long_axis=axis*rng.randf_range(.121,.232)
			var width=axis.cross(Vector3.UP)*long_axis.length()*rng.randf_range(.42,.71)
			var pivot=axis*rng.randf_range(.08,.40)
			for k in range(10):
				fan.add_vertex(pivot)
				for idx in [k,k+1]:
					var a=idx*TAU/10.
					fan.add_vertex(pivot+long_axis*cos(a)+width*sin(a))
		var screen=MeshInstance3D.new()
		screen.mesh=fan.commit()
		screen.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		scene.add_child(screen)
		screen.position=base
		screens.append([screen,base])
	# Concentrate canopy shadow on the banks, keeping a broken skylight over the saddle.
	for bank in [-1.,1.]:
		for j in 33:
			var z=rng.randf_range(-2.8,7.4)
			var x=bank*rng.randf_range(1.35,3.85)+.32*sin(1.55*z)
			var foot=grove_pt(x,z)
			var base=foot+key.global_basis.z*rng.randf_range(4.0,5.35)
			var canopy=MeshInstance3D.new()
			var mesh=SphereMesh.new()
			mesh.radial_segments=12
			mesh.rings=5
			canopy.mesh=mesh
			canopy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			scene.add_child(canopy)
			canopy.scale=Vector3(rng.randf_range(.88,1.91),.36,rng.randf_range(1.02,2.45))
			canopy.position=base
			screens.append([canopy,base])
func sway_shade(phase):
	for item in screens:
		var pt=item[1]
		var wind=sin(phase+pt.x*.78+pt.z*.56)+.29*sin(2.*phase+1.7*pt.z)
		item[0].position=pt+Vector3(.077,0.,.032)*wind
		item[0].rotation.y=.078*wind

func soft_light(key,env):
	key.shadow_opacity=.914
	key.shadow_blur=3.05
	if 3<2:return
	key.shadow_opacity=.91
	if 3==3:
		key.shadow_blur=3.4
		env.ambient_light_color=Color("#c1d8ff")
		env.ambient_light_energy=.51
		# Isolated openings between crowns, visible through the bend both ways.
		for spot in [[5.7,0.,1.96],[-6.7,0.,1.86],[9.1,.3,1.55],[-10.,-.3,1.32]]:
			var s=spot[0]
			var pool=OmniLight3D.new()
			pool.position=BASE_PT+forward*s+across*(trail_bend(s)+spot[1]-.62)+Vector3.UP*2.15
			pool.light_energy=spot[2]
			pool.light_color=Color("#fff0bf")
			pool.omni_range=4.35
			pool.omni_attenuation=.47
			pool.light_specular=.32
			scene.add_child(pool)
		bounce_pool("Honeysuckle",-2.56,-3.1,1.72,4.55,1.02,"#ffd99d")
		bounce_pool("Sunbreak",-.88,-2.05,1.88,3.65,.39,"#ffe5b8")
		bounce_pool("Return grove",-4.75,-6.1,1.23,4.7,.79,"#ffcc83")
		bounce_pool("Trail reflection",.28,-1.16,.89,3.3,.35,"#ffda9d")
		bounce_pool("Moss reflection",1.31,1.4,1.66,4.1,.12,"#fff3c4")
		bounce_pool("Far clearing",-.85,3.95,1.28,4.5,.36,"#ffdfaf")
		bounce_pool("Berry light",1.36,2.72,1.25,2.65,.83,"#fff0b8")
		bounce_pool("Grass light",-.88,-1.63,.89,1.68,.54,"#ffdf96")
		bounce_pool("Landing light",-.22,1.19,1.27,2.3,.49,"#ffdd98")
		return
	bounce_pool("Trail reflection",.28,-1.16,.89,3.7,.57,"#ffcc89")
	bounce_pool("Moss reflection",1.31,1.4,1.66,4.9,.48,"#fff1b2")
	bounce_pool("Far clearing",-.85,3.95,1.28,4.8,.46,"#ffe2ae")
func bounce_pool(label,x,z,h,r,strength,tint):
	var lamp=OmniLight3D.new()
	lamp.name=label
	lamp.light_color=Color(tint)
	lamp.light_energy=strength
	lamp.light_specular=0.
	lamp.omni_range=r
	lamp.omni_attenuation=.61
	scene.add_child(lamp)
	lamp.position=grove_pt(x,z)+Vector3.UP*h

func lean_tree(id,p):
	var y=p.y
	var a=smoothstep(.12,2.32,y)
	var b=smoothstep(1.44,4.15 if id!=5 else 3.55,y)
	var c=smoothstep(3.31,6.2,y)
	var bend=[0.,0.,-.33,.38,-.30,-.078,-.36][id]*a+[0.,0.,.72,-.89,.81,-.44,.84][id]*b+[0.,0.,-.16,.18,-.47,.41,-.28][id]*c
	var spread=1.+[0.,0.,.03,-.08,.17,.23,-.1][id]*smoothstep(.1,.9,y)
	return Vector3(p.x*spread,p.y*[1.,1.,.97,1.06,.91,1.05,.94][id],p.z*spread)+Vector3(.908,0,.419)*bend+Vector3(.419,0,-.908)*.22*sin(id+2.*a+2.*b)*a

var floor_grid:PackedVector3Array
var floor_size:int
func soil_y(pt):
	var local=pt-Vector3(115,0,-2)
	var lo=0
	var hi=floor_size-1
	while hi-lo>1:
		var mid=(hi+lo)/2
		if (floor_grid[mid].x-local.x)*floor_grid[0].x>0:lo=mid
		else:hi=mid
	var x0=lo
	lo=0
	hi=floor_size-1
	while hi-lo>1:
		var mid=(hi+lo)/2
		if (floor_grid[mid*floor_size].z-local.z)*floor_grid[0].z>0:lo=mid
		else:hi=mid
	var i=lo*floor_size+x0
	var a=floor_grid[i]
	var b=floor_grid[i+1]
	var c=floor_grid[i+floor_size]
	var d=floor_grid[i+floor_size+1]
	var s=inverse_lerp(a.x,b.x,local.x)
	var t=inverse_lerp(a.z,c.z,local.z)
	return lerpf(lerpf(a.y,b.y,s),lerpf(c.y,d.y,s),t)

func path_gravel(line):
	var random=RandomNumberGenerator.new()
	random.seed=6814
	for segment in range(2,8):
		var span=line[segment+1]-line[segment]
		var tangent=span.normalized()
		var lateral=Vector2(tangent.y,-tangent.x)
		for i in int(12.*span.length()):
			if i % 8 == 0 and batch_due():await next_batch
			var patch=line[segment]+span*random.randf()
			var side=1 if random.randf()>.5 else -1
			var centre=patch+lateral*side*random.randf_range(.23,.69)
			var size=random.randf_range(.009,.034)
			var shade=Color("#845139").lerp(Color("#e8ba7b"),random.randf())
			if i%4==0:shade=Color("#a4937c")
			for j in random.randi_range(3,8):
				var q=centre+tangent*random.randfn(0.,.096)+lateral*random.randfn(0.,.059)
				var pos=Vector3(115.+q.x,0.,-2.+q.y)
				pos.y=soil_y(pos)
				var r=size*(1. if j==0 else random.randf_range(.23,.78))
				var h=r*random.randf_range(.3,.72)
				stonelet(pos,r,float(i*7+j))
				var az=random.randf()*TAU
				var axis=Vector3(cos(az),0.,sin(az))
				var width=axis.cross(Vector3.UP)*random.randf_range(.57,.94)
				for unused in 7:random.randf()
				random.randf()
var bed_img=Image.create(896,1152,false,Image.FORMAT_RF)
var bed_map
func stamp_stone(p,r,h):
	var cx=roundi((p.x-112.)*128.)
	var cz=roundi((p.z+8.)*128.)
	var cells=ceili(r*128.)
	for i in range(maxi(0,cx-cells),mini(cx+cells+1,896)):
		for k in range(maxi(0,cz-cells),mini(cz+cells+1,1152)):
			var u=Vector2(i-cx,k-cz).length()/(128.*r)
			if u<1.:
				var height=p.y+h*sqrt(1.-u*u)+.003
				if height>bed_img.get_pixel(i,k).r:bed_img.set_pixel(i,k,Color(height,0,0))
var chips=shape_lib.new()
var stoneset=shape_lib.new()
var debris_rng=RandomNumberGenerator.new()
func sculpt(blob,p,scale,az,col,n,rows,rock):
	var start=blob.count
	for i in rows+1:
		var t=i/float(rows)
		var a=.002+(PI-.004)*t
		for j in n:
			var u=j*TAU/n
			var w=sin(3.*u+az)*.091+cos(5.*u-az)*.06+.039*sin(7.*u+3.*a)
			var y=-cos(a)
			var r=pow(sin(a),.73 if rock else 1.04)*(1.+w)
			var vec=Vector3(cos(u)*r,y+.43*w*r,-sin(u)*r)
			if rock:
				vec.y+=.09*r*cos(2.*u+az)
				vec.x+=.086*y
			var pos=p+(vec*scale).rotated(Vector3.UP,az)
			var tint=col.darkened(.66*(1.-t)).lightened(.04*(w+.2))
			if rock:
				tint=tint.lerp(Color("#f9d9ad"),.105*smoothstep(.24,.68,y)*(.5+.5*cos(5.*a+3.*u)))
			blob.point(pos,tint,1.)
		if i:blob.join_rings(start+(i-1)*n,n)
func stonelet(pt,r,a):
	pt.y=soil_y(pt)-.087*r
	ground_shade(pt,r*1.46,.55)
	stamp_stone(pt,r*1.11,r*(.46+.17*sin(4.*a)))
	var tint=[Color("#a69582"),Color("#b18560"),Color("#877873"),Color("#cba77b")][absi(int(a*8.))%4]
	sculpt(stoneset,pt,Vector3(1.,.45+.17*sin(4.*a),.72+.16*cos(3.*a))*r,a,tint,12 if r>.032 else 8,6 if r>.032 else 4,true)
func mound(blob,pt,size,a,col):
	sculpt(blob,pt,size,a,col,15,8,false)
func outcrop(stones,p,r):
	var first=stones.count
	var n=78
	var buds=[]
	for i in 45:
		var phi=PI*(.004+.992*i/44.)
		var y=-cos(phi)
		var radius=pow(sin(phi),.73)
		for j in n:
			var u=j*TAU/n
			var a=sin(5.*u+3.*y)+.63*cos(9.*u+2.*y)
			var w=radius*(1.+radius*(.043*a+.077*cos(3.*u)))
			var normal=Vector3(cos(u)*w,y,-sin(u)*w).normalized()
			var pt=p+r*Vector3(cos(u)*w,.14+.68*y+.057*w*a,-sin(u)*w*.89)
			var edge=.48+.22*cos(u*4.+p.x)+.14*sin(u*7.+p.z)+.094*cos(u*11.)
			# Moss clings to broken crescents at the shoulders, leaving the crown exposed.
			var ridge=radius*(1.+.28*sin(u*4.+y*2.4)+.17*cos(7.*u+p.z))
			var clear=smoothstep(.16,.38,ridge+.115*sin(2.*u))
			var coat=smoothstep(edge-.018,edge+.044,y)*clear
			coat*=smoothstep(-.15,.33,sin(3.*u+1.91*p.z)+.54*cos(5.*u+2.4*y)+.57)
			var pad=.5+.24*cos(pt.x*49.+sin(pt.z*37.))+.24*sin(pt.z*68.+pt.x*12.)
			pt+=r*normal*coat*(.052+.095*pad+.021*sin(pt.x*82.+pt.z*66.))
			pt.y+=r*radius*(.039*cos(3.*u)+.043*sin(5.*u+y*2.))
			var bark=Color("#776457").lerp(Color("#baa78d"),.6+.16*a)
			var moss=Color("#466825").lerp(Color("#acbf31"),.32+.55*pad)
			stones.point(pt,bark.lerp(moss,coat),1.)
			terraces.rock_fuzz(pt,normal,coat,r)

		if i:stones.join_rings(first+(i-1)*n,n)
var shadow_img=Image.create(896,1152,false,Image.FORMAT_R8)
func ground_shade(q,r,amount):
	var centre=Vector2((q.x-112.)*128.,(q.z+8.)*128.)
	var width=r*128.
	for i in range(maxi(0,floori(centre.x-width)),mini(896,ceili(centre.x+width))):
		for j in range(maxi(0,floori(centre.y-width)),mini(1152,ceili(centre.y+width))):
			var a=1.-smoothstep(.1,1.,Vector2(i+.5,j+.5).distance_to(centre)/width)
			if a*amount>shadow_img.get_pixel(i,j).r:shadow_img.set_pixel(i,j,Color(a*amount,0.,0.))

var shafts=shape_lib.new()
func finish_debris():
	rock_finish(stoneset)
	spring_mesh(chips,false)
	twig_finish()
func make_stick(p,d,bend,j):
	p.y=soil_y(p)+.01
	var nodes=[p,p+d*.25-bend*.32,p+d*.52+bend*.17,p+d*.76+bend*.13,p+d+bend*.52]
	for i in range(1,5):
		nodes[i].y=soil_y(nodes[i])+.005+.009*absf(sin(j+i))
	var r=clampf(d.length()*.04,.007,.018)
	stick_limb(nodes,[r,r*.87,r*.71,r*.54,r*.27],j)
	for k in 4:
		for t in 10:ground_shade(nodes[k].lerp(nodes[k+1],t*.1),r*(2.14-.27*k),.56)
	var rear=(nodes[0]-nodes[1]).normalized()
	var side=rear.cross(Vector3.UP).normalized()
	for k in 5:
		var a=TAU*k/5.
		var point=p+(side*cos(a)+Vector3.UP*sin(a))*r*.66
		chips.stem(point,point+rear*r*(.5+.61*absf(sin(k*4.))),r*.12,Color("#da9857"),[1.,1.])
	for k in 5:
		var pt=p+side*(.041+.033*cos(k*2.7+j))+rear*(.09*sin(5.*k+j))
		pt.y=soil_y(pt)+.002
		sculpt(chips,pt,Vector3(.008+.009*absf(sin(k)),.0027,.004),k*1.7,Color("#ad6834"),7,4,true)
	if j%3==0:
		var pt=p+side*.067+rear*.038
		pt.y=soil_y(pt)+.013
		ground_shade(pt,.034,.54)
		var axis=(side*.91+Vector3.UP*.43).normalized()
		sculpt(chips,pt,Vector3(.017,.016,.019),j,Color("#b66929"),14,8,false)
		var seat=pt+axis*.012
		sculpt(chips,seat,Vector3(.016,.013,.017),j,Color("#704020"),14,7,false)
		chips.stem(seat,seat+axis*.021,.0026,Color("#52311d"),[1.,1.])
		for k in 13:
			var spoke=rear.rotated(axis,TAU*k/13.)
			chips.oval(seat+spoke*.014,Vector3(.0038,.0036,.0037),Color("#895533"),1.,6)
	var q=nodes[2]
	var tip=q+d*.24+bend*1.4
	tip.y=soil_y(tip)+.018
	stick_limb([q,q.lerp(tip,.36)+Vector3.UP*.016,tip],[r*.47,r*.33,.002],j+8)
func stick_limb(nodes,radii,salt):
	var anchors=nodes
	var widths=radii
	nodes=[]
	radii=[]
	for k in anchors.size()-1:
		for sub in 8:
			var u=sub*.125
			nodes.append(anchors[k].cubic_interpolate(anchors[k+1],anchors[maxi(0,k-1)],anchors[mini(anchors.size()-1,k+2)],u))
			radii.append(lerpf(widths[k],widths[k+1],u)*(1.+.16*sin((k+u)*3.)))
	nodes.append(anchors.back())
	radii.append(widths.back())
	var start=shafts.count
	var side=Vector3.UP
	var n=51
	var run=0.
	for i in nodes.size():
		if i:run+=nodes[i].distance_to(nodes[i-1])
		var axis=(nodes[mini(i+1,nodes.size()-1)]-nodes[maxi(0,i-1)]).normalized()
		side=side.slide(axis).normalized()
		for k in n:
			var a=k*TAU/n
			var ray=side.rotated(axis,a)
			var pt=nodes[i]+ray*radii[i]*(1.+.082*cos(a*5.+salt)+.071*sin(a*8.+salt+.21*i))
			if i==0:pt-=axis*radii[i]*(.35+.56*sin(a*4.))
			if salt==0:pt+=ray*.0016*sin(a*7.+i*1.2)
			var seam=a*11.+.84*sin(run*47.+salt)+.61*sin(a*5.+run*59.)
			var scale=.5+.5*cos(4.*a+salt+run*117.+sin(a*9.))
			pt+=ray*radii[i]*(.05*sin(seam)+.044*sin(2.*seam+.3)-.047*pow(maxf(0.,cos(seam*2.+run*31.)),4.)+.08*scale*scale)
			shafts.st.set_uv(Vector2(cos(a),sin(a)))
			shafts.st.set_uv2(Vector2(run,0.))
			shafts.point(pt,Color("#482019").lerp(Color("#955127"),.39+.28*cos(7.*a+salt+.12*i)+.13*sin(a*3.+i*1.17)),1.)
		if i:shafts.join_rings(start+(i-1)*n,n)
	for idx in [0,nodes.size()-1]:
		var center=shafts.count
		shafts.st.set_uv(Vector2(.0001,.0001))
		shafts.st.set_uv2(Vector2(0.,1.))
		shafts.point(nodes[idx],Color("#ebbd76"),1.)
		for k in n:
			var ring=start+idx*n
			for z in [center,ring+k,ring+(k+1)%n]:shafts.st.add_index(z)
func log_profile(z,a):
	var shoulder=smoothstep(.12,1.26,absf(z))
	var bend=.046*sin(3.1*z)+.016*sin(7.8*z)
	var twist=a+.11*sin(3.*a+3.*z)+.044*sin(8.8*z+2.*a)
	var t=twist*16.+.54*sin(5.*a+3.8*z)+.38*sin(8.4*z+3.*a)+.24*sin(7.*a-1.84*z)+.23*cos(23.*z-a*4.)
	var groove=pow(.5+.5*cos(t),2.1)*(.63+.33*cos(z*8.+3.*a)+.04*sin(31.*z))
	var seam=pow(.5+.5*sin(2.*t+.9*sin(z*12.+a*6.)),5.)
	var worn=(1.-smoothstep(.28,.64,absf(z)))*smoothstep(.56,.96,cos(a))
	var relief=(.032*sin(a*4.+z*2.)+.027*cos(5.*a-z*3.)-.063*groove-.023*seam)*(1.-.92*worn)
	var width=.265+.047*shoulder+.022*sin(z*5.8)*shoulder
	# Flare the broken shoulders above the banks while leaving the
	# handhold and both landing lines in their original frame.
	var flare=smoothstep(.48,1.74,absf(z))*(.088+.017*sin(7.*z))
	width+=flare*.44
	var height=.280+.024*shoulder+.011*sin(z*8.)*shoulder+flare
	var center=.28+.024*shoulder+.021*sin(4.*z)*shoulder+flare*.86
	var q=Vector3(-.025+bend+width*sin(a)*(1.+relief),center+height*cos(a)*(1.+relief),z-.62)
	# Continue the wear down the vertical wall below the grip. This
	# leaves the contact surface at the crown unaltered.
	q.x+=maxf(0.,-.224-q.x)*.38*(1.-smoothstep(.28,.59,absf(z)))
	return [q,groove,seam,worn]

func log_trim(obj):
	# Build in the collision frame so the worn saddle is at 0.56 m.
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols=160
	var lengthwise=218
	for i in lengthwise+1:
		for j in cols+1:
			var a=j*TAU/cols
			var z=lerpf(-2.19,2.39,i/float(lengthwise))
			var cut=smoothstep(1.92,2.14,absf(z))
			z+=cut*(.042*sin(17.*a)+.06*cos(4.*a))
			var profile=log_profile(z,a)
			var pt=profile[0]
			st.set_color(Color(profile[1],profile[2],profile[3]))
			st.set_normal(Vector3(sin(a),cos(a),0.))
			st.set_uv(Vector2(z*.59,a/TAU))
			st.add_vertex(pt)
			if i and j:
				var k=i*(cols+1)+j
				for v in [k-cols-2,k-cols-1,k,k-cols-2,k,k-1]:st.add_index(v)
	for end_sign in [-1.,1.]:
		var end_z=-2.19 if end_sign<0. else 2.39
		var center=log_profile(end_z,0.)[0].lerp(log_profile(end_z,PI)[0],.5)
		var first=(lengthwise+1)*(cols+1)+(0 if end_sign<0. else cols+2)
		for j in cols+1:
			var a=j*TAU/cols
			var edge_point=log_profile(end_z+.042*sin(17.*a)+.06*cos(4.*a),a)[0]
			st.set_color(Color(0.,0.,.96))
			st.set_normal(Vector3.BACK*end_sign)
			st.set_uv(Vector2(.51+.3*sin(a),.51+.3*cos(a)))
			st.add_vertex(edge_point)
			if j:
				for v in [first+cols+1,first+j-1,first+j]:st.add_index(v)
		st.set_uv(Vector2(.51,.51))
		st.add_vertex(center)
	st.generate_normals()
	st.generate_tangents()
	obj.transform=Transform3D(Basis.IDENTITY,Vector3.DOWN*.10)
	obj.mesh=st.commit()
	obj.name="HeartwoodSaddle"
	var mat=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.shader.code="""shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D ridges:hint_normal,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D weather:repeat_enable,filter_linear_mipmap_anisotropic;
varying vec3 local_pt;
void vertex(){local_pt=VERTEX;}
void fragment(){
 vec2 p=UV*vec2(1.2,1.86);
 p.y+=.017*sin(p.x*10.+p.y*16.)+.009*cos(p.x*20.+p.y*9.);
 vec3 detail=texture(grain,p).rgb;
 // Narrow, flowing grain over the rubbed shoulder. Break up the
 // long grain of the bark with a second, cross-cut sample.
 float wave=.037*sin(9.*p.x+16.*p.y)+.017*sin(p.x*16.+34.*p.y);
 vec2 fibres=vec2(p.y*3.25+wave,p.x*.53);
 float slow=texture(grain,fibres).r;
 float short_grain=texture(grain,fibres*vec2(2.75,2.11)+.35).g;
 float shade=smoothstep(.012,.25,detail.r*.25+slow*.49+short_grain*.37);
 float seam=COLOR.r;
 float wear=COLOR.b;
 vec3 bark=mix(vec3(.129,.042,.017),vec3(.432,.196,.071),shade);
 bark=mix(bark,vec3(.51,.239,.092)*(.76+.32*shade),.68*wear);
 bark*=1.-(.58*seam+.17*COLOR.g)*(1.-.86*wear);
 float strip=UV.y*43.+.31*sin(UV.x*15.+UV.y*38.)+.17*sin(UV.x*23.+UV.y*15.)+.15*shade;
 float crack=(1.-smoothstep(.014,.126,abs(fract(strip)-.5)))*smoothstep(.06,.68,shade);
 bark*=1.+(.049*sin(TAU*strip)-.29*crack)*(1.-.87*wear);
 // Fine checks twist around the grip. Darken the shelf under each
 // moss shoulder without painting over the worn centre.
 float warp=sin(8.*p.x+4.*p.y)+.37*cos(21.*p.x+11.*p.y);
 float stria=p.y*32.+.53*warp+.31*shade+.19*sin(p.y*66.+p.x*11.);
 float check=abs(fract(stria)-.5);
 float band=texture(grain,p.yx*vec2(4.1,1.92)).r;
 float line=(1.-smoothstep(.016,.135,check))*smoothstep(.035,.212,band);
 float base=smoothstep(.40,.83,abs(local_pt.z+.62)+.13*shade)*smoothstep(.254,.528,local_pt.y);
 bark*=.85+.19*shade+.043*cos(6.283*stria)-.28*line-.23*base-.12*wear;
 // Short polished fibres follow the long axis across the worn centre.
 float ridge=texture(grain,vec2(p.y*2.12+.09*warp,p.x*.46)).r;
 float fibre=texture(grain,vec2(p.y*5.31+.13*warp,p.x*.87)).g;
 float glint=smoothstep(.093,.33,ridge)*smoothstep(.15,.45,fibre);
 bark=mix(bark,vec3(.47,.212,.08)*(.66+.64*ridge+.33*fibre),.46*wear);
 bark+=vec3(.084,.045,.016)*glint;
 bark*=.31+.69*smoothstep(.021,.245,local_pt.y);
 float edge_grain=texture(grain,vec2(p.y*1.62+.048*warp,p.x*.9)).r;
 float scratch=texture(grain,vec2(p.y*8.92+.048*warp,p.x*2.1)).g;
 bark*=.81+.39*edge_grain+.41*scratch;
 float curl=texture(grain,p.yx*vec2(4.9,2.23)+vec2(.09*warp,.13)).r;
 bark*=.89+.23*smoothstep(.073,.216,curl);
 bark+=vec3(.042,.024,.012)*smoothstep(.10,.39,scratch)*smoothstep(.08,.35,edge_grain);
 ALBEDO=bark;
 NORMAL_MAP=texture(ridges,p).rgb;
 NORMAL_MAP_DEPTH=mix(.36,.16,wear);
 vec2 surface=texture(weather,p).rg;
 AO=mix(.76,1.,surface.r);
 ROUGHNESS=mix(.8,surface.g,.47)-.15*wear;
 SPECULAR=.13;
}"""
	mat.set_shader_parameter("grain",tex("bark","B"))
	mat.set_shader_parameter("ridges",tex("bark","N"))
	mat.set_shader_parameter("weather",tex("bark","ORM"))
	obj.material_override=mat
	# Several unequal colonies, interrupted edges and descending tufts.
	var tufts=SurfaceTool.new()
	tufts.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng=RandomNumberGenerator.new()
	rng.seed=382
	var index=0
	for sign_z in [-1.,1.]:
		for i in 132:
			var along=rng.randf_range(.62,2.06 if sign_z<0. else 2.25)
			var z=along*sign_z
			var a=rng.randf_range(-.94,.97)+.35*sin(z*6.)+.17*cos(12.*z)
			var rad=rng.randf_range(.044,.133)
			var extent=smoothstep(.39,.91,along)
			var radius=rad*(.6+.4*extent)
			var thick=radius*rng.randf_range(.48,.81)
			# The butterfly has one patch of exposed bark on the upper fork.
			# Draw all randoms first so the other colonies do not move.
			if Vector2((z-1.72)*.93,a*.35).length()<.272+radius:continue
			for ring in 7:
				var pitch=ring*PI/12.
				for j in 15:
					var phi=j*TAU/14.
					var spread=radius*sin(pitch)*(1.+.14*sin(phi*5.+z*15.)+.065*cos(3.*phi+a))
					var ang=a+spread*cos(phi)*3.38
					var coord=z+spread*sin(phi)*1.25
					var anchor=log_profile(coord,ang)[0]
					var outward=Vector3(sin(ang),cos(ang),0.)
					var bulge=thick*cos(pitch)-.013+.005*sin(6.*phi)*sin(pitch)
					var pt=anchor+outward*bulge
					tufts.set_uv(Vector2(.21,cos(pitch)))
					tufts.set_normal((outward+Vector3(cos(ang)*cos(phi),-sin(ang)*cos(phi),sin(phi))*sin(pitch)*.75).normalized())
					tufts.add_vertex(pt)
					if ring and j:
						for v in [index-16,index-15,index,index-16,index,index-1]:tufts.add_index(v)
					index+=1
			# Broad little leaves on top of the cushions create a soft, broken edge.
			for tuft in 11:
				var f=TAU*(tuft*.382+z)
				var spread=radius*sqrt(tuft/12.)*.87
				var ang=a+spread*cos(f)*3.38
				var coordinate=z+spread*sin(f)*1.25
				var up_dir=Vector3(sin(ang),cos(ang),0.)
				var across_pad=Vector3(cos(ang),-sin(ang),0.)
				var anchor=log_profile(coordinate,ang)[0]+up_dir*(thick*sqrt(1.-spread*spread/(radius*radius))-.018)
				for leaf in 4:
					var phi=leaf*1.572+f
					var away=across_pad*cos(phi)+Vector3.BACK*sin(phi)
					var side=away.cross(up_dir)
					var h=.010+.009*(.5+.5*sin(3.*f+float(leaf)))
					var tip=anchor+(up_dir+away*.73)*h
					var mid=anchor+up_dir*h*.82+away*h*.28
					for k in [anchor,mid-side*h*.128,tip,mid+side*h*.128]:
						tufts.set_uv(Vector2(2.9 if k==tip else 2.24,.95 if k!=anchor else .12))
						tufts.set_normal((up_dir+away*.39).normalized())
						tufts.add_vertex(k)
					for v in [index,index+1,index+2,index,index+2,index+3]:tufts.add_index(v)
					index+=4
	var carpet_log=MeshInstance3D.new()
	carpet_log.name="LogColonies"
	carpet_log.mesh=tufts.commit()
	carpet_log.material_override=moss_material(2)
	obj.add_child(carpet_log)
func rock_finish(builder):
	var mat=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.shader.code="""shader_type spatial;
render_mode cull_disabled;
uniform sampler2D rock:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
varying vec3 pos;
varying vec3 n;
void vertex(){pos=VERTEX;n=NORMAL;}
vec3 rock_palette(float hue){return mix(vec3(.043,.088,.012),vec3(.331,.355,.038),clamp(hue,0.,1.));}
uniform sampler2D nap_map:repeat_enable,filter_linear_mipmap;
vec4 nap_sample(vec3 q){
 vec2 st=q.xz+q.y*vec2(.47,.81);
 return mix(texture(nap_map,st*1.95),texture(nap_map,q.zy*1.67+q.x*vec2(-1.28,1.45)),.43);
}
vec3 coat_color(vec4 texel,float lightness){
 float g=.08+.51*texel.b+.26*lightness;
 vec3 c=rock_palette(g);
 return c*(.79+.30*texel.a)+vec3(.014,.015,.002)*smoothstep(.55,.94,texel.a);
}

void fragment(){
 vec2 uv=pos.xz+pos.y*vec2(.61,.82);
 vec3 sample_col=texture(rock,uv*1.76).rgb;
 float v=smoothstep(.042,.27,sample_col.g);
 float detail=texture(rock,uv*4.7).g;
 vec3 c=COLOR.rgb*(.53+.64*v+.41*smoothstep(.03,.3,detail));
 c=mix(c,vec3(.127,.136,.039),.48*smoothstep(.157,.34,sample_col.g+.45*detail)*(1.-smoothstep(.23,.78,n.y)));
 float lode=abs(sin(dot(pos,vec3(66.,77.,-51.))+.56*v));
 c+=vec3(.097,.079,.06)*(1.-smoothstep(.02,.16,lode))*smoothstep(.28,.66,v);
 float coat=smoothstep(.013,.095,COLOR.g-COLOR.r);
 ALBEDO=mix(c,coat_color(nap_sample(pos),.22+.39*v),coat);
 ROUGHNESS=.78+.11*v;
 SPECULAR=.19;
}"""
	mat.set_shader_parameter("nap_map",nap_atlas())
	mat.set_shader_parameter("rock",tex("stone","B"))
	install(builder.finish(),mat)

const MOSS_STAGE=4
var moss_shader:Shader
func nap_atlas():
	return _texture(_compact_map_path(dir+"moss/Velvet.png"))
var moss_family={}
func moss_material(kind):
	if not moss_shader:
		moss_shader=Shader.new()
		var source=load(dir+"art_direction/moss.gdshader").code
		moss_shader.code=source
	if not moss_family.has(kind):
		var m=ShaderMaterial.new()
		m.shader=moss_shader
		m.set_shader_parameter("nap_map",nap_atlas())
		m.set_shader_parameter("kind",kind)
		m.set_shader_parameter("stage",MOSS_STAGE)
		moss_family[kind]=m
	return moss_family[kind]
func carpet(label,kind,origin):
	var item=load(dir+"moss/Field.gd").new()
	item.name=label+"Moss"
	scene.add_child(item)
	item.position=origin
	item.configure(dir+"moss/"+label+".bin",moss_material(kind),self,kind)
	adapted.append(item)
	if kind==1 or kind==4:pads.append_array(item.materials)
	return item
func load_bed(label):
	carpet(label,1 if label=="Soil" else 2,BASE_PT)

func twig_finish():
	var mat=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.shader.code="""shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
varying vec3 rest;
void vertex(){rest=VERTEX;}
float hash21(vec2 p){
 vec3 q=fract(p.xyx*vec3(.1031,.11369,.13787));q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);
}
float grain_noise(vec2 p){
 vec2 i=floor(p),f=fract(p);
 f=f*f*(3.-2.*f);
 return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),mix(hash21(i+vec2(0,1)),hash21(i+1.),f.x),f.y);
}
void fragment(){
 float a=atan(UV.y,UV.x)+3.141593, t=UV2.x;
 vec2 uv=vec2(a*.15915494,t*2.7);
 vec3 bark=texture(grain,uv).rgb;
 float ridge=sin(11.*a+.63*sin(36.*t)+bark.r*4.);
 vec3 toned=mix(vec3(.061,.019,.01),vec3(.34,.142,.052),smoothstep(.015,.36,bark.r));
 ALBEDO=mix(COLOR.rgb,toned,.61)*(.96+.17*ridge);
 float bend=grain_noise(vec2(a*2.2,t*46.));
 float plate=grain_noise(vec2(a*3.5+sin(t*63.),t*71.));
 float turn=a*2.7056+bend*.77+.16*sin(t*51.+a*3.)+.25*plate;
 float chips=grain_noise(vec2(turn*4.,t*98.));
 float channel=abs(fract(turn+.16*chips)-.5);
 float crack=(1.-smoothstep(.026,.16,channel))*(.22+.78*smoothstep(.23,.65,plate));
 float lip=exp(-abs(channel-.17)*16.);
 float patch=grain_noise(vec2(turn*1.4,t*25.));
 float splinter=grain_noise(vec2(turn*11.,t*63.));
 float brightness=.16+.25*patch+.15*chips+.21*splinter+.12*lip-.24*crack+.076*ridge+.08*plate;
 float scale=grain_noise(vec2(turn*2.1+patch,t*208.+turn*.28));
 brightness+=.13*(scale-.5);
 ALBEDO=mix(vec3(.039,.011,.008),vec3(.312,.139,.05),smoothstep(.025,1.,brightness))*.83+.19*toned;
 float faded=smoothstep(.54,.83,plate*.55+scale*.45);
 ALBEDO=mix(ALBEDO,vec3(.32,.207,.113),faded*.43);
 ALBEDO*=.89+.11*smoothstep(0.,.037,t);
 float relief=.00063*(brightness+.32*lip-.15*crack);
 vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
 vec3 s=cross(dy,NORMAL),q=cross(NORMAL,dx);
 float det=dot(dx,s);
 vec3 grad=sign(det)*(dFdx(relief)*s+dFdy(relief)*q)/max(abs(det),1e-10);
 NORMAL=normalize(NORMAL-.71*grad/(1.+length(grad)));
 if(UV2.y>.001)ALBEDO=vec3(.49,.253,.09)*(.83+.12*cos(28.*UV2.y)+.07*sin(9.*a));
 ROUGHNESS=.85;
 SPECULAR=.17;
}"""
	mat.set_shader_parameter("grain",tex("bark","B"))
	install(shafts.finish(),mat)

var full_beds=[]
var adapted=[]
const SHOTS=["soil","rise","bark","retreat","trail"]
func change_mode(mode):
	for obj in full_beds:obj.visible=mode==0
	for obj in adapted:
		obj.visible=mode==1
		obj.active=mode==1
func select_lod():
	var tris=0
	var full=0
	for obj in adapted:
		obj.update_eye(cam.global_position)
		tris+=obj.selected
		full+=obj.full
	var counts=[]
	for patch in adapted:counts.append([str(patch.name),patch.layers.duplicate()])

func stone_coat():
	var mat=ShaderMaterial.new()
	mat.shader=Shader.new()
	mat.shader.code="""shader_type spatial;
uniform sampler2D mineral:source_color;
uniform sampler2D cracks:hint_normal;
uniform sampler2D blanket:source_color,repeat_enable;
varying vec3 ground_point;
varying vec3 slope_dir;
void vertex(){
 ground_point=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 slope_dir=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
vec3 rock_palette(float hue){return mix(vec3(.043,.088,.012),vec3(.331,.355,.038),clamp(hue,0.,1.));}
uniform sampler2D nap_map:repeat_enable,filter_linear_mipmap;
vec4 nap_sample(vec3 q){
 vec2 st=q.xz+q.y*vec2(.47,.81);
 return mix(texture(nap_map,st*1.95),texture(nap_map,q.zy*1.67+q.x*vec2(-1.28,1.45)),.43);
}
vec3 coat_color(vec4 texel,float lightness){
 float g=.08+.51*texel.b+.26*lightness;
 vec3 c=rock_palette(g);
 return c*(.79+.30*texel.a)+vec3(.014,.015,.002)*smoothstep(.55,.94,texel.a);
}

void fragment(){
 vec3 w=ground_point;
 vec2 st=w.xz+w.y*vec2(.38,.64);
 vec3 stratum=texture(mineral,UV).rgb;
 float iron=dot(stratum,vec3(.36,.52,.12));
 float bloom=texture(blanket,st*2.16).g;
 float roll=.14*sin(21.*st.x+sin(41.*st.y))+.11*cos(37.*st.y-9.*w.x);
 float cap=smoothstep(.73,.92,slope_dir.y*.75+roll+.59*bloom+.13*sin(st.x*8.+st.y*12.));
 float split=smoothstep(.055,.19,iron+.029*sin(25.*st.x+roll*4.));
 vec3 shell=mix(vec3(.033,.021,.028),vec3(.143,.101,.085),.69*split+.31*smoothstep(.04,.24,iron));
 shell*=.71+.47*texture(mineral,UV*2.13).r;
 vec3 velvet=coat_color(nap_sample(w),.27+.51*bloom);
 ALBEDO=mix(shell,velvet,cap);
 ALBEDO*=mix(.73,1.,smoothstep(-.055,.174,w.y));
 NORMAL_MAP=texture(cracks,UV).rgb;
 NORMAL_MAP_DEPTH=mix(.79,.25,cap);
 // Gentle warm bounce on the mineral faces. Cool skylight still reaches the crevices.
 EMISSION=ALBEDO*vec3(.143,.091,.055)*mix(.52,1.,smoothstep(.01,.18,w.y));
 ROUGHNESS=mix(.69,.92,cap);
 SPECULAR=.225;
}"""
	mat.set_shader_parameter("nap_map",nap_atlas())
	mat.set_shader_parameter("mineral",tex("stone","B"))
	mat.set_shader_parameter("cracks",tex("stone","N"))
	mat.set_shader_parameter("blanket",tex("moss","B"))
	return mat

const WOOD_PATH = [Vector2(-39.,7.),Vector2(-14.,7.),Vector2(-3.,1.5),Vector2(-.96,.47),Vector2(.0,.0),Vector2(.94,-1.54),Vector2(1.65,-3.4),Vector2(3.61,-6.15),Vector2(7.,-13.),Vector2(17.,-20.),Vector2(30.,-21.),Vector2(36.,-36.),Vector2(46.,-47.),Vector2(51.,-48.33)]
# Same two approaches and centre line as the terrain. The blend at the
# fallen log must follow the curved walking surface under the shoes.
func trail_distance(point:Vector3) -> float:
	var q:=Vector2(point.x-115.,point.z+2.)
	var dist:=100.
	for k in WOOD_PATH.size()-1:
		var on_line:=Geometry2D.get_closest_point_to_segment(q,WOOD_PATH[k],WOOD_PATH[k+1])
		dist=minf(dist,q.distance_to(on_line))
	return lerpf(dist,absf(trail_clearance(point)),1.-smoothstep(7.,11.,q.length()))

func trail_clearance(q):
	var d=q-(Vector3(115,0,-2)-across*.62)
	var u=d.dot(forward)
	return (d.dot(across)-trail_bend(u))*(.83 if u>1.42 else 1.)
func edge_plant(m,limit):
	var offset=trail_clearance(m.global_position)
	if absf(offset)>=limit:return
	var side=1. if offset>=0 else -1.
	var move=(limit-absf(offset))
	m.global_position+=across*side*move
	m.scale*=1.-.23*move/limit
func wardrobe(part):
	for i in part.mesh.get_surface_count():
		var mat=part.get_active_material(i)
		if not mat:continue
		if mat is StandardMaterial3D:
			var label=mat.resource_name.to_lower()
			if not ("shorts | lavender" in label or "hoodie" in label or "knit" in label or "scarf" in label or "chestnut" in label):continue
			var cloth=mat.duplicate()
			if "hoodie" in label:
				cloth.albedo_color*=Color(.74,.955,.905)
			if "scarf" in label:cloth.albedo_color*=Color(.99,.78,.73)
			var hair="hair" in str(part.name).to_lower() or "chestnut" in str(part.name).to_lower()
			cloth.roughness=.54 if hair else .83
			cloth.metallic_specular=.29 if hair else .17
			cloth.rim_enabled=true
			cloth.rim=.27 if hair else .065
			cloth.rim_tint=.66
			if hair or "chestnut" in label:part.set_surface_override_material(i,cloth)
			else:tailor(part,i,cloth,label)
var eased_walk=Vector3.ZERO
func follow_walk(t,p,origin):
	var rise=smoothstep(3.12,5.00,t)
	var land=smoothstep(5.39,6.17,t)
	var turn=smoothstep(5.53,8.47,t)
	var sweep=rise*(1.-turn)
	var h=.62+.55*rise-.55*land
	if eased_walk==Vector3.ZERO:eased_walk=p
	eased_walk=eased_walk.lerp(p,.24)
	var pivot=eased_walk+Vector3.UP*(h-eased_walk.y)
	pivot+=forward*(.29-.18*rise)+view_axis*.20*turn
	var radius=2.52+.18*sweep+.06*turn
	var theta=.57+.46*sweep-.15*turn
	cam.position=pivot+radius*(across*sin(theta)-forward*cos(theta))+Vector3.UP*(.73+.49*rise-.36*turn)
	cam.look_at(pivot)
	cam.fov=50.0+1.35*rise


const ART=2
func tailor(part,i,cloth,label):
	var mat=ShaderMaterial.new()
	mat.shader=weave
	mat.set_shader_parameter("dye",Color("#ed604e") if "coral" in label else cloth.albedo_color)
	if cloth.albedo_texture:mat.set_shader_parameter("pattern",cloth.albedo_texture)
	mat.set_shader_parameter("mint",1. if "hoodie" in label else 0.)
	mat.set_shader_parameter("rib",1. if "rib" in label else 0.)
	mat.set_shader_parameter("scarf",1. if "scarf" in label or "coral" in label else 0.)
	mat.set_shader_parameter("refine",float(ART-1))
	part.set_surface_override_material(i,mat)
	var arr=part.mesh.surface_get_arrays(i)
	var box=AABB(arr[0][0],Vector3.ZERO)
	for v in arr[0]:box=box.expand(v)

var weave=Shader.new()
var foliage=load(dir+"leaflod/Levels.gd").new()
var clover_source=load(dir+"art_direction/Botany/Clover.gd")
var fern_source=load(dir+"art_direction/Botany/Fern.gd")
var shrub_source=load(dir+"art_direction/Botany/Shrub.gd")
var clover_mat
var fern_shader_lod
var shrub_shader_lod
var fern_sets=[[],[],[]]
var shrub_sets=[[],[],[]]
var fruit_meshes=[]
func leaf_material_lod(file):
	var m=ShaderMaterial.new()
	m.shader=Shader.new()
	var code=LEAF_WIND
	m.shader.code=code+FileAccess.get_file_as_string(dir+"art_direction/Botany/"+file+".inc")
	winds.append(m)
	return m
func prepare_leaf_lods():
	clover_mat=leaf_material_lod("Clover")
	_clover_field=preload("res://features/hollow/woodland/clover_beds.gd").new()
	_clover_field.prepare(clover_mat)
	winds.append(_clover_field.material)
	fern_shader_lod=leaf_material_lod("Fern")
	shrub_shader_lod=leaf_material_lod("Shrub")
	for tier in 3:
		var mesh=SphereMesh.new()
		mesh.radial_segments=[12,8,5][tier]
		mesh.rings=[7,4,2][tier]
		fruit_meshes.append(mesh)
const CloverSurface := preload("res://features/hollow/woodland/clover_surface.gd")
var _clover_tiers := []
var _clover_field

func clover_bed(records):
	# Materials mounted in the live woodland share the animated grids.
	# Standalone sculpting studies and plain-material callers still
	# receive full form meshes, suitable for CPU surface inspection.
	if _clover_field:
		if batch_due():await next_batch
		_clover_field.add(records,foliage)
		return
	var meshes=[]
	for tier in 3:
		if tier == _clover_tiers.size():
			_clover_tiers.append(CloverSurface.Tier.new(tier))
		var gen := CloverSurface.new(_clover_tiers[tier],records.size())
		for entry in records:
			if batch_due():await next_batch
			gen.add(entry)
		if batch_due():await next_batch
		meshes.append(gen.finish())
	if batch_due():await next_batch
	foliage.add_set(0,meshes,clover_mat,[Transform3D.IDENTITY],.165,records.size())
func add_trail_clover(records,base,h,a,g):
	var axis=Vector3(cos(a),0,sin(a))
	var tip=base+Vector3.UP*h+axis*h*.32
	var leaves=[]
	for k in 3:
		var out=axis.rotated(Vector3.UP,k*TAU/3.)
		var length_=h*(.73+.16*sin(a+k))
		var tint=Color("#155238").lerp(Color("#c3d544"),clampf(g.randf_range(.04,.53)+h*1.26+.09*sin(k+a),.03,.94))
		leaves.append([(out+Vector3.UP*(.36+.32*sin(k+a)+.15*cos(a*2.)))*length_,tint,.62+.38*cos(a*3.+k)])
	records.append([base-Vector3.UP*.03,tip,.0042,a,leaves])
func bush_patch(records,centre,canes):
	var label := "cane%02d"%_berry_patch
	_berry_patch+=1
	var meshes := nursery.models(label)
	if meshes.is_empty():
		meshes = await _carve_bush(records,centre,canes)
		nursery.remember(label,meshes)
	foliage.add_set(3,meshes,shrub_shader_lod,[Transform3D(Basis.IDENTITY,centre)],.247)

func _carve_bush(records,centre,canes):
	var meshes=[]
	for tier in 3:
		var gen=shrub_source.new()
		gen.tier=tier
		gen.begin()
		# The woody stems, tender shoots and fruit trusses now ride the same
		# gust and contact displacement as the leaves attached to them.
		for cane in canes:
			if batch_due():await next_batch
			var points=[]
			var hues=[]
			for j in cane[0].size():
				points.append(cane[0][j]-centre)
				hues.append(Color("#653e23").lerp(Color("#9aa243"),1.-smoothstep(.003,.009,cane[1][j])))
			var tangent=(points[1]-points[0]).normalized()
			gen.tube(points,cane[1],hues,tangent.cross(Vector3(.1,.17,.87)).normalized())
		for leaf in records:
			if batch_due():await next_batch
			var scale_leaf=.96+.21*sin(leaf[5]*2.45+leaf[0].y*4.)
			gen.blade(leaf[0]-centre,leaf[1],leaf[2]*1.05*scale_leaf,leaf[3]*[1.08,1.12,1.17][tier]*scale_leaf,leaf[4],leaf[5])
			if int(leaf[5]*31.)%5==0:
				var fill=(leaf[1].rotated(Vector3.UP,1.92)-Vector3.UP*.39).normalized()
				gen.blade(leaf[0]-centre,fill,leaf[2]*.865,leaf[3]*.84,leaf[4].darkened(.235),leaf[5]+1.34)
		if batch_due():await next_batch
		meshes.append(gen.finish())
	return meshes

# Grow out of the sheltered edge of a bank. Short pinnae, pale new
# growth and larger raised crowns use the same arm probes as the main bed.
func woodland_colonies():
	var g=RandomNumberGenerator.new()
	g.seed=84611
	for cluster in [[-1.92,-1.52,.181],[-2.07,-1.12,.225],[-1.36,-.32,.14],[-.61,.42,.18],[1.32,.83,.205],[-.21,1.59,.19],[1.5,2.49,.245],[1.57,3.01,.222],[1.79,3.27,.16],[.07,3.76,.21]]:
		var records=[]
		for j in 7:
			var angle=j*2.4+cluster[0]
			var r=.075*sqrt(j)
			var pt=grove_pt(cluster[0]+r*cos(angle),cluster[1]+.75*r*sin(angle))
			var height=cluster[2]*(1.17 if j==0 else .72+.25*cos(j*2.6))
			add_trail_clover(records,pt,height,angle,g)
		if batch_due():await next_batch
		await clover_bed(records)
	# Two finger-height fronds enter the walk line, the other clusters sit
	# against roots and fallen timber. Keep Chibi's forward sightline open.
	for e in [[-1.72,-1.16,2,.80,.97],[-1.29,-.42,1,.88,.78],[-.66,.36,2,.68,.61],[1.19,.72,1,.81,.92],[.039,1.41,1,1.106,1.41],[.07,1.72,2,.70,.64],[1.013,2.07,0,1.12,1.36],[1.40,2.61,2,.57,.65],[1.74,3.04,0,1.19,.97],[1.94,3.23,2,.94,.67],[1.68,3.52,1,.87,.80],[-.37,3.43,1,1.17,.98]]:
		var pt=grove_pt(e[0],e[1])-Vector3.UP*.026
		fern_sets[e[2]].append(Transform3D(Basis(Vector3.UP,2.7*e[1]).scaled(Vector3(e[3],e[4],e[3]*.92)),pt))

# Ground the three large freestanding trunks on the outside of the
# banks. Low ferns continue into the shade between the raised roots.
func shade_garden():
	var g:=RandomNumberGenerator.new()
	g.seed=5715
	for foot in [Vector3(119,0,.55),Vector3(111,0,-5.6),Vector3(120,0,-5.8)]:
		for i in 32:
			var a:=i*2.4
			var p:Vector3=foot+Vector3(cos(a),0,sin(a))*g.randf_range(.73,2.16)
			if margins.clearance(p)<2.42:continue
			p.y=soil_y(p)-.025
			var length_:=g.randf_range(.78,1.47)
			var tr:=Transform3D(Basis(Vector3.UP,a).scaled(Vector3(1.,.82,1.)*length_),p)
			if i%4==0:shrub_sets[i%3].append(tr)
			else:fern_sets[i%3].append(tr)

# Uneven colonies continue around the bend toward the bank. Keep
# clear of both the trampled centre and the invitation at the pitch.
func wayside():
	var g:=RandomNumberGenerator.new()
	g.seed=41824
	for segment in [0,3,4,5,6]:
		var a:Vector2=margins.CENTERLINE[segment]
		var b:Vector2=margins.CENTERLINE[segment+1]
		var cross_dir:Vector2=a.direction_to(b).orthogonal()
		for i in int(a.distance_to(b)*1.72):
			var side:=1. if i%2==1 else -1.
			var q:=a.lerp(b,g.randf())+cross_dir*side*g.randf_range(1.65,5.8)
			if q.x < -36. or q.y < -44.:continue
			var count_=g.randi_range(4,11)
			for j in count_:
				var pt:=q+Vector2.from_angle(j*2.4)*.48*sqrt(j)
				var p:=BASE_PT+Vector3(pt.x,0,pt.y)
				var gap:float=margins.clearance(p)
				if gap<1.24 or pt.x>45.:continue
				p.y=soil_y(p)-.026
				var h:=g.randf_range(.69,1.42)*smoothstep(.79,1.68,gap)
				var tr:=Transform3D(Basis(Vector3.UP,g.randf()*TAU).scaled(Vector3(h,h*.86,h)),p)
				if gap>1.85 and j%3==0:shrub_sets[(i+j)%3].append(tr)
				else:fern_sets[(i+j)%3].append(tr)

func _tufts(bush: bool,style: int) -> Array:
	var label := ("shrub%d" if bush else "fern%d")%style
	var meshes := nursery.models(label)
	if meshes.is_empty():
		for tier in 3:
			if batch_due():await next_batch
			var plant=shrub_source.new() if bush else fern_source.new()
			plant.tier=tier
			meshes.append(plant.grow(style) if bush else plant.fern(style))
		nursery.remember(label,meshes)
	return meshes

func plant_edges():
	wayside()
	shade_garden()
	await woodland_colonies()
	for style in 3:
		var fronds=await _tufts(false,style)
		if batch_due():await next_batch
		var shrubs=await _tufts(true,style)
		if batch_due():await next_batch
		foliage.add_set(1,fronds,fern_shader_lod,fern_sets[style],.157)
		# Near the outside bends, keep the lower banks below face height
		# when the player runs through them. Tall canes stay farther back.
		for i in shrub_sets[style].size():
			var pose:Transform3D=shrub_sets[style][i]
			pose.basis.y*=margins.shrub_height(pose.origin)
			shrub_sets[style][i]=pose
		foliage.add_set(2,shrubs,shrub_shader_lod,shrub_sets[style],.204)
	foliage.select(cam)

const POLISH=true
var wood_detail=0
var back_bark
var trees_done=0
func woodland_tree(p,h,w,d,i,azimuth=null):
	if back_bark==null:
		back_bark=ShaderMaterial.new()
		back_bark.shader=Shader.new()
		back_bark.shader.code="""shader_type spatial;
render_mode cull_disabled;
varying vec3 pos;
varying float slope;
uniform sampler2D bark_grain:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
float rand2(vec2 p){
 vec3 a=fract(p.xyx*vec3(.1031,.103,.0973));
 a+=dot(a,a.yzx+33.33);
 return fract((a.x+a.y)*a.z);
}
float grain(vec2 p){
 vec2 i=floor(p),u=fract(p);
 u=u*u*(3.-2.*u);
 return mix(mix(rand2(i),rand2(i+vec2(1,0)),u.x),mix(rand2(i+vec2(0,1)),rand2(i+1.),u.x),u.y);
}
void vertex(){
 pos=VERTEX;
 slope=NORMAL.y;
 float angle=atan(pos.z,pos.x);
 float strand=angle*14.+1.3*sin(3.*angle+pos.y*2.3)+.71*sin(6.*angle-pos.y*4.2);
 float height=smoothstep(.17,.66,pos.y)*(1.-smoothstep(1.7,2.8,pos.y));
 float rib=.011*sin(5.*angle+pos.y*1.4)+.014*cos(strand)-.016*pow(.5+.5*sin(2.*strand),4.);
 VERTEX+=NORMAL*rib*height;
}
vec3 rock_palette(float hue){return mix(vec3(.043,.088,.012),vec3(.331,.355,.038),clamp(hue,0.,1.));}
uniform sampler2D nap_map:repeat_enable,filter_linear_mipmap;
vec4 nap_sample(vec3 q){
 vec2 st=q.xz+q.y*vec2(.47,.81);
 return mix(texture(nap_map,st*1.95),texture(nap_map,q.zy*1.67+q.x*vec2(-1.28,1.45)),.43);
}
vec3 coat_color(vec4 texel,float lightness){
 float g=.08+.51*texel.b+.26*lightness;
 vec3 c=rock_palette(g);
 return c*(.79+.30*texel.a)+vec3(.014,.015,.002)*smoothstep(.55,.94,texel.a);
}

void fragment(){
 float a=UV.x*TAU;
 float heading=atan(pos.z,pos.x);
 float axial=heading*2.546479+pos.y*.24+.41*sin(heading*3.+pos.y*1.8)+.24*sin(heading*7.-pos.y*2.7);

 float y=UV.y;
 float root=COLOR.b;
 float phase=dot(pos,vec3(2.7,.84,1.9));
 vec2 g=vec2(pos.x+pos.z*.75,pos.y-pos.z*.67);
 float slow=grain(g*3.2);
 float rough=grain(g*27.);
 float dust=grain(g*91.);
 float warp=.031*sin(a*3.+y*3.)+.014*sin(a*6.-y*6.)+.012*(slow-.5)+.006*sin(y*17.+a*2.);
 vec2 ring=vec2((UV.x-.616)*3.36,y-.731);
 ring.x+=.026*sin(ring.y*13.);
 float knot=length(ring*vec2(1.,.81))+.006*(rough-.5);
 vec3 eye=pos-vec3(-.65,1.08,-.16);
 knot=length(vec2(dot(eye.xz,vec2(.24,-.97)),eye.y*.69))+.009*rough;
 float strength=(1.-smoothstep(.043,.157,knot))*smoothstep(.12,.45,-pos.x);
 float flow=mix(4.7*pos.x+3.65*pos.z+.51*sin(pos.y*3.6)+.22*slow,axial+.25*slow,root);
 float anchored=(1.-smoothstep(.80,1.37,length(pos.xz)))*(1.-smoothstep(1.60,2.53,pos.y));
 float local=axial+.17*slow+.048*rough;
 float circle=heading*2.546479;
 vec2 stripe=vec2(local,pos.y*.86);
 float streak=grain(stripe*vec2(9.,6.));
 float chips=grain(stripe*vec2(21.,17.));
 float fine=grain(stripe*vec2(56.,32.));
 float fork=grain(stripe*vec2(3.,4.));
 local+=.17*fork+.048*streak+.018*chips;
 float furrow=abs(fract(local)-.5);
 float splinter=sin(6.283*(local*4.+.18*slow+.082*rough));

 float wave=flow+.085*sin(phase*4.+flow*6.283)+.064*rough;
 float valley=abs(fract(wave)-.5);
 float cut=(1.-smoothstep(.008,.102,valley))*(.35+.65*smoothstep(.12,.6,slow));
 float lip=exp(-abs(valley-.132)*17.);
 float fibre=sin(6.283*(wave*3.+.23*slow+.12*sin(y*14.)))*(1.-smoothstep(.025,.15,fwidth(flow)));
 float rootline=(1.-smoothstep(.008,.121,furrow))*(.36+.56*slow);
 cut=mix(cut,rootline,anchored);
 lip=mix(lip,exp(-abs(furrow-.162)*14.),anchored);
 fibre=mix(fibre,splinter,anchored);
 float value=.22+.32*mix(COLOR.r,.55,anchored)+.31*slow+.115*rough+.052*fibre+.065*dust+.105*lip-.232*cut;
 value=mix(value,.24+.29*smoothstep(.015,.09,knot)+.095*sin(knot*175.+1.)+.056*rough,strength);
 float small=abs(fract(2.*local+fork*.63+.09*rough)-.5);
 float crack=(1.-smoothstep(.013,.085,small))*smoothstep(.35,.69,streak);
 float relief=(.54*streak+.26*chips+.2*fine-.5);
 value+=.34*relief-.113*crack+.056*exp(-abs(small-.091)*24.);
 float bump=.009*(lip-cut)+.003*relief-.0025*crack;
 vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
 vec3 u=cross(dy,NORMAL),v=cross(NORMAL,dx);
 float det=dot(dx,u);
 vec3 grad=sign(det)*(dFdx(bump)*u+dFdy(bump)*v)/max(abs(det),1e-9);
 NORMAL=normalize(NORMAL-.64*grad/(1.+length(grad)));
 vec3 bark=mix(vec3(.067,.019,.012),vec3(.42,.17,.074),smoothstep(.015,1.,value));
 bark+=vec3(.066,.036,.012)*max(0.,fibre)*.36;
 float organic=grain(g*8.)*.36+rough*.19+dust*.11+slow*.34;
 float moss=smoothstep(.642,.79,organic+.15*slope+.052*root-.04*COLOR.r)*(1.-smoothstep(.08,.71,pos.y));
 vec4 pile_tex=nap_sample(pos); vec3 velvet=coat_color(pile_tex,.19+.35*organic);
 vec3 col=mix(bark,velvet*(.77+.34*dust),moss*smoothstep(.19,.65,pile_tex.b))*mix(.59,1.,smoothstep(-.03,.32,pos.y));
 // Break up the crosswise grain on sweeping branches.
 float limb=smoothstep(1.52,2.4,pos.y)*smoothstep(.18,.93,length(pos.xz));
 float grain_axis=pos.y-.46*length(pos.xz)-.28*pow(length(pos.xz),2.);
 float streaks=grain(vec2(grain_axis*13.,pos.x*1.3+pos.z*1.7)+slow*.48);
 col=mix(col,mix(vec3(.123,.045,.022),vec3(.36,.15,.066),.27*rough+.36*slow+.37*streaks),limb*.94);
 float ridge=sin(TAU*(local+.16*fork));
 float seam=abs(fract(local*.50+.21*slow+.18*root)-.5);
 float valleyAO=(1.-smoothstep(.01,.115,seam))*(1.-smoothstep(.45,1.65,pos.y));
 col*=1.-.24*valleyAO;
 col+=vec3(.046,.023,.009)*smoothstep(.65,.94,streak)*smoothstep(.29,.62,slow);
 float shade=smoothstep(.07,.47,pos.y+.13*slow);
 col*=.87+.14*shade+.07*ridge-.144*cut+.105*lip;
 float lichen=smoothstep(.54,.82,organic*.61+.32*pile_tex.b+.18*slope+.045*root)*(1.-smoothstep(.14,.86,pos.y));
 col=mix(col,velvet*.83,lichen*.91);
 // Mid-scale, flowing channels with finer irregular grain relief.
 float reach=length(pos.xz);
 float root_region=(1.-smoothstep(.18,.72,pos.y))*smoothstep(.45,.88,reach);
 float column=heading*2.228169+.216*sin(heading*3.+pos.y*2.3)+.115*sin(6.*heading-pos.y*4.2);
 float branchline=grain_axis*4.7+pos.z*2.9+pos.x*1.73+.29*slow;
 float current=column+.19*slow+.053*rough;
 float collar=smoothstep(1.31,2.04,pos.y);
 float branch_wood=grain(vec2(pos.y*8.7-3.24*reach+1.18*slow,pos.x+pos.z*1.6));
 float channel=abs(fract(current)-.5);
 vec2 stream=vec2(column*.105,pos.y*.44+.37*reach);
 vec3 grain_sample=texture(bark_grain,stream).rgb;
 float tint=smoothstep(.014,.22,grain_sample.r);
 float pocket=(1.-smoothstep(.012,.156,channel))*(.47+.53*streak);
 float edgeglow=exp(-abs(channel-.182)*19.);
 vec3 honey=mix(vec3(.064,.023,.014),vec3(.328,.141,.054),.19*streak+.37*slow+.44*tint);
 honey*=.87+.18*tint-.55*pocket+.18*edgeglow;
 honey=mix(honey,mix(vec3(.058,.021,.013),vec3(.285,.114,.05),.41*branch_wood+.18*tint+.28*slow+.13*rough),collar);
 float ridges=mix(.013*(edgeglow*.45-pocket),.007*branch_wood,collar)+.0036*tint+.0011*chips;
 vec3 relief_grad=sign(det)*(dFdx(ridges)*u+dFdy(ridges)*v)/max(abs(det),1e-9);
 NORMAL=normalize(NORMAL-.86*relief_grad/(1.+length(relief_grad)));
 honey*=mix(.85,1.16,smoothstep(.12,.84,tint));
 col=mix(col,honey,.76*(1.-strength*.74));
 float stain=smoothstep(.43,.73,.54*organic+.21*pile_tex.b+.18*max(slope,0.)+.14*root_region);
 col=mix(col,velvet*.72,stain*(1.-smoothstep(.19,.79,pos.y)));
 col*=.51+.49*smoothstep(-.035,.28,pos.y);
 ALBEDO=col;
 EMISSION=col*vec3(.083,.061,.041);
 ROUGHNESS=.76+.18*moss;
 SPECULAR=.19;
}
"""
	back_bark.set_shader_parameter("nap_map",nap_atlas())
	back_bark.set_shader_parameter("bark_grain",tex("bark","B"))
	var angle=randf()*6. if azimuth==null else azimuth
	var x=Vector3(cos(angle),0,sin(angle))
	var z=x.cross(Vector3.UP)
	var u=Vector3.UP*h
	var r=w*(.25+.042*cos(i*1.72))
	tree_base=p
	growth=SurfaceTool.new()
	growth.begin(Mesh.PRIMITIVE_TRIANGLES)
	order=0
	wood_detail=1 if d<17 else 2
	var sweep=x*r*(.44+.22*sin(i*1.88))+z*r*.31*cos(angle)
	# A trunk should carry the weight of the leaning crown. Increase
	# the crook in the lower third, leaving branches and roots attached.
	if d>5. and margins.clearance(p)>2.55:
		sweep*=1.78+.83*cos(i*3.27)
	carve([p-Vector3.UP*.27,p+u*.078,p+u*.24+sweep,p+u*.49+sweep*.43,p+u*.72,p+u*.93+sweep*.3,p+u*1.035],[r*1.94,r*1.28,r*1.09,r*.96,r*.74,r*.36,.025])
	if d<17 and POLISH and not is_equal_approx(h,4.7):
		for j in 5:
			var v=x.rotated(Vector3.UP,1.257*j)*r*(3.8+.83*cos(j+angle))
			carve([p+Vector3.UP*r*1.45+v*.14,p+v*.42+Vector3.UP*r*.48,p+v*.8+z*.09,p+v*1.2-Vector3.UP*.18],[r*.62,r*.55,r*.29,.018])
	wood_detail=0
	growth.generate_normals()
	var item=install(growth.commit(),back_bark)
	item.position=p
	item.name="GroveStem"+str(i)
	trees_done+=1

var pads=[]
var print_log=[]
var planted=[null,null]
const BASE_PT=Vector3(115,0,-2)
func contact_update(t,monitor,actor):
	for side in 2:
		var sole=monitor.soles[side]
		if sole==null:continue
		var v=sole.origin-BASE_PT
		var q=Vector2(v.x,v.z)
		var hold=planted[side]
		var floor_ok=actor.is_on_floor() and actor.global_position.y<.12
		if hold!=null and (not floor_ok or v.y>.048 or q.distance_to(hold.q)>.092):
			hold.out=t
			planted[side]=null
		if planted[side]==null and floor_ok and v.y<.036 and v.y>-.01:
			var heading=Vector2(sole.basis.z.x,sole.basis.z.z).normalized()
			var axis=Vector2(actor.global_basis.z.x,actor.global_basis.z.z).normalized()
			if heading.dot(axis)>0.:heading=-heading
			var mark={"q":q,"axis":heading,"start":t,"out":INF}
			planted[side]=mark
			print_log.push_front(mark)
	print_log=print_log.filter(func(m):return t-m.out<3.4)
	var rows=PackedVector4Array()
	var weights=PackedVector4Array()
	rows.resize(8)
	weights.resize(8)
	for k in mini(8,print_log.size()):
		var m=print_log[k]
		var age=t-m.start
		var lift=maxf(0.,t-m.out)
		var crush=smoothstep(0.,.082,age)*(1.-smoothstep(.065,.535,lift))
		if POLISH:crush-=.19*sin(14.*maxf(0.,lift-.40))*exp(-4.*maxf(0.,lift-.40))*(1.-smoothstep(.71,1.1,lift))
		rows[k]=Vector4(m.q.x,m.q.y,m.axis.x,m.axis.y)
		weights[k]=Vector4(crush,smoothstep(.0,.11,age)*(1.-smoothstep(.68,3.35,lift)),0.,0.)
	for mat in pads:
		mat.set_shader_parameter("tracks",rows)
		mat.set_shader_parameter("forces",weights)


func setup_tracks():
	pads.append(soil)
	# Leave a flattened cushion on the verge instead of a solid cap across the tread.
	carpet("Trail0",4,BASE_PT)
	if building:await next_batch
	carpet("Trail1",4,BASE_PT)
	assert(moss_family.size()==5)
	for layer in adapted:
		for material in layer.materials:assert(material.shader==moss_shader)
