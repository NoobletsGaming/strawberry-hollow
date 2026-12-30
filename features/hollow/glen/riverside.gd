extends Node3D
## The high stream begins at the end of Fern Bank. The inherited morning,
## adventure, guides and camera arm continue without a second scene.
const WOOD := preload("res://features/hollow/glen/land/woodland_clearing.gd")
const TRAIL := preload("res://features/hollow/glen/land/river_trail.gd")
const BOOK := TRAIL.BOOK
const MAP := WOOD.MAP
const FIX := preload("res://features/hollow/glen/land/bridge_repair.gd")
const DRIFT := preload("res://features/hollow/glen/land/stormfall.gd")
const STOPS := preload("res://features/hollow/glen/river_stops.gd")
const CRESS := preload("res://features/hollow/glen/visitors/cress/cress.gd")
const G := STOPS.G
var cress := CRESS.new()
var carry := preload("res://features/hollow/glen/river_board.gd").new()
var scene := preload("res://features/hollow/glen/river_visit.gd").new()
var down := preload("res://features/hollow/glen/blooms/seed_drift.gd").new()
var flower := preload("res://features/hollow/glen/blooms/bed.gd").new()
var verge := preload("res://features/hollow/glen/land/living_verge.gd").new()
var return_after := .0
var _tasks := 0
var _flower_code := ""
var _flower_season := -1
var _next_walk := .0
var _back := Vector3.INF
var _idle := .0
var _waving := .0
var _hello := .0
var _near_cress := false
var glen: Node3D
var wood := WOOD.new()
var storm := DRIFT.new()
var repairs: Array[FIX] = []
var _mask := -1
var _decks: Array[CollisionShape3D] = [null,null]
var _arm: SpringArm3D
var _exclude: Array[RID] = []
var _child := 0
var _started := false
var _ready_to_play := false

func setup(host: Node3D) -> void:
	name = "CloverReach"
	glen = host
	_arm = glen.opening.adaptive_actor.player.camera_arm
	add_child(wood)
	wood.name = "TheHighStream"
	add_child(storm)
	storm.name = "WashedUpBark"
	add_child(carry)
	carry.name = "OneMorePlank"
	add_child(flower)
	flower.hide()
	add_child(cress)
	cress.name = "Cress"
	add_child(down)
	down.name = "AsLightAsASeed"
	down.hide()
	down.arrived.connect(scene.seed_landed)
	add_child(verge)
	verge.name = "TurnedToLight"
	for i in 2:
		var assembly := FIX.new()
		assembly.name = "NewTimber" if i == 0 else "NewStems"
		add_child(assembly)
		repairs.append(assembly)
	hide()

func release() -> void:
	carry.release()
	if is_instance_valid(_arm):
		for rid: RID in _exclude:
			_arm.remove_excluded_object(rid)
	_exclude.clear()

func _camera_cover() -> void:
	while _child < wood.get_child_count():
		var child := wood.get_child(_child)
		_child += 1
		if child is StaticBody3D:
			# Tree cylinders are genuine occluders. Retain their masks.
			if child.get_child_count() and child.get_child(0) is CollisionShape3D \
					and child.get_child(0).shape is CylinderShape3D:
				continue
			var rid: RID = child.get_rid()
			_arm.add_excluded_object(rid)
			_exclude.append(rid)
		elif child is MeshInstance3D:
			var kind: String = child.get_meta(&"surface","")
			if kind in ["ReachGround","RunningWater"]:
				glen.hill_camera.surface(child,.12)
			elif kind in ["ReachTrunks","MossPads","ShoreAndPlotStone"]:
				glen.hill_camera.surface(child,.026)

func _step() -> void:
	if not wood._built:
		wood.build_step()
		_camera_cover()
	elif not storm._built:
		storm.setup()
	elif repairs[0]._index < 0:
		repairs[0].setup(0)
	elif repairs[1]._index < 0:
		repairs[1].setup(1)
	else:
		match _tasks:
			0:
				carry.setup(self)
			1:
				var p := MAP.position_on(STOPS.FRIEND)-Vector3.UP*.04
				cress.ground(p,p + Vector3(-1,.58,-.93))
				cress.setup()
			2:
				flower.setup(6)
				for item in flower.get_children():
					if item is Node3D and item != flower._flower:
						item.hide()
			3:
				verge.setup()
			4:
				down.setup()
			_:
				_ready_to_play = true
		_tasks += 1

func _deck(i: int) -> CollisionShape3D:
	# Reuse the smooth walking ribbon, leaving tall guard walls and the
	# small gaps between leaves out of the orbit camera's collision.
	var ends := MAP.bridge_ends(i)
	var half := float(MAP.BRIDGE_HALF[i])+.087
	var shell := PackedVector3Array()
	for j in 16:
		var a := ends[0].lerp(ends[1],j/16.0)
		var b := ends[0].lerp(ends[1],(j+1)/16.0)
		a.y = MAP.bridge_y(Vector2(a.x,a.z),i)
		b.y = MAP.bridge_y(Vector2(b.x,b.z),i)
		var side := Vector3.BACK*half
		for point: Vector3 in [a-side,b-side,a+side,a+side,b-side,b+side]:
			shell.append(point)
	return glen.hill_camera.cover(wood._bridges[i],shell,.148)

func _sync(d: Dictionary) -> void:
	if not _ready_to_play:
		return
	var timber: bool = d.river.timber >= 0
	var live: bool = d.river.living >= 0
	var mask := int(timber) + 2 * int(live)
	if _mask == mask:
		return
	_mask = mask
	wood.set_open(true,timber,live)
	for i in 2:
		var open: bool = timber if i == 0 else live
		if open and not is_instance_valid(_decks[i]):
			_decks[i] = _deck(i)
		if is_instance_valid(_decks[i]):
			_decks[i].disabled = not open
		if open:
			repairs[i].pose(1,0)
		else:
			repairs[i].hide()

func advance(delta: float, d: Dictionary, feet: Vector3, eye: Vector3, dirty: bool) -> void:
	if d.restoration < 2 or feet.x < 38.5:
		if visible:
			carry.stow()
			hide()
		return
	if not _ready_to_play:
		# Build one small piece at a time from the garden. A restored
		# player on the hill must have a solid path on the first frame.
		_step()
		if feet.x >= 61.5:
			while not _ready_to_play:
				_step()
		if not _ready_to_play:
			return
	visible = feet.x >= 44.0
	if not visible:
		carry.stow()
		return
	_sync(d)
	wood.advance(delta,G.hour(d),G.season(d))
	_board(delta,d,feet)
	if scene.mode == "":
		_friend(delta,d,feet,eye)
	if d.river.living >= 0 and scene.index != 1:
		bloom(d.river.line,1.0,.0,delta)
	cress.visible = feet.x > 57.0
	if dirty or not _started:
		verge.set_visit(BOOK.verge(d))
		verge.set_hour(G.hour(d))
		verge.set_season(G.season(d))
	storm.set_highlight(d.river.timber < 0 and d.river.board < 0 and feet.distance_to(DRIFT.stance().origin) < 5.5)
	if dirty or not _started:
		_started = true
		storm.set_taken(d.river.board >= 0)
		storm.set_regrowth(clampf(float(d.minute - d.river.board)/1080.0,0,1) if d.river.board >= 0 else 0.0)

func _board(delta: float, d: Dictionary, feet: Vector3) -> void:
	if glen.mode == "tend" and glen._current.verb == "lift_board":
		return
	if not BOOK.board_held(d):
		if d.river.rack >= 0 and d.river.timber < 0 and scene.index != 0:
			carry.lay_out()
		else:
			carry.stow()
	elif glen.mode != "" or glen.day.away or glen.route.traversal._busy():
		carry.stow()
	elif feet.x < 70.0 or feet.x > 82.1 or d.house.carry:
		# Taking a different path does not trap either hand or strand the
		# large plank at the wrong end. Its only destination is the rack.
		if glen.record.problem == "" or glen._until <= 0:
			glen._commit("rack_board")
		carry.lay_out()
	else:
		carry.held(delta)

func _friend(delta: float, d: Dictionary, feet: Vector3, eye: Vector3) -> void:
	if feet.x < 57.0:
		_near_cress = false
		_waving = 0
		return
	_idle = fmod(_idle+delta,1200)
	return_after = maxf(.0,return_after-delta)
	_next_walk = maxf(.0,_next_walk-delta)
	var close := cress.position.distance_to(feet) < 2.42
	var aim := feet+Vector3.UP*.78
	var toward := aim-cress.position
	var home := MAP.position_on(STOPS.FRIEND)-Vector3.UP*.04
	var offset := cress.position.distance_to(home)
	if not cress._moving:
		if close:
			cress.rotation.y = lerp_angle(cress.rotation.y,atan2(toward.x,toward.z),clampf(delta*5,0,1))
			cress.aim_at(aim)
			_next_walk = 2.0
		elif return_after <= 0 and offset > 2.0:
			cress.stroll_to(home,maxf(1.3,.61*offset))
			_next_walk = 5.0
		elif _next_walk <= 0:
			var near := STOPS.FRIEND
			var reach := Vector2(.88*sin(.53*_idle),.69*cos(.61*_idle))
			_back = MAP.position_on(near+reach)-Vector3.UP*.04
			cress.stroll_to(_back,1.42)
			_next_walk = 6.4
	_hello = maxf(0,_hello-delta)
	if close and not cress._moving and not _near_cress and d.river.met >= 0 and _hello <= 0:
		_waving = 1.1
		_hello = 14.0
		_near_cress = true
	if not close and cress.position.distance_to(feet) > 3.7:
		_near_cress = false
	_waving = maxf(0,_waving-delta)
	if _waving > 0 and close:
		cress.gesture("greet",1.0-_waving/1.1)
	elif not close and not cress._moving and _next_walk > 1.22:
		cress.gesture("gather",1.0-clampf((_next_walk-1.22)/3.43,0,1))
	else:
		cress.gesture("idle",.0)
	cress.advance(delta,G.hour(d),aim if close else eye,Vector3.INF)

func bloom(line: String, p: float, time: float, delta: float) -> void:
	var d: Dictionary = glen.record.state
	var season := G.season(d)
	if _flower_code != line or _flower_season != season:
		_flower_code = line
		_flower_season = season
		flower.present(G.BOOK.looks(line,2783,false),1.0,false,season,false)
		flower._roots.hide()
		flower.open_amount(1.0)
	repairs[1]._flower.hide()
	var show_amount := smoothstep(.56,.88,p)
	flower.visible = show_amount > .002
	if flower.visible:
		flower.transform = FIX._flower_pose(show_amount,p,time)
		flower.scale *= .46
		flower.advance(delta,G.hour(d))

func hit(feet: Vector3) -> Dictionary:
	var location := STOPS.nearest(glen.record.state,feet,cress.position) if _ready_to_play else ""
	return {"place":location,"site":-1,"visitors":[]}

func actions(position_name: String) -> Array:
	return STOPS.entries(glen.record.state,position_name)

func notes(d: Dictionary, pins: bool) -> Array:
	var point := cress.position if _ready_to_play else Vector3.INF
	return STOPS.thoughts(glen,d,point,pins)
