extends Node3D
## A single skyline around the path from the clover to the fern bank. The
## distant branches stand in the world. Only the clouds follow the eye.
const AIR := preload("res://features/hollow/art/wood_air.gdshader")
const LIGHT := preload("res://features/hollow/art/cumulus.res")
const DIM := preload("res://features/hollow/art/woodveil.gdshader")
const CENTRE := Vector3(45.,2.,-24.)
const CORNERS := [Vector2(-54.,-89.),Vector2(147.,-89.),Vector2(147.,33.),Vector2(-54.,33.)]
var _canopy:=ShaderMaterial.new()
var _sky:=ShaderMaterial.new()
var _rng:=RandomNumberGenerator.new()
var _last_hour: float=-1.
const MODELS: Array[ArrayMesh]=[
	preload("res://features/hollow/art/forest_0.res"),preload("res://features/hollow/art/forest_1.res"),
	preload("res://features/hollow/art/forest_2.res"),preload("res://features/hollow/art/forest_3.res"),
	preload("res://features/hollow/art/forest_4.res")]
var _batches: Array=[]
var ready_to_show:=false

func plant() -> void:
	if DisplayServer.get_name()=="headless":return
	name="BeyondTheBank"
	_rng.seed=431221
	_canopy.shader=DIM
	_sky.shader=AIR
	_sky.set_shader_parameter(&"cumulus",LIGHT)
	for i in MODELS.size():_batches.append([])
	var dome:=MeshInstance3D.new()
	dome.name="GlimpsesOfSky"
	var globe:=SphereMesh.new()
	globe.radius=251.
	globe.height=502.
	globe.radial_segments=44
	globe.rings=22
	dome.mesh=globe
	dome.position=CENTRE
	dome.material_override=_sky
	dome.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)
	for side in CORNERS.size():
		var start: Vector2=CORNERS[side]
		var end: Vector2=CORNERS[(side+1)%CORNERS.size()]
		_stand(start,end,side)
		_flush(side)
	set_hour(10.5)
	ready_to_show=true

func _stand(start: Vector2, end: Vector2, side: int) -> void:
	var axis:=start.direction_to(end)
	var away:=Vector2(axis.y,-axis.x)
	var length:=start.distance_to(end)
	# Upper trunks near the ridge soften into lower woods. Leave the
	# valley floor in the east clear for the reaches beyond the fern.
	for row in 3:
		var count:=ceili(length/[10.65,15.4,22.3][row])
		for k in count:
			var w:=(float(k)+_rng.randf_range(.09,.88))/float(count)
			var depth:=float([-6.,3.5,27.][row])+_rng.randf_range(-4.,5.)
			var u:=start.lerp(end,w)+away*depth
			var level:=2.1*sin(u.x*.17+u.y*.038)+1.56*cos(u.y*.18)
			var zoom:=_rng.randf_range(.81,1.49)
			if row==0:
				level+=2.5 if side==1 else .28
				_put(3+k%2,u,level-.2,zoom,_rng.randf_range(1.15,1.95))
			else:
				if row==2:
					zoom*=1.6
					level+=7.
					_put(3+k%2,u,level-3.,2.06,2.8)
				else:
					level-=1.
					zoom*=.97
				_put(_rng.randi_range(0,2),u,level,zoom,zoom*_rng.randf_range(.84,1.06))

func _put(slot: int, p: Vector2, level: float, size: float, height: float) -> void:
	var basis:=Basis(Vector3.UP,_rng.randf()*TAU).scaled(Vector3(size,height,size))
	_batches[slot].append(Transform3D(basis,Vector3(p.x,level,p.y)))

# A side is up to 201 m long. Small stands let the renderer skip trees
# outside the lens when it looks past one end of the valley.
# Only partition along the shore. Trees at either depth keep the original
# placement and the same random colour, including on the following side.
static func _stands(poses: Array, side: int) -> Dictionary:
	var start: Vector2 = CORNERS[side]
	var end: Vector2 = CORNERS[(side+1) % CORNERS.size()]
	var axis := start.direction_to(end)
	var groups := {}
	for j in poses.size():
		var p: Vector3 = poses[j].origin
		var cell := floori((Vector2(p.x,p.z) - start).dot(axis) / 42.0)
		if not groups.has(cell):
			groups[cell] = []
		groups[cell].append(j)
	return groups

func _flush(side: int) -> void:
	for i in _batches.size():
		var poses: Array=_batches[i]
		if poses.is_empty():continue
		var shades := PackedColorArray()
		for j in poses.size():
			shades.append(Color(_rng.randf(),0,0,1))
		var stands := _stands(poses, side)
		for cell: int in stands:
			var ids: Array = stands[cell]
			var shapes := MultiMesh.new()
			shapes.transform_format = MultiMesh.TRANSFORM_3D
			shapes.use_custom_data = true
			shapes.mesh = MODELS[i]
			shapes.instance_count = ids.size()
			for j in ids.size():
				shapes.set_instance_transform(j,poses[ids[j]])
				shapes.set_instance_custom_data(j,shades[ids[j]])
			var limbs := MultiMeshInstance3D.new()
			limbs.name = "Beyond_%d_%d_%d" % [side,i,cell]
			limbs.multimesh = shapes
			limbs.material_override = _canopy
			limbs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# The wind displaces tips beyond their resting bounds.
			limbs.extra_cull_margin = 0.24
			add_child(limbs)
		poses.clear()

var _cover:=Vector3(-1.,0.,0.)
func set_hour(hour: float, sky:Dictionary={}) -> void:
	var cover:=Vector3(sky.get("cloud",.094),sky.get("mist",0.),sky.get("drizzle",0.))
	if absf(hour-_last_hour)<.004 and cover.distance_squared_to(_cover)<.000004:return
	_cover=cover
	_sky.set_shader_parameter("cover",cover)
	_canopy.set_shader_parameter("cover",cover)
	_last_hour=hour
	# Use the same sun phases as the lamplight in the guest room.
	var angle:=(hour-5.80)*PI/12.65
	var height:=sin(angle)
	var sun:=smoothstep(-.15,.47,height)
	var embers:=smoothstep(-.42,-.03,height)*(1.-smoothstep(.04,.54,height))
	var east:=smoothstep(5.2,6.78,hour)*(1.-smoothstep(7.3,10.67,hour))
	var sweep:=Vector3(sun,embers,east)
	_canopy.set_shader_parameter(&"sweep",sweep)
	_sky.set_shader_parameter(&"sweep",sweep)
	_sky.set_shader_parameter(&"sunlight",Vector3(cos(angle),height,.33).normalized())
