extends Node3D
## Two little places for a home. The real shelter serves as the editable
## preview. The collision, letter and resident belong to the saved site.
const S := preload("res://features/hollow/glen/sites.gd")
const G := S.G
const M := S.M
const HOME := preload("res://features/hollow/glen/visitors/mouse/house.gd")
const PLANS := preload("res://features/hollow/glen/design_page.gd")
const FOLD := preload("res://features/hollow/glen/blooms/gather_patch.gd")
const BUNDLE := preload("res://features/hollow/glen/blooms/gather_bundle.gd")
const SATCHEL := preload("res://features/hollow/glen/blooms/satchel.gd")
const ARMS := preload("res://features/hollow/glen/carried.gd")
const JOINERS := preload("res://features/hollow/glen/visitors/joiners.gd")
const INK := preload("res://features/hollow/moss/loom.gd")
const BED := preload("res://features/hollow/glen/blooms/bed.gd")
const WREN := preload("res://features/hollow/homemaking/wren_placement.gd")
const MODES := ["draft","relocate","welcome","visit_home","satchel","resource","wren"]
const LIGHT := Color("ffbf78")
var glen: Node3D
var plans := PLANS.new()
var wren := WREN.new()
var house := HOME.new()
var flower := BED.new()
var crew := JOINERS.new()
var solid := StaticBody3D.new()
var bundle := BUNDLE.new()
var hands: ARMS
var bag := SATCHEL.new()
var patch: Array[FOLD] = []
var stakes: Array[Node3D] = []
var stacks: Array[BUNDLE] = []
var _returning := false
var _off_site := false
var _warm := OmniLight3D.new()
var _marker := -1
var _edit := false
var _loaded := false
var _current := -1
var _build := 0.0
var _goal := 0.0
var _peel := 0.0
var _walk := false
var _dressed := false
var _page_offset := 0
var _contents := []
var _colour := ""
var _tag := ""
var _bend := 0.0

func setup(host: Node3D) -> void:
	glen = host
	name = "LittleHomes"
	for item: Node in [house,flower,crew,solid,bundle,bag,_warm,plans,wren]:
		add_child(item)
	house.hide()
	flower.hide()
	crew.hide()
	bundle.hide()
	bag.hide()
	_warm.hide()
	plans.setup(host)
	wren.setup(host)
	solid.name = "AHomeForOne"
	solid.collision_layer = 0
	solid.collision_mask = 0
	var wall := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.height = .87
	shape.radius = .483
	wall.shape = shape
	wall.position.y = shape.height*.5
	solid.add_child(wall)
	glen.opening.adaptive_actor.player.camera_arm.add_excluded_object(solid.get_rid())
	_warm.light_color = LIGHT
	_warm.light_energy = .53
	_warm.omni_range = 1.78
	_warm.shadow_enabled = false
	_warm.omni_attenuation = 1.3

func _build_patches() -> void:
	if _loaded:
		return
	_loaded = true
	for i in 3:
		var node := FOLD.new()
		node.name = "Found"+M.KINDS[i].capitalize()
		add_child(node)
		node.position = S.PATCH[i]+Vector3.UP*.005
		node.rotation.y = -i*.78
		node.setup(M.KINDS[i],7+i)
		patch.append(node)
	for i in S.PLOTS.size():
		var note := _little_stake()
		note.transform = S.design_frame(i,0)
		stakes.append(note)
		var heap := BUNDLE.new()
		add_child(heap)
		heap.setup("leaves",.60)
		heap.hide()
		heap.position = pile(i)
		stacks.append(heap)
	bundle.setup("leaves")

func _little_stake() -> Node3D:
	var sign := Node3D.new()
	sign.name = "TwoPegs"
	add_child(sign)
	var ink := INK.new()
	for i in 6:
		var a := TAU*i/6.0+.19
		var at := Vector3(cos(a)*.542,0,sin(a)*.49)
		ink.oval(at,Vector3(.096,.053,.070),"b37e4c","f6c37b",.15*sin(a),a,11)
		var next := Vector3(cos(a+PI/3)*.542,0,sin(a+PI/3)*.49)
		ink.cord([at,(at+next)/2+Vector3.UP*.035,next],[.013],"99a547",5)
	var p := Vector3(-.39,.02,-.28)
	ink.cord([p,p+Vector3(.026,.54,0),p+Vector3(0,.64,.02)],[.047,.036,.024],"8e5137",8)
	ink.oval(p+Vector3(.017,.41,.021),Vector3(.211,.148,.038),"af753d","e4aa60",-.08,0,14)
	var home := p+Vector3(0,.41,.066)
	ink.cord([home+Vector3(-.087,.01,0),home+Vector3(.01,.091,0),home+Vector3(.107,.022,0)],[.016],"fff0c1",7)
	ink.cord([home+Vector3(-.055,.034,0),home+Vector3(-.058,-.060,0),
		home+Vector3(.073,-.053,0),home+Vector3(.068,.04,0)],[.011],"ffebbc",6)
	ink.oval(home+Vector3(.01,-.03,.003),Vector3(.022,.033,.011),"84462f","93481f",0,0,9)
	for j: float in [-1.0,1.0]:
		ink.oval(p+Vector3(j*.069,.58+.026*j,.036),Vector3(.095,.041,.024),"478445","bbcd61",j*.59,-j*.27,12)
		ink.cord([p+Vector3(0,.58,.063),p+Vector3(j*.133,.58+.063*j,.063)],[.004],"e2db76",5)
	ink.loop(p+Vector3(.015,.222,0),Vector3.RIGHT*.045,Vector3.BACK*.046,.016,"c26142")
	ink.piece(sign,"LeafAndDwelling")
	return sign

func _mark_at(n: int, plan: Dictionary) -> void:
	if not house._built:
		house.setup()
		flower.setup(9)
		flower._soil.hide()
		flower.scale = Vector3.ONE*.50
	house.show()
	house.transform = S.design_frame(n,plan.turn)
	wren.present(house.transform)
	house.configure(plan.roof,plan.line,plan.window,plan.moss*.5)
	flower.position = house.transform * house.anchor("flower").origin
	if _colour != plan.line:
		_colour = plan.line
		flower.present(G.BOOK.looks(_colour,818,false),1.0,false,G.season(glen.record.state),false)
		flower.open_amount(1)
	_warm.position = house.transform*Vector3(.27,.41,.36)

func preview(n: int, plan: Dictionary, row: int) -> void:
	_edit = true
	_marker = n
	_mark_at(n,plan)
	house.set_build(3.0)
	_peel = 1.0 if row in [2,3] else .0
	flower.show()

func _place(d: Dictionary) -> void:
	var h: Dictionary = d.house
	if h.site < 0:
		house.hide()
		flower.hide()
		_warm.hide()
		solid.collision_layer = 0
		return
	if _current == -1 or h.site != _current:
		_build = float(h.built)
	_current = h.site
	_goal = float(h.built)
	_mark_at(_current,h)
	solid.position = S.PLOTS[_current]
	solid.collision_layer = 1 if h.since >= 0 and _can_stand_here() else 0
	var help: bool = h.help >= 0 and h.built < M.STAGES
	if help:
		var key := "%s,%s,%s" % [h.site,h.built,h.turn]
		if key != _tag:
			if _tag != "":
				crew.celebrate()
			crew.show()
			crew.present(_anchors(h.built),h.built,"delegated" if h.method == "friends" else "together")
			_tag = key
	elif _tag != "":
		crew.celebrate()
		crew.finish()
		_tag = ""

func _can_stand_here() -> bool:
	var p: Vector3 = glen.route.traversal.local_feet
	return Vector2(p.x-solid.position.x,p.z-solid.position.z).length() > .79

func _anchors(stage: int) -> Dictionary:
	var y := .22 if stage == 2 else .0
	var z := .38 if stage == 1 else .02
	var level := .73 if stage == 2 else .18
	var f := house.transform
	var tool := f*Vector3(.46,level,z-.095)
	return {"a":f*Transform3D(Basis(Vector3.UP,PI*.5),Vector3(-.58,y,z)),
		"b":f*Transform3D(Basis(Vector3.UP,-PI*.5),Vector3(.58,y,z)),
		"work_a":f*Vector3(-.46,level,z-.095),"work_b":tool,"tool":tool}

func safe_point(d: Dictionary, feet: Vector3) -> Vector3:
	if d.house.since < 0:
		return feet
	var frame := S.design_frame(d.house.site,d.house.turn)
	var v := feet-frame.origin
	v.y = 0
	if v.length() < .84 and absf(feet.y-frame.origin.y) < 1.75:
		return frame*Vector3(0,.04,1.06)
	return feet

func _ribbon(d: Dictionary) -> void:
	var h: Dictionary = d.house
	var items: Array = []
	for i in 2:
		if h.stock[i] > 0:
			items.append({"kind":M.KINDS[i]})
	if d.brush != "":
		items.append({"kind":"brush","code":d.brush})
	items.append({"kind":"seed","code":d.selected})
	if d.nest.visits > 0:
		items.append({"kind":"gift","code":d.nest.last})
	bag.set_capacity(h.pockets)
	_contents = items
	_show_items()

func _show_items() -> void:
	if _contents.is_empty():
		return
	var window := []
	for i in _contents.size():
		window.append(_contents[posmod(i+_page_offset,_contents.size())])
	bag.present(window)

func _set_on_grass(site: int) -> void:
	if not _dressed:
		return
	bag.detach_from_bone(self,false)
	bag._strap.hide()
	bag.transform = S.design_frame(site,0)*Transform3D(Basis(Vector3.UP,PI),Vector3(.008,.205,1.08))
	_page_offset = 0
	_show_items()
	bag.set_open(true)

func _buckle() -> void:
	if not _dressed or bag.get_parent() != self:
		return
	bag._strap.show()
	bag.set_open(false)
	bag.advance(1.0)
	_dressed = bag.attach_to(glen.opening.player_skeleton())
	_page_offset = 0

func _need_hands() -> void:
	if not is_instance_valid(hands):
		hands = ARMS.new()
		hands.name = "ArmsFull"
		hands.meeting = glen.opening.meeting
		hands.bundle = bundle
		glen.opening.player_skeleton().add_child(hands)

func pile(site: int) -> Vector3:
	return S.design_frame(site,0)*Vector3(.54,.135,.36)

func handful(task: Node3D, item: Dictionary) -> void:
	var site: int = item.site
	var found: bool = item.verb == "gather_patch" and site == 2
	if not found and item.verb not in ["put_down","carry_again"]:
		return
	_need_hands()
	hands.active = false
	task._seed.hide()
	var start := S.PATCH[2]+Vector3.UP*.14 if found else pile(site)
	var shape := Transform3D(Basis.IDENTITY.scaled(Vector3(.49,.306,.49)),start)
	var raising: bool = item.verb != "put_down"
	hands.transfer(task,raising,global_transform*shape)
	if not found and bundle.visible:
		stacks[site].hide()
	if raising and task.progress > .68:
		hands.strength = 1.0

func hands_free() -> void:
	bundle.hide()
	if is_instance_valid(hands):
		hands.active = false

func village(delta: float, d: Dictionary, feet: Vector3, free_walk: bool) -> void:
	if feet.x < 27.0:
		_returning = true
	if not free_walk or not M.worn(d):
		withdraw()
		return
	if d.house.carry:
		bundle.setup("leaves")
	_kit(d,delta,feet,not _off_site)
	_off_site = true

func _kit(d: Dictionary, delta: float, feet: Vector3, refresh: bool) -> void:
	var worn := M.worn(d)
	if not worn:
		return
	if not _dressed:
		_dressed = bag.attach_to(glen.opening.player_skeleton())
		refresh = true
	if refresh:
		_ribbon(d)
	bag.visible = _dressed and feet.x < 114.0
	bag.advance(delta,G.hour(d))
	var carry: bool = d.house.carry and glen.mode == "" and not glen.day.away \
		and not glen.day.garden.hands.active and not glen.route.traversal._busy()
	if carry:
		_need_hands()
	if is_instance_valid(hands):
		hands.strength = move_toward(hands.strength,1.0 if carry else .0,delta*5.4)
		hands.active = carry
		bundle.visible = carry
		if carry:
			bundle.advance(delta,G.hour(d))
			bundle.scale = Vector3.ONE

func withdraw() -> void:
	_off_site = false
	bag.hide()
	hands_free()

func release() -> void:
	withdraw()
	if is_instance_valid(hands):
		hands.queue_free()
		hands = null
	if is_instance_valid(bag) and _dressed and is_inside_tree():
		bag.detach_from_bone(self,false)
	_dressed = false
	if is_instance_valid(solid) and is_instance_valid(glen) and is_instance_valid(glen.opening) \
			and is_instance_valid(glen.opening.adaptive_actor):
		var arm: SpringArm3D = glen.opening.adaptive_actor.player.camera_arm
		if is_instance_valid(arm):
			arm.remove_excluded_object(solid.get_rid())

func advance(delta: float, d: Dictionary, feet: Vector3, eye: Vector3, dirty: bool) -> void:
	if glen.mode == "wren":
		wren.advance(delta)
	if feet.x < 27:
		_returning = true
		return
	if feet.x >= 31.10 and _off_site:
		_off_site = false
		dirty = true
	if feet.x > 60:
		_returning = true
		if d.house.carry:
			bundle.setup("leaves")
		_kit(d,delta,feet,dirty)
		return
	if _returning:
		dirty = true
		_returning = false
	if not _loaded:
		_build_patches()
		dirty = true
	var h: Dictionary = d.house
	var hour := G.hour(d)
	if dirty:
		for i in 3:
			var amount := M.grown(d,i)
			patch[i].present("intact" if amount >= 1.0 else "picked" if amount < .05 else "regrowing",amount)
		if not _edit:
			_place(d)
	for site: FOLD in patch:
		site.advance(delta,hour)
	if feet.x >= 31.10:
		_kit(d,delta,feet,dirty)
	if h.since >= 0 and solid.collision_layer == 0 and _can_stand_here():
		solid.collision_layer = 1
	for i in S.PLOTS.size():
		stakes[i].visible = not (i == _marker if _edit else i == h.site and h.since >= 0)
	if not _edit:
		_build = move_toward(_build,_goal,delta*1.24)
		house.visible = h.since >= 0 and _build > .0
		flower.visible = _build > .58
		if house.visible:
			house.set_build(_build)
	for i in stacks.size():
		var heap: BUNDLE = stacks[i]
		heap.visible = h.heaps[i] > 0 and not _edit
		if heap.visible:
			heap.scale = Vector3(.82,.51+.115*(h.heaps[i]-1),.82)
			heap.advance(delta,hour)
	crew.visible = not _edit
	if crew._built and crew.visible:
		crew.advance(delta,hour,eye,feet+Vector3.UP*.71)
	if flower.visible:
		flower.advance(delta,hour)
	if house.visible:
		var working: bool = glen.mode == "sew_pocket" and feet.distance_to(house.position) < 2.15
		_bend = move_toward(_bend,1.0 if working else _peel,delta*(3.35 if working else 1.88))
		house.peel(_bend)
	_warm.visible = house.visible and (_edit or h.built == 3) and (hour < 6.8 or hour > 17.55) and h.window

func touched(action: String, site: int) -> void:
	if action == "gather_patch":
		if site >= 0 and site < patch.size():
			patch[site].respond("gather")
	elif action == "invite_home":
		glen.hedge.home.invited()
	if action in ["start_home","fit_home","move_home"]:
		var feet: Vector3 = glen.route.traversal.local_feet
		var exit := safe_point(glen.record.state,feet)
		if feet != exit:
			glen.route.traversal.at_mark(exit,glen.opening.adaptive_actor.player._camera_yaw)
	var pos: Vector3 = S.PATCH[site] if action == "gather_patch" else S.PLOTS[site]
	glen.sound.cue("rustle" if action in ["gather_patch","carry_again","put_down"] else "plant","cup",4,pos)

func enter(mode: String, site: int) -> void:
	_marker = site
	match mode:
		"wren":
			wren.begin(site)
		"draft":
			plans.begin(site)
		"relocate":
			preview(site,M.choice(glen.record.state),0)
		"visit_home":
			if glen.record.state.house.built == 3:
				_peel = 1.0
		"satchel":
			_set_on_grass(site)

func leave() -> void:
	wren.finish()
	if plans.visible:
		plans.finish()
	if is_instance_valid(bag):
		bag.set_open(false)
		_buckle()
	_peel = 0.0
	_edit = false
	_marker = -1
	glen._dirty = true

func accept(mode: String, site: int) -> void:
	match mode:
		"wren":
			if not wren.accept():
				return
		"satchel":
			_page_offset += 1
			_show_items()
			glen.sound.cue("rustle","cup",4,bag.position)
			return
		"draft":
			if not glen._commit("design",site,plans.plan):
				return
		"relocate":
			if not glen._commit("move_home",site):
				return
		"welcome":
			if not glen._commit("invite_home",site):
				return
			glen.mode = "visit_home"
			glen._time = .43
			enter("visit_home",site)
			return
	glen._leave()

func words(mode: String, d: Dictionary) -> Dictionary:
	var label := ""
	var text := ""
	var h: Dictionary = d.house
	match mode:
		"wren":
			return wren.words(d)
		"resource":
			text = glen._current.words
		"visit_home":
			if h.built == M.STAGES:
				if h.resident < 0:
					text = "A bed, all ready for a friend."
				elif glen.hedge.home.curl > .78:
					text = "Her ears go on twitching, even in her sleep."
				elif not glen.hedge.home.settled():
					text = "I can hear her feet in the leaves."
				else:
					text = "There. The softest spot."
			else:
				text = ["They’ve found a piece the right length.","The little one is keeping the ends together.","The best leaf goes on top."][h.built]
		"relocate":
			label = "Move it here"
			text = "Same bed and the same door. Only the view will change."
		"welcome":
			label = "Invite her"
			text = "I wonder if she’d like the view from here."
		"satchel":
			label = "Look inside" if _contents.size() > 1 else ""
			var what: Dictionary = _contents[posmod(_page_offset,_contents.size())]
			match what.kind:
				"seed":
					text = "My packet of %s seeds." % G.title(d,what.code)
				"gift":
					text = "She saved a %s seed for me." % G.title(d,what.code)
				"brush":
					text = "The brush is still yellow with %s pollen." % G.title(d,what.code)
				_:
					text = "Moss  %s    ·    Bark  %s    ·    Leaf piles  %s" % [h.stock[0],h.stock[1],h.stock[2]]
	return {"label":label,"text":text}

func shot(mode: String, site: int) -> Dictionary:
	if mode == "wren":
		return wren.shot()
	if mode == "satchel":
		var frame := global_transform.affine_inverse()*bag.global_transform
		var eye := frame*Vector3(.291,.743,-.80)
		return {"eye":eye,"aim":frame*Vector3(0,.046,-.03),"fov":39.8}
	if mode == "resource":
		var at := patch[site].transform
		var view := at*patch[site].camera_anchor()
		return {"eye":view.origin,"aim":at*Vector3(0,.11,.006),"fov":42.5}
	var frame := S.design_frame(site,0)
	# Keep the path behind the camera and the rendered house to the
	# left of the paper. Turning its door still changes the visible view.
	var target := frame*Vector3(.0,.36,.035)
	var eye := frame*Vector3(.75,1.35,2.88)
	var fov := 38.0
	if mode == "visit_home":
		var h: Dictionary = glen.record.state.house
		var guest: bool = h.resident >= 0
		if guest:
			frame = home_mark(glen.record.state)
		eye = frame*(Vector3(.19,.811,1.31) if guest else Vector3(.28,1.65,2.12))
		target = frame*(Vector3(.023,.25,-.16) if guest else Vector3(0,.41,.03))
		fov = 33 if guest else 43
		var trip = glen.hedge.home
		if guest and trip.length > .0:
			var follow: Dictionary = trip.shot()
			var along := smoothstep(.4,2.32,trip.length-trip.distance)
			target = target.lerp(follow.aim,along)
			eye = eye.lerp(follow.eye,along)+Vector3.UP*sin(PI*along)*.60
	if mode == "draft":
		var width: Vector2 = get_viewport().get_visible_rect().size
		var span := width.x/maxf(1.0,width.y)
		eye = frame*Vector3(.22,1.40,3.02)
		target = frame*Vector3(.0,.385,.0)
		var right := (target-eye).normalized().cross(Vector3.UP)
		var offset := right*clampf(span*.39,.29,.92)
		eye += offset
		target += offset
		fov = 41
	return {"eye":eye,"aim":target,"fov":fov}

func home_mark(d: Dictionary) -> Transform3D:
	if d.house.site < 0:
		return Transform3D.IDENTITY
	return S.design_frame(d.house.site,d.house.turn)

func notes(d: Dictionary, feet: Vector3, pins: bool) -> Array:
	var found := []
	var h: Dictionary = d.house
	var n := S.spot(d,feet)
	if pins:
		for i in 3:
			if h.cut[i] >= 0:
				found.append(glen._note("patch%d"%i,S.MATERIAL[i].capitalize(),"It grows back in its own time.",S.PATCH[i],1.10))
		if h.site >= 0:
			found.append(glen._note("home","The mouse house" if h.resident >= 0 else "A little home",S.TITLES[n],S.PLOTS[n]))
		return found
	if h.carry:
		found.append(glen._note("pile","An armful of leaves","There’s a stake %s." % S.PLACE[n],S.PLOTS[n]))
		return found
	if h.site < 0:
		if h.cut.max() >= 0 or d.nest.visits > 0:
			found.append(glen._note("plan","A little home","I could plan one at the stake %s." % S.PLACE[n],S.PLOTS[n]))
	elif h.since < 0:
		var id := S.unused(d)
		if id >= 0:
			found.append(glen._note("supply","A little home","I’ll look for %s." % S.MATERIAL[id],S.PATCH[id],1.11))
		else:
			found.append(glen._note("make","A little home","I have everything I need.",S.PLOTS[n]))
	elif h.built < M.STAGES and h.help < 0:
		found.append(glen._note("fit","A little home","I can work on the next layer or ask for a hand.",S.PLOTS[n]))
	elif h.built == M.STAGES and d.nest.visits > 0 and h.resident < 0:
		found.append(glen._note("come","Would she stay?","I could invite her to move in.",S.PLOTS[n]))
	return found
