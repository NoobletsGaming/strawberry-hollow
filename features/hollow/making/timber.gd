extends "res://features/hollow/nursery/soil_sling.gd"
## A bundle over two grips. The grips use exactly the same arm solver as
## live soil. This one is wide enough for a sprig to brush Chibi's ear.
const HEAP := Vector3(7.88,2.20,-33.72)
const MODEL := HEAP + Vector3(0,0.41,0)
# Leave depth for her fringe when she leans over the upper rail.
# The near tangent of each grip stays at its original palm target.
const DEPTH := 0.145
class HazelBundle extends Node3D:
	func crown_global() -> Vector3:
		return to_global(Vector3.UP*0.67)


var load_up := HazelBundle.new()
var coil: MeshInstance3D
var reeds: MeshInstance3D
var bag: Node3D
var gusset: MeshInstance3D
var _looplets: Array[MeshInstance3D] = []
var _pivot: Node3D
var _feet := Vector3.INF
var _age := 0.0
var _stride := 0.0
var _sway := 0.0
var _shed: Node3D
var _work: Node
var _rest: MeshInstance3D
var _thread: MeshInstance3D


func setup() -> void:
	var m := LOOM.new()
	load_up.name = "HazelRails"
	add_child(load_up)
	_shed = Node3D.new()
	_shed.name = "Cuttings"
	_shed.position = HEAP
	add_child(_shed)
	for i in 3:
		var t := Vector3(0.04*i,0.038,-0.34-0.054*i)
		m.cord([t+Vector3(-0.54,0,0.02),t,t+Vector3(0.54,0.03,-0.04)],[0.058],"724233",9)
	for i in 8:
		var t := Vector3(-0.37+i*0.105,0.056,-0.43)
		m.leaf(t,t+Vector3(-0.16+0.034*i,0.17+0.066*cos(4.1*i),-0.19),
			Vector3.RIGHT*0.066,Vector3.UP*0.11,"89ad46",5)
	m.piece(_shed,"UnderTheTwigs")
	# Two cashew-shaped handholds on the near face, over a soft band.
	for palm: Vector3 in [GRIP_L,GRIP_R]:
		m.loop(palm+Vector3.BACK*(0.068-DEPTH*0.5),Vector3.RIGHT*0.054,Vector3.BACK*(0.068+DEPTH*0.5),0.011,"ebc274")
	for i in 5:
		var y := 0.064+i*0.087
		var t := Vector3(0.032*sin(2.4*i),y,0.058+0.013*sin(i))
		var a := t+Vector3(-0.52-0.016*i,-0.008,0.02)
		var b := t+Vector3(0.48+cos(i*2.1)*0.036,0.044*i/5.0,-0.028)
		m.cord([a,t+Vector3(-0.23,0.012,0.04),t,b],[0.042,0.049,0.044,0.037],
			["804631","aa6734","77402f","a35934","8e4931"][i],12)
		for end in [a,b]:
			var sign_x := signf(end.x)
			m.oval(end,Vector3(0.013,0.041,0.039),"af683e","ffe0a3")
			m.loop(end+Vector3.RIGHT*sign_x*0.010,Vector3.UP*0.023,Vector3.BACK*0.020,0.0029,"ac6839")
	for x: float in [-0.177,0.177]:
		for d: float in [-0.009,0.009]:
			m.loop(Vector3(x+d,0.236,0.073),Vector3.BACK*0.118,Vector3.UP*0.235,0.012,"ffc668")
	var branch := Vector3(0.31,0.40,0.061)
	m.cord([branch,branch+Vector3(0.088,0.12,0),branch+Vector3(0.14,0.16,0)],[0.019,0.013,0.002],"805134")
	for i in 3:
		var t := branch+Vector3(0.042+0.026*i,0.08+0.033*i,0.0)
		m.leaf(t,t+Vector3(0.102*(-1 if i == 1 else 1),0.087,-0.04*i),
			Vector3(0.023,0,-0.044),Vector3.UP*0.054,"89ac4d",4)
	# Bind the two strands of the left strap together, well above the palms.
	_finish_binding(m,Vector3(-0.177,0.363,0.172),Vector3(0,0.011,-0.0036),
		Vector3.RIGHT*0.025,Vector3(0,0.0048,0.015))
	m.piece(load_up,"Stack").position.z = DEPTH
	for i in 5:
		var t := Vector3(0.0,0.457+0.006*(i%2),i*0.022)
		m.cord([t+Vector3(-0.58+0.014*i,0.037,0.013),t,t+Vector3(0.63-0.033*i,0.064,0.017)],
			[0.01,0.013,0.008],"bfd067",7)
	# Full, folded green blades and the cross ties show which load is
	# going to the water, even when the traveller hides its middle.
	for k in 4:
		var leaf := Vector3(-0.619 + k*0.019,0.465+0.012*(k%2),0.004+0.039*k)
		var end := leaf+Vector3(1.27-k*0.026,0.047-0.021*k,0.017)
		m.leaf(leaf,end,Vector3(0,0.008,0.058),Vector3.UP*(0.091+0.009*(k%2)),
			["60954c","8ba942","58894b","bbc85a"][k],5)
		for flank: float in [-1.0,1.0]:
			var stem := Vector3(0.401*flank,0.465,0.03 + k*0.026)
			var tip := stem+Vector3((0.20+0.037*k)*flank,0.071+0.073*sin(1.41*k),0.068*cos(1.92*k))
			m.leaf(stem,tip,Vector3(0.0,0.027,0.049),Vector3.UP*0.062,"85ac44" if k%2 else "cad667",4)
	for side: float in [-1.0,1.0]:
		for band: float in [-0.015,0.0,0.015]:
			m.loop(Vector3(side*0.401+band,0.47,0.073),Vector3.BACK*0.093,Vector3.UP*0.087,0.009,
				"ffe493" if band == 0.0 else "ac5c3c")
	reeds = m.piece(load_up,"TiedRushes")
	reeds.position.z = DEPTH
	for i in 5:
		m.loop(Vector3(-0.56,0.020+i*0.014,0.15),Vector3.RIGHT*0.101,
			Vector3.BACK*0.083,0.008,"f7c166")
	# Same hand on the loose coil. The free end curls down onto the grass.
	var tail := _finish_binding(m,Vector3(-0.626,0.048,0.213),Vector3(0.009,0,0.0064),
		Vector3.UP*0.038,Vector3(-0.008,0,0.012))
	m.cord([tail,tail+Vector3(0.011,-0.012,0.022),Vector3(-0.606,0.016,0.259),
		Vector3(-0.563,0.011,0.275),Vector3(-0.506,0.012,0.269),Vector3(-0.474,0.015,0.280),
		Vector3(-0.463,0.022,0.297)],[0.010,0.009,0.009,0.009,0.008,0.006,0.002],"ffd678",6)
	coil = m.piece(_shed,"CutLoosely")
	_sew(m)
	_bark_rest(m)
	put_back()


# The five turns and leaning eye already on the two posts of Pipkin’s bed.
# Sew directly into the host mesh so each finish leaves with its own material.
func _finish_binding(m: LOOM, at: Vector3, step: Vector3, span: Vector3, face: Vector3) -> Vector3:
	for i in 5:
		m.loop(at+step*(i-2),span+step*0.24,face,0.0066,"bd6d27" if i%2 == 0 else "ffd678")
	var root := at+face
	var rise := Vector3(-0.020,0.055,0.018)
	m.loop(root+rise,Vector3(0.046,0.013,0),rise,0.010,"ffe68e")
	return root


func bind_work(work: Node) -> void:
	_work = work


func _bark_rest(m: LOOM) -> void:
	# One split face on two log ends. The model's outer runners are
	# 37 mm below deck height. Leave the far edge low enough for the ties.
	for x: float in [-0.54,0.54]:
		var stump := Vector3(x,-0.42,0)
		m.cord([stump,stump+Vector3(0.012,0.16,0.018),stump+Vector3.UP*0.334],
			[0.175,0.121,0.147],"753e30",12)
		for i in 4:
			var root := Vector3(cos(i*1.57),0,sin(i*1.57))
			m.cord([stump+root*0.108+Vector3.UP*0.19,stump+root*0.153+Vector3.UP*0.038,
				stump+root*0.224],[0.011,0.032,0.007],"985638",6)
	# Flat heartwood above a ragged strip of bark and a golden cambium edge.
	var rim := [Vector2(-0.204,-0.036),Vector2(0.204,-0.036),
		Vector2(0.224,-0.051),Vector2(0.235,-0.079),Vector2(0.187,-0.114),
		Vector2(-0.173,-0.116),Vector2(-0.23,-0.078),Vector2(-0.223,-0.051)]
	var dyes := ["855138","935938","d89b59","774131","552f2b","533028","774131","d89b59"]
	for j in 23:
		var x := -0.81+j*1.62/22.0
		for k in 8:
			var p: Vector2 = rim[k]
			var fleck := sin(1.47*j + 0.74*k)
			m._point(Vector3(x+0.008*fleck,p.y+(0.006*fleck if k >= 3 else 0.0),
				p.x+0.010*sin(x*17.1+k*0.25)),Color(dyes[k]).lightened(0.045*fleck))
		if j:
			m._row(8)
		if j == 0 or j == 22:
			var cut := m.index-8
			for k in range(1,7):
				m.spool.add_index(cut)
				m.spool.add_index(cut+k if j == 0 else cut+k+1)
				m.spool.add_index(cut+k+1 if j == 0 else cut+k)
	for side: float in [-1.0,1.0]:
		for j in 3:
			var grain := []
			for i in 16:
				var x := -0.726+0.091*i+0.033*j
				grain.append(Vector3(x,-0.035,side*(0.136+0.018*j+0.005*sin(11*x+j))))
			m.cord(grain,[0.001,0.0021,0.002,0.0014],"ae7045" if j == 1 else "66372d",4)
		var chip := Vector3(side*0.749,-0.033,side*0.105)
		m.loop(chip,Vector3.RIGHT*0.038,Vector3.BACK*0.017,0.003,"67392a")
		m.loop(chip,Vector3.RIGHT*0.019,Vector3.BACK*0.009,0.002,"c0874c")
		for i in 4:
			var bud := Vector3(side*(0.65+0.043*i),-0.07,0.218)
			m.oval(bud,Vector3(0.041,0.017+0.012*sin(i),0.026),"435138","96a44e",0.1*i,0.42,8)
	_rest = m.piece(self,"BriarsWorkRest")
	_rest.position = MODEL
	_rest.hide()


func _sew(m: LOOM) -> void:
	bag = Node3D.new()
	bag.name = "RosehipSatchel"
	add_child(bag)
	# Bag origin is on her left hip, with the broad face to the rear.
	m.oval(Vector3.ZERO,Vector3(0.121,0.114,0.076),"613738","aa5041",0,0.038)
	m.oval(Vector3(0,0.043,-0.041),Vector3(0.122,0.078,0.055),"9a393e","db6944")
	m.loop(Vector3(0,0.045,0.0),Vector3.RIGHT*0.12,Vector3.BACK*0.085,0.007,"f9c773")
	m.cord([Vector3(-0.066,0.056,-0.052),Vector3(-0.13,0.095,-0.06),
		Vector3(-0.276,0.162,-0.022),Vector3(-0.266,0.157,0.076),
		Vector3(-0.068,0.072,0.08),Vector3(0.044,0.039,0.058)],[0.013],"844336")
	m.oval(Vector3(0,0,-0.097),Vector3(0.025,0.025,0.012),"db872c","ffe58a")
	for i in 4:
		var a := i*PI*0.5
		var dot := Vector3(sin(a)*0.010,cos(a)*0.010,-0.109)
		m.oval(dot,Vector3.ONE*0.0045,"814b33","af6237")
	m.piece(bag,"Rosehip")
	m.oval(Vector3(0.0,-0.059,0.011),Vector3(0.146,0.096,0.086),"3f5541","6d985b")
	for i in 11:
		var a := (i-5)*0.22
		var p := Vector3(0.143*sin(a),-0.087,-0.082*cos(a)+0.009)
		m.cord([p,p+Vector3(0.009,0.013,0)],[0.003],"ffde9a")
	gusset = m.piece(bag,"ExtraPocket")
	for i in 4:
		m.loop(Vector3(0.037*(i%2)-0.009,0.104+0.018*floorf(i*0.5),0.008+0.033*floorf(i*0.5)),
			Vector3.RIGHT*0.016,Vector3.UP*0.033,0.005,"ffd36e")
		_looplets.append(m.piece(bag,"Thread%d" % i))
	bag.hide()
	m.cord([Vector3.ZERO,Vector3(0.012,0.026,0.24),Vector3(0.016,0.032,0.47),
		Vector3(0.006,0.022,0.74),Vector3.BACK],[0.0045,0.0036,0.0032],"ffdc84",6)
	_thread = m.piece(self,"LastRunningStitch")
	_thread.hide()


func _stitch(t: float) -> void:
	# Draw the last loop taut between the new seam and the same posed palm.
	var hands = _work.motion.hands
	var rig: Skeleton3D = hands.get_skeleton()
	if rig == null:
		return
	var needle: Vector3 = rig.to_global((rig.get_bone_global_pose(rig.find_bone("hand_l")) *
		hands._palm(rig,"_l")).origin)
	var eye := bag.to_global(Vector3(0.105,-0.079,-0.055))
	var pull := smoothstep(1.22,1.39,t)*(1.0-smoothstep(1.51,1.86,t))
	var line := (needle-eye)*pull
	if line.length() <= 0.006:
		return
	var up := Vector3.RIGHT if absf(line.normalized().y) > 0.98 else Vector3.UP
	var frame := Basis.looking_at(-line,up).scaled_local(Vector3(1,1,line.length()))
	_thread.global_transform = Transform3D(frame,eye)
	_thread.show()


func _satchel(room: bool) -> void:
	var hip := _pivot.global_transform.orthonormalized() * Transform3D(
		Basis(Vector3.RIGHT,0.024*sin(_age*2.9)+0.052*_sway*sin(_stride)) * Basis(Vector3.UP,-0.38),
		Vector3(0.16,0.321+0.012*_sway*absf(sin(_stride)),-0.159))
	_thread.hide()
	bag.global_transform = hip
	gusset.visible = room
	gusset.scale = Vector3.ONE
	if not bag.visible or not is_instance_valid(_work) or _work.phase != &"sew":
		return
	var t: float = _work.motion.elapsed
	var settle := smoothstep(0.10,0.78,t)*(1.0-smoothstep(1.62,2.17,t))
	var facing: Basis = _work.motion._mark.basis
	var mat: Vector3 = _work.motion.focus + facing*Vector3(0,0.086,-0.093)
	var down := Transform3D(facing*Basis(Vector3.RIGHT,PI*0.5),mat)
	bag.global_transform = hip.interpolate_with(global_transform*down,settle)
	bag.global_position.y += 0.066*sin(settle*PI)
	# The paid pocket opens out from the fold under Chibi's thumb.
	if room:
		gusset.scale.x = 0.13+0.87*smoothstep(1.22,1.44,t)
		_stitch(t)


func carry(_bloom: Node3D, pose: Transform3D, _lift: float) -> void:
	# Wait for Chibi's step to finish before easing the rails into line.
	# Match both grip points exactly before the kneeling clip closes her hands.
	if is_instance_valid(_work) and _work.phase == &"lift" and _work.motion.elapsed < 1.0:
		var turn := smoothstep(0.50,1.0,_work.motion.elapsed)
		var flat: Basis = _work.motion._mark.basis
		pose.basis = Basis.IDENTITY.slerp(flat,turn).slerp(pose.basis,smoothstep(0.88,1.0,turn))
	load_up.transform = pose
	load_up.show()


func release() -> void:
	# Chibi eases off the grips during contact. The receipt decides
	# where the wood remains when the animation is over.
	pass


func put_back() -> void:
	load_up.transform = Transform3D(Basis.IDENTITY,HEAP + Vector3.UP*0.043)
	load_up.show()
	reeds.hide()


func advance(delta: float, route: Node, state: Dictionary, held: bool, planning: bool) -> void:
	if state.is_empty():
		hide()
		return
	show()
	if not is_instance_valid(_pivot):
		_pivot = route.opening.runner.get_node("AnimationPresenter").visual_pivot
	var at := _pivot.global_position
	var walked := at.distance_to(_feet) if _feet.is_finite() else 0.0
	_feet = at
	_age += delta
	_sway = lerpf(_sway,minf(walked/maxf(delta,0.001),2.0),1.0-exp(-6.7*delta))
	_stride += minf(walked,0.13)*7.6
	_rest.visible = planning
	for i in 4:
		_looplets[i].visible = i < state.cord
	bag.visible = route.day.beat == &"morning" and (state.learned or state.cord > 0) and route.opening.runner.visible
	_satchel(state.capacity == 4)
	coil.visible = state.ready
	if state.supplied or not held:
		load_up.visible = not state.supplied and not planning


func reset() -> void:
	_work = null
	for item in [load_up,_shed,bag,_rest,_thread]:
		if is_instance_valid(item):
			item.free()
	_looplets.clear()
