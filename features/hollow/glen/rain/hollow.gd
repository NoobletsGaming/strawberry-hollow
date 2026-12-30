extends Node3D
## The player and all household visitors still belong to the same adventure.
## Mount in small pieces as Chibi comes up the existing path. Coordinates in
## here are local to the base of the large leaf, not to the whole woodland.
const G := preload("res://features/hollow/glen/garden.gd")
const W := G.RAIN
const STOPS := preload("res://features/hollow/glen/rain/marks.gd")
const M := preload("res://features/hollow/glen/rain/shape.gd")
const RILL := preload("res://features/hollow/glen/rain/runnels.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const LEAF := preload("res://features/hollow/glen/rain/tipping_leaf.gd")
const BOWL := preload("res://features/hollow/glen/rain/well_bowl.gd")
const FROG := preload("res://features/hollow/glen/visitors/rain/acorn_frog.gd")
const BOAT := preload("res://features/hollow/glen/rain/fold_boat.gd")
const TEAM := preload("res://features/hollow/glen/visitors/rain/rain_beetles.gd")
const POUR := preload("res://features/hollow/glen/rain/pour.gd")
const CUP := Vector3(0,.198,-3.73)
const REST := Vector3(.407,.167,.187)
const BOWL_HOME := Transform3D(Basis(Vector3.UP,.50),REST)

var glen: Node3D
var leaf := LEAF.new()
var bowl := BOWL.new()
var rill := RILL.new()
var frog := FROG.new()
var boat := BOAT.new()
var beetles := TEAM.new()
var jet := POUR.new()
var wick := preload("res://features/hollow/glen/rain/wick.gd").new()
var landings := preload("res://features/hollow/glen/rain/landings.gd").new()
var arches := preload("res://features/hollow/glen/rain/root_arch.gd").new()
var verge := preload("res://features/hollow/glen/rain/edge.gd").new()
var race := preload("res://features/hollow/glen/rain/race.gd").new()
var skipper := preload("res://features/hollow/glen/visitors/rain/skipper.gd").new()
var desk := preload("res://features/hollow/glen/rain/fold_mat.gd").new()
var nook := preload("res://features/hollow/glen/copselane/nook.gd").new()
var play := preload("res://features/hollow/glen/rain/play.gd").new()
var pillows := preload("res://features/hollow/glen/rain/pillows.gd").new()
var velvet := preload("res://features/hollow/glen/rain/velvet.gd").new()
var handle := preload("res://features/hollow/glen/rain/bank_handle.gd").new()
var stones := preload("res://features/hollow/glen/rain/shore_stones.gd").new()
var banklife := preload("res://features/hollow/glen/rain/banklife.gd").new()
var margins := preload("res://features/hollow/glen/rain/margins.gd").new()
var installed := false
var scene := false
var elapsed := .0
var flow_age := -1.0
var levels := [0.0,0.0]
var _step := 0
var _season := -1
var _resting := true
var _last_angle := .0

func setup(host: Node3D) -> void:
	glen = host
	name = "RainwaterHollow"
	position = M.ORIGIN
	hide()
	race.setup(self)
	play.setup(self)
	add_child(nook)
	add_child(skipper)
	add_child(pillows)
	add_child(desk)
	desk.hide()
	for part: Node3D in [leaf,rill,bowl,frog,boat,beetles,jet]:
		add_child(part)
	rill.add_child(handle)
	rill.add_child(landings)
	rill.add_child(arches)
	rill.add_child(verge)
	rill.add_child(velvet)
	rill.add_child(stones)
	rill.add_child(banklife)
	rill.add_child(margins)
	margins.setup(self)
	rill.add_child(wick)
	wick.position = RILL.WICK_BASIN
	wick.hide()
	boat.hide()
	beetles.hide()
	jet.hide()

func _piece() -> void:
	match _step:
		0:
			rill.setup()
			glen.hill_camera.surface(rill.get_node("HollowBark"),.055)
		1:
			leaf.setup()
			bowl.setup()
			bowl.transform = BOWL_HOME
		2:
			frog.setup()
			frog.position = CUP
			frog.rotation.y = -.96
		3:
			boat.setup()
			beetles.setup()
			jet.setup()
		4:
			_grove()
		5:
			landings.setup(rill)
			skipper.setup(frog,landings)
			wick.setup()
		6:
			arches.setup(rill)
			arches.grow()
			handle.setup()
		7:
			verge.setup(rill)
		8:
			velvet.setup(rill)
		9:
			stones.setup(rill)
		10:
			banklife.setup(rill,stones.sites)
		_:
			installed = true
	_step += 1

func _patch(mesh: Mesh, label: String) -> void:
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = mesh
	add_child(item)

func _grove() -> void:
	var s := SCULPT.new()
	var moss := ShaderMaterial.new()
	moss.shader = preload("res://features/hollow/glen/land/moss.gdshader")
	moss.set_shader_parameter(&"cushions",true)
	var bark := ShaderMaterial.new()
	bark.shader = preload("res://features/hollow/glen/land/bark.gdshader")
	# Two soft rests, one for the cup and the other for the dipping bowl.
	for at: Vector3 in [CUP,REST]:
		var size := .416 if at == CUP else .249
		var bed := at-Vector3.UP*.036
		s.tube(s.wood,[Vector3(at.x,-.04,at.z),bed-Vector3.UP*.087,bed-Vector3.UP*.039,bed],
			[size*1.27,size*1.07,size*.94,size*.82],Color.WHITE,29,4,.057)
		s.cushion(bed-Vector3.UP*.025,Vector2(size,size*.96),.063,at.z)
	_patch(s.wood.finish(bark),"TwoLowStumps")
	_patch(s.moss.finish(moss),"TwoPillows")
	pillows.setup(CUP,REST)

func advance(delta: float,d: Dictionary,feet: Vector3) -> void:
	if d.restoration < 2 or not G.RIVER.can_cross(d) or feet.x < 76.5:
		if margins.visible:
			margins.clear()
		hide()
		return
	if not installed:
		_piece()
		while feet.x > 94.4 and not installed:
			_piece()
		if not installed:
			return
	visible = feet.x > 80.0
	if not visible:
		return
	nook.advance(delta,d,feet)
	rill.sky(int(d.minute),glen.day)
	arches.set_sky(rill._sun_at.x,rill._sun_at.z,rill._sun_at.y)
	if _season != G.season(d):
		_season = G.season(d)
		rill.set_season(_season)
		landings.set_season(_season)
		arches.set_season(_season)
		verge.set_season(_season)
		velvet.set_season(_season)
		pillows.set_season(_season)
		desk.set_season(_season)
		stones.set_season(_season)
		banklife.set_season(_season)
	landings.advance(delta,G.hour(d))
	margins.advance(d,delta)
	if wick.visible:
		wick.advance(delta,G.hour(d))
	elapsed = fposmod(elapsed+delta,1800.0)
	if not scene:
		settled(d,delta)

func settled(d: Dictionary,delta: float) -> void:
	var r: Dictionary = d.rain
	leaf.present(float(r.full),0.0,_season)
	leaf.advance(delta,G.hour(d))
	handle.follow_stem(leaf.grip_pose())
	bowl.transform = BOWL_HOME
	bowl.present(1.0,.0,_season)
	bowl.advance(delta,G.hour(d))
	jet.hide()
	flow_age = -1.0
	_last_angle = move_toward(_last_angle,float(r.turn),delta*6.0) if _resting else float(r.turn)
	_resting = true
	bed(d,_last_angle,Vector2.ZERO,W.level(r,0),W.level(r,1),-1.0)
	watch(d,false)
	race.advance(d,delta,to_local(glen.to_global(glen.route.traversal.local_feet))+Vector3.UP*.82)

func watch(d: Dictionary,near: bool,turn := -1.0) -> void:
	frog.visible = d.rain.sketch.is_empty() and d.rain.cast < 0
	if not frog.visible:
		return
	var t := fposmod(elapsed,7.72)
	var looking := smoothstep(.0,1.35,t-2.8)*(1.0-smoothstep(.0,1.66,t-5.5))
	var drop := (t-.12)/.82
	frog.pose(elapsed,looking if turn < .0 else turn,.0,.0,-1.0,
		frog.transform.affine_inverse() * (leaf.tip() if not near else Vector3(-1.02,.54,-3.41)),
		drop if drop>=0.0 and drop<=1.0 else -1.0)

func bed(d: Dictionary,turn: float,flow: Vector2,left: float,right: float,age: float) -> void:
	levels[0] = left
	levels[1] = right
	_last_angle = turn
	rill.present(-turn*.5*RILL.MAX_ANGLE,flow.x,flow.y,left,right)
	rill.travel(age,age < 0.0)
	stones.present(left,right)
	handle.present(rill,-turn*.5*RILL.MAX_ANGLE)
	landings.present(left,right,float(d.rain.bank[0]>=0),float(d.rain.bank[1]>=0))
	wick.visible = d.rain.moss>=0
	if wick.visible:
		var wick_wet := smoothstep(.35,1.09,age) if age>=.0 else float(d.rain.pour>=d.rain.moss)
		wick.present(1.0,wick_wet,-signi(d.rain.turn),_season)
	for side in 2:
		var lane := 2*side-1
		rill.shadow_at(side,landings.landing_pose(lane).origin)
		var arrival := age-1.30
		rill.ripple(side,RILL.pool_landing(lane,levels[side]),arrival if flow[side]>.0 else -1.0)

## All gesture samplers are reversible. The book owns both the old and new
## amounts, including the exact split that was shown on the stone.
func tipping(d: Dictionary,before: Dictionary,age: float,delta: float) -> void:
	var lean := smoothstep(-.65,-.2,age)*(1.0-smoothstep(1.18,1.9,age))
	var feed := smoothstep(.0,.11,age)*(1.0-smoothstep(.86,1.22,age))
	leaf.present(1.0-smoothstep(.0,1.22,age),lean,_season)
	leaf.advance(delta,G.hour(d))
	handle.follow_stem(leaf.grip_pose())
	jet.flow(leaf.tip(),RILL.source_point(.10),elapsed,feed,.052,smoothstep(.0,.10,age),smoothstep(1.08,1.22,age))
	var ratio := W.split(before.turn,before.moss>=0)
	var flow := Vector2(float(ratio[0]),float(ratio[1]))/W.DEEP
	var old := Vector2(W.level(before,0),W.level(before,1))
	var full := Vector2(W.level(d.rain,0),W.level(d.rain,1))
	var water := old.lerp(full,smoothstep(1.29,2.47,age))
	flow_age = age-.092
	flow *= smoothstep(.0,.08,flow_age)*(1.0-smoothstep(2.36,2.67,flow_age))
	bed(d,before.turn,flow,water.x,water.y,flow_age)
	watch(d,true)

func dipping(d: Dictionary,frame: Transform3D,tilt: float,age: float,delta: float) -> void:
	var fill := smoothstep(.09,1.17,age)
	var pressure := smoothstep(.0,.18,age)*(1.0-smoothstep(.74,1.07,age))
	bowl.transform = frame
	bowl.present(1.0-smoothstep(.0,1.04,age),tilt,_season)
	bowl.advance(delta,G.hour(d))
	jet.flow(frame*bowl.spout(),leaf.transform*leaf.pour_point(),elapsed,pressure,.032,
		smoothstep(.0,.14,age),smoothstep(.91,1.07,age))

## Outdoor cues for the living Hollow. The little visitor must yield to a
## fold, a crossing and an unfinished greeting even after the camera leaves.
func still_for_visitors() -> bool:
	if not installed or scene or not is_visible_in_tree() or not is_instance_valid(glen):
		return false
	if glen.ambient_status().quiet:
		return false
	var d: Dictionary = glen.record.state
	return d.rain.cast<0 and W.SILL.both(d)

## Positions are route-local so no caller needs to inspect the render tree.
## Report the current living plant, not a preview or a remembered first print.
func open_petals() -> Array[Vector3]:
	var result: Array[Vector3] = []
	if not still_for_visitors() or not margins.visible or margins.flowers.size()!=2:
		return result
	var d: Dictionary = glen.record.state
	for side in 2:
		var sprig := W.SILL.at(d,side)
		if margins.flowers[side].visible and W.SILL.ready(d,side) and W.SILL.opens(sprig.line,side,d.minute):
			result.append(M.ORIGIN+margins.tip(side))
	return result

func release() -> void:
	nook.finish()
	margins.clear_choice()
	scene = false
	_resting = false
	if installed:
		race.stop()
		handle.step_at(.0)
		jet.hide()
		boat.hide()
		beetles.hide()
