extends Node3D
## What the feet disturb belongs to this patch of ground. A footprint
## survives a turn, then settles where the step happened. No input handling,
## gameplay impulses, persistent data or per-foot particle emitters.
const LEAF_MAT := preload("res://features/hollow/art/step_leaf.gdshader")
const SOFT := preload("res://features/hollow/art/step_light.gdshader")
const FORM := preload("res://features/hollow/art/forms.gd")
const UP := Vector3.UP
const PARK := preload("res://levels/act_i/sunlit_hollow/park.gd")
var sounds := preload("res://features/hollow/underfoot/contacts.gd").new()
enum { LEAF, DUST, LIGHT }
enum { INSIDE, SOIL, GRASS, STONE, WOOD, SMALL }
const COLOURS := [Color("9da539"), Color("e8b949"), Color("c3a13c"),Color("c86837"),Color("769535")]
const TURF := [Color("92b049"),Color("c8c751"),Color("77a13a")]
const PINK := [Color("ffadbd"),Color("f083ac"),Color("f5aaba")]
const LIMITS := [22,32,20]

class Mote:
	var age := .0
	var life: float
	var start: Vector3
	var motion: Vector3
	var scatter: Vector3
	var twist: float
	var size: float
	var tint: Color
	var kind: int
	var floor_y: float

var _sprays: Array[MultiMesh] = []
var _live: Array[Mote] = []
var _counts := PackedInt32Array([0,0,0])
var _story: Node
var _body: ShCharacter3D
var _rig: Skeleton3D
var _walk: ChibiPlayer
var _legacy: MeshInstance3D
var _feet := PackedInt32Array()
var _posed := PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
var _pose_frame := -100
var _pose_origin := Vector3.ZERO
var _seed := RandomNumberGenerator.new()
var _area := &""
var _where := Vector3.INF
var _last := -1
var _cool := 0.0
var _distance := .0
var _previous := PackedFloat32Array([.0,.0])
var _armed := [true,true]
var contacts := 0
var last_origin := Vector3.INF

func setup(opening: Node) -> void:
	name = "InHerWake"
	process_mode=Node.PROCESS_MODE_PAUSABLE
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	_story=opening
	sounds.name="Underfoot"
	add_child(sounds)
	sounds.setup(opening)
	_body=opening.runner
	_walk=opening.adaptive_actor.player
	_rig=opening.adaptive_actor.rig
	_seed.seed=134846
	for foot in ["foot_l","foot_r"]:
		_feet.append(_rig.find_bone(foot))
	# Retain the sprint controller and its clock. Only the default tubular
	# graphic on this adventure's own actor is replaced.
	_legacy=_walk.get_node_or_null("SprintTrail") as MeshInstance3D
	if _legacy:
		_legacy.layers=0
	var speck := QuadMesh.new()
	speck.size=Vector2.ONE
	_batch("Windfall", _blade(), LEAF_MAT, LEAF)
	_batch("Clay", speck, SOFT, DUST)
	_batch("LateSun", speck, SOFT, LIGHT)

func _batch(named: String, mesh: Mesh, shader: Shader, kind: int) -> void:
	var brush := ShaderMaterial.new()
	brush.shader=shader
	if kind==LIGHT: brush.set_shader_parameter("reflection",true)
	var graphic := MultiMeshInstance3D.new()
	graphic.name=named
	graphic.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=mesh
	mm.instance_count=LIMITS[kind]
	mm.visible_instance_count=0
	graphic.multimesh=mm
	graphic.material_override=brush
	_sprays.append(mm)
	add_child(graphic)

func _blade() -> ArrayMesh:
	var model := FORM.new()
	for i in 10:
		var t := i/9.
		var span := pow(maxf(.001,sin(t*PI)),.77)*.33*(1.16-.47*t)
		var curl := .065*sin(t*5.1)+.19*t*t
		var drift := sin(t*PI)*.079
		for k in range(-1,2):
			var p := Vector3(drift+span*k,curl+absf(k)*span*.32,t-.48)
			var normal := Vector3(-.28*k,1.,-.3*cos(5.1*t)-.38*t).normalized()
			model.put(p,normal,Color.WHITE,Vector2(k,t))
		if i>0: model.connect_strip(model.vertices.size()-6,2,true)
	return model.mesh()

func _ground(p: Vector3) -> int:
	match _story.phase:
		&"departed":
			if p.x<8.: return STONE
			if p.x>85.2 and is_instance_valid(_story._woodland):
				return SOIL if _story._woodland.trail_distance(p)<.73 else GRASS
			var width := lerpf(.96,.77,smoothstep(76.,85.,p.x))
			return SOIL if PARK.path_distance(p.x,p.z)<width else GRASS
		&"porch", &"wait":
			if p.y>.52: return INSIDE
			return STONE if absf(p.x)<4.6 else GRASS
		&"small":
			return SMALL
		&"hollow":
			var route = _story.hollow.route
			if not is_instance_valid(route) or not is_instance_valid(route.traversal): return INSIDE
			var feet: Vector3=route.traversal.to_local(p)
			if feet.x>24. and feet.x<31.6 and feet.z< -39.5: return INSIDE
			if feet.x>=31.5 and is_instance_valid(route.day) and is_instance_valid(route.day.glen):
				var surface: StringName=route.day.glen.floor_tag(feet.x,feet.z)
				if surface==&"water": return INSIDE  # The puddle has its own drops.
				if surface in [&"timber",&"living"]: return WOOD
			if feet.x < 2.2 and feet.z< -17.9 and feet.z> -27.2: return WOOD
			return SMALL
	return INSIDE

# Recorded after the gait and ball pose in FieldPose. Account for
# motion since that pose, just as the swept toes do during a kick.
func sample_ankles(rig:Skeleton3D) -> void:
	if rig!=_rig or _feet.size()!=2 or not is_instance_valid(_body): return
	for i in 2:
		if _feet[i]<0: return
		_posed[i]=rig.global_transform*rig.get_bone_global_pose(_feet[i]).origin
	_pose_origin=_body.global_position
	_pose_frame=Engine.get_process_frames()

func _process(delta:float) -> void:
	if not is_instance_valid(_body) or _story._is_paused(): return
	var p := _body.global_position
	var zone: StringName = _story.phase
	if zone!=_area or p.distance_squared_to(_where)>4.:
		_area=zone
		_clear()
		_where=p
		return
	if not _live.is_empty(): _drift(delta)
	_cool=maxf(.0,_cool-delta)
	var active := _walk._controls_enabled and _body.visible
	if not active or _body.is_external_control_active():
		_still(p)
		return
	var state := _body.snapshot()
	if not state.grounded or state.sliding or state.rolling or state.was_reset or state.speed<.33:
		_still(p)
		return
	var ground := _ground(p)
	if ground==INSIDE:
		_still(p)
		return
	var movement := (p-_where).slide(UP)
	_where=p
	_distance+=movement.length()
	if movement.length_squared()<.000001: return
	var forward := movement.normalized()
	var soles := PackedVector3Array()
	var landing := -1
	var lowest := INF
	var low_foot := -1
	# Watch the animated heel. Use an alternating travel limit for a rig
	# sampled between two contact frames at low render rates.
	for i in 2:
		if _feet[i]<0: return
		var heel:=_posed[i]+p-_pose_origin
		if Engine.get_process_frames()-_pose_frame>2 or _pose_origin.distance_squared_to(p)>1.:
			heel = _rig.global_transform * _rig.get_bone_global_pose(_feet[i]).origin
		var high := heel.y-p.y
		soles.append(heel)
		if high>.137: _armed[i]=true
		if high<lowest:
			lowest=high
			low_foot=i
		if _armed[i] and high<.127 and high<_previous[i] and i!=_last:
			landing=i
		_previous[i]=high
	if _cool>0. or _distance<.28: return
	if landing<0 and _distance>.805 and lowest<.17:
		landing=low_foot if _last<0 else 1-_last
		# A long stride can still have the other knee up. Wait for it.
		if soles[landing].y-p.y>.21: return
	if landing<0: return
	var at := soles[landing]
	at.y=p.y+.023
	_armed[landing]=false
	_last=landing
	_distance=.0
	var sprint := _walk._sprinting and state.speed>_walk._pre_sprint_speed+.1
	_cool=.139 if sprint else .182
	sounds.sole(at,landing,ground,state.speed,sprint)
	if sprint:
		_disturb(at,forward,landing,ground)

func _still(p:Vector3) -> void:
	_where=p
	_distance=0.
	_last=-1
	_armed[0]=true
	_armed[1]=true

func _clear() -> void:
	_still(Vector3.INF)
	_cool=0.
	_live.clear()
	for brush in _sprays: brush.visible_instance_count=0

func _disturb(at:Vector3, forward:Vector3, foot:int, ground:int) -> void:
	if ground==INSIDE: return
	contacts+=1
	last_origin=at
	var side := forward.cross(UP)*(-1. if foot==0 else 1.)
	var impulse := -forward*_seed.randf_range(.34,.74)+side*_seed.randf_range(.22,.68)
	if ground in [SOIL,STONE,SMALL]:
		for j in (2 if ground!=SOIL else 4):
			var ash := Color("f4c497") if ground==SOIL else Color("eedabc")
			ash.a=_seed.randf_range(.13,.29) if ground==SOIL else .139
			_spawn(DUST,at,impulse*.55+side*_seed.randf_range(-.41,.39)+UP*_seed.randf_range(.14,.45),ash,.25,.39+.038*j)
	if ground in [SOIL,GRASS,SMALL] and (ground==GRASS or contacts%2==1):
		var palette := TURF if ground==GRASS else COLOURS
		var small := ground==GRASS
		if ground==SOIL and at.x>56. and at.x<74.: palette=PINK
		for j in (4 if small else 2):
			var kick := impulse+UP*_seed.randf_range(.89,1.94)+side*_seed.randf_range(-.65,.54)
			var tint: Color=palette[_seed.randi_range(0,palette.size()-1)]
			var size := _seed.randf_range(.049,.084) if small else _seed.randf_range(.079,.151)
			_spawn(LEAF,at+side*(.012*j),kick,tint,size,_seed.randf_range(.73,1.18))
	if ground in [SMALL,WOOD]:
		for j in 2:
			var flow := impulse*.57+UP*_seed.randf_range(.53,1.1)+side*_seed.randf_range(-.19,.3)
			_spawn(LIGHT,at,flow,Color("ffde8e"),_seed.randf_range(.076,.156),.39+.105*j)

func _spawn(kind:int, p:Vector3, spread:Vector3, tint:Color, size:float, life:float) -> void:
	if _live.size()>=65: return
	var speck := Mote.new()
	speck.start=p
	speck.kind=kind
	speck.life=life
	speck.motion=spread
	speck.scatter=Vector3(_seed.randf_range(-.07,.07),.0,_seed.randf_range(-.08,.08))
	speck.size=size
	speck.tint=tint.srgb_to_linear()
	speck.twist=_seed.randf_range(-PI,PI)
	speck.floor_y=p.y-.012
	_live.append(speck)

func _drift(delta:float) -> void:
	_counts.fill(0)
	for i in range(_live.size()-1,-1,-1):
		var m := _live[i]
		m.age+=delta
		var kind:=m.kind
		var n:=_counts[kind]
		if m.age>=m.life or n>=LIMITS[kind]:
			_live.remove_at(i)
			continue
		var k:=m.age/m.life
		var t:=m.age
		var tint:=m.tint
		var size:=m.size
		var turn:=Basis.IDENTITY
		var puff:=(1.-exp(-2.94*t))/2.94
		var p:=m.start+m.motion*puff
		if kind==LEAF:
			# Initial heel impulse, then drag and a slower flutter down.
			var landing:=.49+.16*m.motion.y
			var f:=clampf(t/landing,0.,1.)
			var lift:=m.motion.y*landing*f*(1.-f)*(1.-.51*f)
			var rest:=smoothstep(.61,1.,f)
			p.y=m.floor_y+lift+.013*(1.-rest)
			p+=m.scatter*sin(f*TAU)
			turn=Basis(UP,m.twist+5.*f)*Basis(Vector3.RIGHT,(m.twist+8.*f)*(1.-rest))
			turn=turn*Basis(Vector3.FORWARD,.53*sin(f*11.+m.twist)*(1.-rest))
			size*=1.-smoothstep(.73,1.,k)
			tint.a=1.-rest
		elif kind==DUST:
			size*=.33+1.14*k
			tint.a*=1.-smoothstep(.045,.96,k)
		else:
			var flame:=sin(PI*k)
			p+=m.scatter*flame
			size*=flame*(.81+.19*cos(15.*t))
			tint.a=flame
		_sprays[kind].set_instance_transform(n, Transform3D(turn.scaled(Vector3.ONE*maxf(.0001,size)),p))
		_sprays[kind].set_instance_custom_data(n,tint)
		_counts[kind]=n+1
	for j in 3:
		_sprays[j].visible_instance_count=_counts[j]
