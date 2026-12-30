extends RefCounted
## Local replacement for the survey trees. Keep the outer survey and trail
## in place while the camera crosses the edge of the hand-dressed area.
var outer := {}
var parts := {}
var light
var inside
var current = -1.0
var palette: Gradient
var source: Gradient
# Pairs of display values from a linear emission ramp through the woodland
# filmic curve (white 4.6) and the survey camera. Undo its shoulder outside.
const RAMP = [0,9,17,28,43,65,95,132,155,171,192,206,215,255]
const LINEAR = [0,12,19,30,44,63,89,124,149,170,203,231,255,255]
func grade(env,weight):
	if not source:
		source=env.adjustment_color_correction.gradient
		palette=Gradient.new()
		palette.offsets=PackedFloat32Array([0.,1.])
		for i in range(1,RAMP.size()-1):palette.add_point(RAMP[i]/255.,Color.WHITE)
		for point in source.offsets:
			if point>0. and point<1.:palette.add_point(point,Color.WHITE)
		var lut=GradientTexture1D.new()
		lut.gradient=palette
		env.adjustment_color_correction=lut
	for i in palette.get_point_count():
		var x=palette.get_offset(i)
		var j=1
		while j<RAMP.size()-1 and RAMP[j]<x*255.:j+=1
		var y=remap(x*255.,RAMP[j-1],RAMP[j],LINEAR[j-1],LINEAR[j])/255.
		palette.set_color(i,Color(y,y,y).lerp(source.sample(x),weight))

const CENTERLINE=[Vector2(-39,7),Vector2(-14,7),Vector2.ZERO,Vector2(7,-13),Vector2(17,-20),Vector2(30,-21),Vector2(36,-36),Vector2(46,-47)]
func clearance(p:Vector3) -> float:
	var q=Vector2(p.x-115.,p.z+2.)
	var gap=INF
	for i in CENTERLINE.size()-1:
		gap=minf(gap,q.distance_to(Geometry2D.get_closest_point_to_segment(q,CENTERLINE[i],CENTERLINE[i+1])))
	return gap

# Carry the grove along the actual trail past the circular core. Stop
# short of the pitch and the slipping bank so those landmarks stay clear.
func contains_tree(p: Vector3) -> bool:
	var d := Vector2(p.x,p.z).length()
	if d<=29.:return true
	if p.x < -42. or p.x > 60. or p.z < -61.:return false
	if Vector2(p.x-42.,p.z+46.).length()<15.4:return true
	var gap := clearance(p+Vector3(115,0,-2))
	return gap<13.6+1.7*sin(p.x*.62+p.z*.84)

func shrub_height(p:Vector3) -> float:
	var d:=p.distance_to(Vector3(115,0,-2))
	if d<14.:return 1.
	var near_path:=1.-smoothstep(3.2,4.8,clearance(p))
	return 1.-.35*near_path*smoothstep(14.,19.,d)

func setup(host):
	var survey = host.opening.get_node("NaturalBoundaries")
	for node in survey.find_children("*","MultiMeshInstance3D",true,false):
		var original: MultiMesh = node.multimesh
		var transforms = []
		for i in original.instance_count:
			var pose = original.get_instance_transform(i)
			var p = node.global_transform * pose.origin - host.BASE_PT
			if not contains_tree(p) and not host.park.outer_tree(p+host.BASE_PT) and not host.reach.sheltered(p+host.BASE_PT):
				transforms.append(pose)
		var mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = original.mesh
		mm.instance_count = transforms.size()
		for j in transforms.size():mm.set_instance_transform(j,transforms[j])
		outer[node] = [original,mm]
	for i in range(1,22):
		var part = host.opening.get_node("Survey/Trail/Part%03d"%i)
		parts[part]=part.visible
	var bark=host.opening.get_node("Survey/Log/Trunk/Bark")
	parts[bark]=bark.visible
	light=host.opening.get_node("Sun")

func swap(_host,enabled):
	for node in outer:node.multimesh=outer[node][1 if enabled else 0]
	for node in parts:node.visible=false if enabled else parts[node]
	current=-1.0

func transition(host,distance):
	var weight = 1.-smoothstep(10.,42.,distance)
	var key=host.get_node("Sun")
	var env=host.forest_env
	if not inside:inside=env.duplicate()
	var base=host.opening.get_node("Environment").environment
	key.light_energy=lerpf(light.light_energy,3.05,weight)
	key.rotation=light.rotation.lerp(Vector3(-.81,-.93,0),weight)
	if is_equal_approx(weight,current):return
	current=weight
	grade(env,lerpf(.79,1.,smoothstep(0.,.75,weight)))
	var fringe=smoothstep(30.,42.,distance)
	key.directional_shadow_split_1=lerpf(.215,light.directional_shadow_split_1,fringe)
	key.shadow_blur=lerpf(3.4,light.shadow_blur,fringe)
	key.shadow_normal_bias=lerpf(.43,light.shadow_normal_bias,fringe)
	key.light_color=light.light_color.lerp(Color("#ffdfa6"),weight)
	key.shadow_opacity=lerpf(light.shadow_opacity,.91,weight)
	key.directional_shadow_max_distance=lerpf(light.directional_shadow_max_distance,27.,weight)
	env.ambient_light_color=Color("#b2d3ff").lerp(inside.ambient_light_color,weight)
	env.ambient_light_energy=lerpf(.63,inside.ambient_light_energy,weight)
	env.fog_depth_begin=lerpf(12.,inside.fog_depth_begin,weight)
	env.fog_depth_end=lerpf(65.,inside.fog_depth_end,weight)+52.*smoothstep(31.,44.,distance)
	env.fog_light_color=Color("#b7d6e5").lerp(inside.fog_light_color,weight)
	env.fog_light_energy=lerpf(base.fog_light_energy,inside.fog_light_energy,weight)
	env.fog_density=lerpf(.63,inside.fog_density,weight)-.21*smoothstep(31.,44.,distance)
	env.fog_depth_begin*=1.-.54*fringe
	env.fog_depth_curve=lerpf(inside.fog_depth_curve,1.,fringe)
	env.fog_sun_scatter=lerpf(inside.fog_sun_scatter,base.fog_sun_scatter,fringe)
	env.fog_density=lerpf(env.fog_density,.31,fringe)
	env.fog_sky_affect=lerpf(inside.fog_sky_affect,.16,fringe)
	env.fog_light_color=env.fog_light_color.lerp(Color("#7ab9d5"),fringe*.51)
	env.sky.sky_material.set_shader_parameter("clearing",1.-smoothstep(.03,.81,weight))
	env.tonemap_exposure=lerpf(1.,inside.tonemap_exposure,weight)
	env.adjustment_contrast=lerpf(1.048,inside.adjustment_contrast,weight)
