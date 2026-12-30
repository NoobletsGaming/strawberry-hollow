extends RefCounted
## Chibi's pencil follows her own walk. The compass can use the living
## world, but these pages take only landmarks and remembered observations.
const STREET := preload("res://features/act_opening/field_trail.gd")
const STOP := preload("res://features/hollow/silk/lace.gd").STOP
const NEST := preload("res://features/hollow/moss/nook.gd").BED
const HAZEL := preload("res://features/hollow/making/timber.gd").HEAP
const PODS := preload("res://features/hollow/meadow/sites.gd").GATHER
const PLACES := preload("res://features/hollow/album/place.gd")
const TREE := Vector3(0,2.20,-32.15)
const SUNRISE := Vector3(27.,2.2,-40.05)
const HOME := Vector3(2.1,.12,.1)
const TOWN := "town"
const HOLLOW := "hollow"
const FAMILIAR := 2
const DISTANT := 1
# Title and recollection are separate so a distant drawing needn't know its name.
const ROAD := {
	"home":["house",HOME,10.,28.,"Our new house","My room is upstairs. I can see such a long way from the window."],
	"pitch":["pitch",Vector3(29,0,5),19.,47.,"The playing field","The path runs along the fence. I can hear a ball when it hits the wood."],
	"park":["park",STREET.INVITE,9.,24.,"The park","I found a butterfly here. Or perhaps it found me."],
	"log":["log",STREET.SADDLE,4.2,19.,"The fallen tree","The bark dips in the middle. That’s where I can get a foot up."],
	"bend":["leaf",Vector3(145,0,-23),8.,16.,"A bend in the trees","The path curls away through the tall grass."],
	"bank":["creek",STREET.BANK,5.3,18.,"The bank","The very last bit of the path. My feet went out from under me."]
}
const TRAIL := {
	"clearing":["leaf",Vector3.ZERO,4.7,10.,"Under the clover","I was so little. The clover leaves made a roof over my head."],
	"web":["web",STOP,3.4,7.,"The spider’s web","Pip leaves drops of water in the silk."],
	"branch":["log",Vector3(0,2.2,-11.4),4.5,9.,"The high branch","My arms help me balance. It’s easier when I look where I’m going."],
	"crossing":["creek",Vector3(0,2.2,-22.9),5.28,10.,"The vine","There are golden leaves by the water. A good place to jump."],
	"tree":["tree",TREE,4.5,15.,"The Tree of Life","Little lights in the roots, and a great many doors."],
	"hazel":["leaf",HAZEL,2.25,4.8,"Cut hazel","Briar uses hazel for the long pieces. The loose cord is beside it."],
	"loom":["loom",Vector3(11.85,2.2,-33.85),1.83,4.54,"Briar’s frame","Over, under, then back the other way. The coloured hazel is soft enough to bend."],
	"nest":["nest",NEST,2.4,6.35,"The moss nest","A little dormouse sleeps under a flower. Briar works here."],
	"cottage":["cottage",SUNRISE,3.15,8.7,"My guest room","The round window catches the morning light."],
	"pods":["seeds",PODS,1.85,4.8,"The rattling pods","The pods are on my left as I come out of the cottage."],
	"meadow":["meadow",Vector3(29.12,2.2,-34.19),3.,6.4,"Sunrise meadow","The earth here is soft. There’s room for several flowers."]
}
const GLEN_KINDS := {
	"glen_path":"glen","glen_seeds":"seeds","glen_table":"tea","glen_wheel":"wheel",
	"glen_berry":"berry","glen_daisy":"daisy","glen_pool":"pool","glen_still":"pool",
	"glen_frog":"frog","glen_spore":"leaf","glen_mouse":"nest",
	"glen_high_stream":"creek","glen_planks":"bridge","glen_leaves":"root_bridge","glen_farshore":"meadow",
	"glen_dye_press":"ribbons","glen_bilberry":"bilberry","glen_marigold":"marigold","glen_lilac":"lilac",
	"glen_reed_cups":"nursery","glen_reed_west":"landing_home","glen_reed_east":"landing_far",
	"glen_rain_leaf":"catcher","glen_rain_pool":"still_water","glen_rain_flow":"paper_skiff",
	"glen_maple_nook":"maple_pair"
}
const DISCOVERY := {"loom":"A little shelter","house":"A roof","pitch":"A white goal","park":"Trees ahead","log":"A fallen trunk",
	"creek":"A glint of water","tree":"A tree above the leaves","nest":"A red flower",
	"cottage":"A little round window","meadow":"A patch of grass","glen":"A path through clover"}
const IN_SIGHT := 6.55
var opening: Node
var notes: Dictionary
var _pens := {}
var _walk := preload("res://features/hollow/book/route_ink.gd").new()
var _timestamp := .0
var _current_zone := TOWN
var _position := Vector3.INF
var _facing := Vector3.FORWARD
var _changed := false

func setup(host: Node) -> void:
	opening=host
	notes=host.album.notes

func _discover(id: String, level: int) -> void:
	if int(notes.map.get(id,0))<level:
		notes.map[id]=level
		_changed=true

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x-b.x,a.z-b.z).length()

# Calling the map from a menu or loading a page never moves a resident.
# Check the active camera while walking, and filter intervening walls.
func _can_see(world: Vector3, close: bool, distant: bool=false) -> bool:
	var eye: Camera3D=opening.get_viewport().get_camera_3d()
	if not eye or not world.is_finite():
		return false
	var p := world+Vector3.UP*(1.21 if distant else .45)
	if not close and not eye.is_position_in_frustum(p):
		return false
	var origin: Vector3 = opening.runner.global_position+Vector3.UP*.68
	var gap:=origin.distance_to(p)
	if gap<.85:return true
	var ray:=PhysicsRayQueryParameters3D.create(origin,p,1,[opening.runner.get_rid()])
	var hit:=eye.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or p.distance_to(hit.position)<(.92 if distant else .48)

func _visit(id: String, row: Array, frame: Node3D) -> void:
	if int(notes.map.get(id,0))==FAMILIAR:return
	var site: Vector3=row[1]
	var gap:=_flat(_position,site)
	if gap>row[3]:return
	if gap<=row[2] and absf(site.y-_position.y)<3.7:
		_discover(id,FAMILIAR)
		return
	if not notes.map.has(id):
		var p:=frame.to_global(site) if frame else site
		if _can_see(p,false,true):
			_discover(id,DISTANT)

func _town() -> void:
	_current_zone=TOWN
	_position=opening.player_position()
	if opening.phase==&"bank":
		_position=STREET.BANK
		_discover("bank",FAMILIAR)
		return
	if opening.phase in [&"ride",&"shelved"]:
		_position=Vector3.INF
		return
	_discover("home",FAMILIAR)
	if opening.home.window_seen:
		_discover("pitch",DISTANT)
	if opening.phase in [&"arrival",&"wait",&"photo",&"departure",&"dash",&"inside",&"lunch",&"box",&"home_complete"]:
		return
	for id: String in ROAD:
		_visit(id,ROAD[id],null)
	if opening.trail.invited:
		_discover("park",FAMILIAR)
	if opening.trail.dirt:
		_discover("log",FAMILIAR)

func _under(route: Node) -> void:
	_current_zone=HOLLOW
	# Reconstruct only mandatory landmarks from older checkpoints. Optional
	# detours still require the actual visit, including the seed case.
	for id: String in ROAD:
		_discover(id,FAMILIAR)
	_discover("clearing",FAMILIAR)
	_position=Vector3.ZERO
	if not is_instance_valid(route):
		if opening.phase==&"hollow":_discover("web",FAMILIAR)
		elif opening.phase==&"small" and is_instance_valid(opening.meeting):
			_position=opening.player_position()-opening.meeting._seat
		return
	var path = route.traversal
	if not is_instance_valid(path):return
	_position=path.local_feet
	_facing=path.global_basis.inverse()*_facing
	if route.phase==&"map" or route.phase==&"trail" or route.phase==&"tree":
		_discover("web",FAMILIAR)
	if route.phase==&"tree":
		for id in ["branch","crossing","tree"]:_discover(id,FAMILIAR)
	var day=route.day
	if is_instance_valid(day) and day.beat in [&"home",&"dream",&"up",&"morning",&"down"]:
		_discover("nest",FAMILIAR)
		_discover("cottage",FAMILIAR)
	for id: String in TRAIL:
		if id in ["pods","meadow"] and (not day or day.beat!=&"morning"):continue
		if id=="loom" and (not day or day.beat!=&"morning" or not is_instance_valid(day.loom)):continue
		if id=="hazel" and (not day or not is_instance_valid(day.maker) or not day.maker._found_hazel):continue
		_visit(id,TRAIL[id],path)
	if not day or day.beat!=&"morning":return
	if is_instance_valid(day.glen):
		for row: Dictionary in day.glen.pins():
			var id:=String(row.id)
			if FRIENDS.has(id):
				var dist:=_flat(_position,row.point)
				if dist<=IN_SIGHT and _can_see(path.to_global(row.point),dist<1.45):
					_last(id,row.point)
				continue
			_pens[id]=[GLEN_KINDS.get(id,"leaf"),row.point,2.36,5.9,row.title,row.words]
			if id in ["glen_path","glen_daisy","glen_spore","glen_high_stream","glen_planks","glen_leaves","glen_farshore",
					"glen_dye_press","glen_bilberry","glen_marigold","glen_lilac",
					"glen_reed_cups","glen_reed_west","glen_reed_east",
					"glen_rain_leaf","glen_rain_pool","glen_rain_flow","glen_maple_nook"]:
				_discover(id,FAMILIAR)
			else:_visit(id,_pens[id],path)
	if not is_instance_valid(day.rounds) or not is_instance_valid(day.rounds.neighbours):return
	var pip: Node3D=day.rounds.neighbours.pip
	var briar: Node3D=null
	if is_instance_valid(day.maker) and day.maker.hand and day.maker.hand.available():
		briar=day.maker.hand.actor
	if is_instance_valid(briar) and briar.is_visible_in_tree():
		var b: Vector3=path.to_local(briar.global_position)
		if _flat(_position,b)<=IN_SIGHT and _can_see(briar.global_position,_flat(_position,b)<2.35):
			_last("briar",b)
	if not is_instance_valid(pip) or not pip.is_visible_in_tree():return
	var p: Vector3=path.to_local(pip.global_position)
	var d:=_flat(_position,p)
	if d<=IN_SIGHT and _can_see(pip.global_position,d<2.35):
		_last("pip",p)
	if is_instance_valid(briar) and briar.is_visible_in_tree() and briar.global_position.distance_to(pip.global_position)<5.4:
		var ray:=PhysicsRayQueryParameters3D.create(briar.global_position+Vector3.UP*.61,pip.global_position+Vector3.UP*.47,1,[opening.runner.get_rid()])
		if briar.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			_last("briar_pip",p)

func observe() -> void:
	if opening._leaving or opening._read_problem or not is_instance_valid(opening.runner):return
	_changed=false
	_pens=TRAIL.duplicate()
	var eye: Camera3D=opening.get_viewport().get_camera_3d()
	_facing=-eye.global_basis.z if eye else Vector3.FORWARD
	_timestamp = float(opening.trip._clock.world_minutes) if opening.trip._owns_slot() else maxf(.0,opening.elapsed/60.)
	if opening.phase in [&"small",&"meeting",&"hollow"]:
		_under(opening.hollow.route)
	else:_town()
	if opening.phase in [&"departed",&"porch",&"log_climb",&"hollow"]:
		_walk.observe(notes.map,_current_zone,_position)
	if _changed and opening.album._hot<=.0:opening.album._hot=.48


# Neither Briar’s own sighting nor a moving actor is a visible pin. Only a
# conversation can turn her knowledge into a note in Chibi’s hand.
const FRIENDS := {
	"pip":"Pip","briar":"Briar","glen_bee":"The velvet bee","glen_snail":"The postman",
	"glen_cress":"Cress","glen_oak_friend":"Hazel","glen_moth":"The dusk moth","glen_butterfly":"A pair of wings"
}
const NEAR := {
	"clearing":"under the clover","web":"by the web","branch":"on the high branch",
	"crossing":"by the stream","tree":"by the Tree","hazel":"by the cut hazel",
	"loom":"by the weaving frame","nest":"by the moss nest","cottage":"outside the guest room","meadow":"in the meadow",
	"pods":"near the tall pods","glen_path":"on the path east","glen_table":"by the tea table",
	"glen_seeds":"near the seed case","glen_pool":"across the pool","glen_daisy":"at the wild daisy",
	"glen_high_stream":"at Clover Reach","glen_planks":"by the timber bridge",
	"glen_leaves":"by the living bridge","glen_farshore":"on the far bank",
	"glen_reed_cups":"among the flower pots","glen_reed_west":"at the homeward landing",
	"glen_rain_leaf":"under the rain leaf","glen_rain_pool":"by the still pool",
	"glen_maple_nook":"under the two maple leaves",
	"glen_rain_flow":"at the nursery run","glen_reed_east":"by the nursery landing","glen_bilberry":"by the bilberries","glen_dye_press":"near the ribbon press",
	"glen_marigold":"by the marigolds","glen_lilac":"under the lilac",
	"glen_wheel":"beside the little wheel","glen_berry":"at the strawberry rail"
}
const LINKS := {
	"home":["outfit","go","strawberry_box","lunch","window","paper_map","moving_day"],
	"pitch":["butterfly"],"park":["park"],"log":["log"],"web":["dew"],"branch":["climb","branch"],
	"crossing":["vine"],"tree":["return","tree","meet_briar"],"nest":["carry","weave"],"loom":["loom"],
	"meadow":["sow","water","bee_home"],"cottage":["rest","home","room","glen_call","glen_oak_post"],
	"glen_table":["glen_breakfast"],"glen_daisy":["glen_ramble"]
}

func _nearest(point: Vector3, discovered_only := false) -> String:
	var which := ""
	var limit := 8.5
	for id: String in _pens:
		if discovered_only and int(notes.map.get(id,0))<FAMILIAR:continue
		var d := _flat(point,_pens[id][1])
		if d<limit:
			which=id
			limit=d
	return which

func _last(id: String, p: Vector3) -> void:
	if not p.is_finite():return
	var record := {"at":PLACES.coords(p),"where":_nearest(p),"when":_timestamp}
	notes.seen[id]=record
	if id=="pip":notes.seen.erase("told")

func ask_briar() -> String:
	var news: Dictionary=notes.seen.get("briar_pip",{})
	if news.is_empty():
		return "Briar  ·  I haven’t seen her yet. Try the web."
	var mine: Dictionary=notes.seen.get("pip",{})
	if not mine.is_empty() and mine.when>=news.when:
		if notes.seen.has("told") and mine.when==news.when:
			return "Briar  ·  I last saw her %s."%NEAR.get(news.where,"along the path")
		return "Briar  ·  Oh, you saw her more recently than I did."
	notes.seen["pip"]=news.duplicate(true)
	notes.seen["told"]=news.duplicate(true)
	if is_instance_valid(opening):
		opening.album._hot=.32
		notes.tracked="pip_visit"
		opening.thoughts.refresh()
	return "Briar  ·  I saw Pip %s."%NEAR.get(news.where,"along the path")

static func _mark(id: String, title: String, words: String, point: Vector3,
		kind: String, stage: String, zone: String, radius: float, track := "") -> Dictionary:
	return {"id":id,"title":title,"words":words,"point":point,"kind":kind,
		"stage":stage,"zone":zone,"radius":radius,"track":track}

func _link(id: String, todo: Dictionary, tracking: String) -> String:
	var links: Array=LINKS.get(id,[]).duplicate()
	if id.begins_with("glen_"):links.push_front(id)
	if id=="crossing" or id=="nest" or id=="hazel":
		if todo.has("bridge") and not todo.bridge.search and id==_nearest(todo.bridge.point,true):
			links.push_front("bridge")
	if tracking in links:return tracking
	for t in links:
		if todo.has(t):return t
	return ""

func _draw_places(rows: Array, pens: Dictionary, zone: String, todo: Dictionary, tracking: String) -> void:
	for id: String in pens:
		var known:=int(notes.map.get(id,0))
		if known==0:continue
		var item: Array=pens[id]
		var kind: String=item[0]
		var visited := known==FAMILIAR
		var title: String=item[4] if visited else DISCOVERY.get(kind,"Something in the distance")
		var words: String=item[5] if visited else "I’ve only seen it from a little way off."
		if id=="crossing" and "bridge" in notes.memories:
			kind="bridge"
			title="Our hazel bridge"
			words="We’ve made another way across. The vine’s still there, too."
		var task:=_link(id,todo,tracking)
		rows.append(_mark(id,title,words,item[1],kind,"visited" if visited else "outline",zone,
			float(item[3])*.64,task))

func _friends(rows: Array, todo: Dictionary, tracking: String) -> void:
	for id: String in FRIENDS:
		if id=="pip" and tracking!="pip_visit":continue
		var last: Dictionary=notes.seen.get(id,{})
		if last.is_empty():continue
		var source := "Briar saw Pip" if id=="pip" and notes.seen.has("told") else "I saw %s"%FRIENDS[id]
		var words := "%s %s."%[source,NEAR.get(last.where,"along the path")]
		var heard: bool = id=="pip" and notes.seen.has("told") and int(notes.map.get(last.where,0))!=FAMILIAR
		var kind := id if id in ["pip","briar"] else "leaf_hat" if id=="glen_cress" else "friend"
		if id=="glen_cress" and not NEAR.has(last.where):
			words="I saw Cress on the west bank of the stream."
		var task := ""
		if id=="glen_oak_friend":
			kind="squirrel"
			var in_beds := PLACES.point(last.at).x < 55.
			words="I saw Hazel between the flower beds." if in_beds else "I saw Hazel under the maple at Clover Reach."
			if not in_beds and todo.has("glen_oak_lunch"): task="glen_oak_lunch"
			elif todo.has(id) and _flat(todo[id].point,PLACES.point(last.at))<1.5: task=id
		if id=="pip" and todo.has("pip_visit"):task="pip_visit"
		if id=="briar" and todo.has("bridge") and not todo.bridge.search and \
				_flat(todo.bridge.point,PLACES.point(last.at))<1.5:task="bridge"
		var p:=PLACES.point(last.at)
		if heard:
			p.x=roundf(p.x/2.)*2.
			p.z=roundf(p.z/2.)*2.
		rows.append(_mark(id,"Briar’s note" if heard else FRIENDS[id],words,p,kind,
			"rumour" if heard else "last_seen",HOLLOW,2.28 if heard else 1.25,task))

func model(choices: Array, current: Dictionary) -> Dictionary:
	var todo: Dictionary={}
	var tracking:=String(current.get("id",""))
	for thought in choices:
		todo[thought.id]=thought
	var rows: Array=[]
	_draw_places(rows,ROAD,TOWN,todo,tracking)
	_draw_places(rows,_pens,HOLLOW,todo,tracking)
	_walk.draw(notes.map,rows)
	_friends(rows,todo,tracking)
	if current.get("search",false) and current.point.is_finite():
		rows.append(_mark("search_"+tracking,current.title,current.words,current.point,
			"leaf","search",_current_zone,current.radius,tracking))
	return {"zone":_current_zone,"player":_position,"facing":_facing,
		"marks":rows,"tracked":tracking}
