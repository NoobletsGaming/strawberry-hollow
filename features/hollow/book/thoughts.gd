extends RefCounted
## A thought describes a present opportunity. A memory is made only by
## something the child really did or saw. Neither reading the book nor a
## compass tick issues a command to the simulation.
const WEAVING := preload("res://features/hollow/workshop/keepsake.gd")
const NOOK := preload("res://features/hollow/moss/nook.gd")
const PLOT := preload("res://features/hollow/meadow/sites.gd")
const LACE := preload("res://features/hollow/silk/lace.gd")
const COTTAGE := Vector3(27.0,2.2,-40.05)
const PILLOW := Vector3(26.61,2.2,-42.4)
const TREE := Vector3(0.,2.2,-31.04)
const BOX := Vector3(1.65,3.1,-1.68)
const DOOR := Vector3(3.,.12,-1.)
const MEMORIES := {
	"moving_day":["Moving day","At first there was only a key and a lot of boxes. Then, just for the picture, we all fitted in the garden."],
	"window":["From my window","I can see the trees from my bed. I wonder which of them can see me."],
	"strawberry_box":["The last box","I found a little bit of my old room in the bottom of a box."],
	"lunch_map":["Mum’s map","Mum drew our house beside a little clock. The hands pointed to four."],
	"ready":["Ready to go","Trainers, scarf and goggles. It felt good to have something to get ready for."],
	"goal":["Right into the net","The ball went in! The whole net gave a little shiver."],
	"butterfly":["A very bold visitor","A butterfly came so close I hardly dared breathe."],
	"log":["Over the log","A whole path was tucked away behind that fallen tree. I nearly walked past it."],
	"clover":["Under a leaf","The clover had turned into a forest. Or perhaps I’d just got a lot smaller."],
	"pip":["Two under the clover","She sat beside me until I was ready. We didn’t have to say anything."],
	"web":["Dew on a thread","A drop held on to the silk and shook like a tiny bell. The little spider came to see."],
	"paper":["My first friend","Pip turned the map first one way and then the other. She still came with me."],
	"crossing":["The other bank","For a moment I could see the whole stream under my shoes."],
	"tree":["The Tree of Life","There’s a light in the roots. When I got closer I could see people moving behind the glass."],
	"my_weaving":["My weaving","I know how to bring the shuttle back without pulling the edges in."],
	"nest":["A roof for a dormouse","Two loops and a tuck. We’d barely finished before our little guest was asleep."],
	"home":["A room of my own","A round window and a bed just my size. The room smells a little like the woods."],
	"goodnight":["Goodnight, Pip","Pip came to say goodnight. After she left, I kept the book open a little longer."],
	"breakfast":["A place beside Pip","There was room for me at breakfast, right beside Pip."],
	"seeds":["A rattle in the grass","I turned a dry pod in my hand and heard something move inside."],
	"sow":["My first flower bed","I pressed a seed into the soil and smoothed the earth over it. Hard to tell where it was, afterwards."],
	"bee_home":["A house of reeds","I tucked the hollow stems up together. A little roof for somebody very small."],
	"bloom":["It opened!","Yesterday I could have held the whole thing between two fingers. Today I could sit under it."],
	"bridge_lesson":["Briar’s lesson","Briar showed me how to bend the hazel and where to tie it. My fingers remember."],
	"bridge":["A way across","All four panels and both loops. We can cross without getting a single toe wet."],
	"glen":["Bumblecup Glen","Beyond the path I found a pocket of sunlight. Everything there seemed to be humming."],
	"glen_daisy":["A ticklish leaf","The daisy shook herself awake. I should have stood a little further back!"],
	"glen_cross":["A flower of my own","I carried pollen between two different flowers. Now I have a seed that belongs to both."],
	"glen_pool":["The turning wheel","The old wheel is moving again. I followed the water to the other side."],
	"pip_visit":["On her rounds","I caught up with Pip. She has places to go even when I’m still in bed."],
}
var opening: Node
var list: Array = []
var current := {}
var field := preload("res://features/hollow/book/field_book.gd").new()
var _notes: Dictionary
var _updated := false
var _until := 0.0
var _old_phase := &""
var _dressing := false
var _active := false

func setup(s: Node) -> void:
	opening = s
	_notes = s.album.notes
	field.setup(s)
	refresh()

func advance(dt: float) -> void:
	_until -= dt
	if _until<=0. or opening.phase!=_old_phase or (opening.phase==&"home_complete" and _dressing!=opening.gear.preparing):
		refresh()

func refresh() -> void:
	_until = .14
	_old_phase = opening.phase
	_dressing = _old_phase == &"home_complete" and opening.gear.preparing
	list.clear()
	current = {}
	_active = false
	_updated = false
	if opening._leaving or opening._read_problem or not is_instance_valid(opening.runner):
		return
	if not opening.get_tree().paused:
		field.observe()
	if opening.phase==&"hollow":
		_below()
	else:
		_above()
	if list.is_empty():
		return
	if not list.any(func(row): return row.main):
		list[0].main = true
	# An active delivery takes precedence while both hands are occupied.
	# The player’s chosen thought returns when the bundle is set down.
	var chosen := -1
	var primary := 0
	var delivery := -1
	for i in list.size():
		if list[i].id==_notes.tracked:
			chosen=i
		if list[i].main:
			primary=i
		if list[i].urgent:
			delivery=i
	if chosen<0:
		_notes.tracked = ""
	current = list[delivery if delivery>=0 else chosen if chosen>=0 else primary]
	current.tracked = true
	if _updated:
		opening.album._hot = .5

func track(id: StringName) -> void:
	for task in list:
		if task.id==String(id):
			_notes.tracked = "" if task.main else String(id)
			opening.album._hot = .25
			refresh()
			return

func model() -> Dictionary:
	var day := 1
	if opening.trip._owns_slot():
		day = int(opening.trip._clock.day)+1
	# The garden owns the keepsake and date. Store only its place among
	# Chibi’s memories here, so a renamed packet keeps its drawing and day.
	var draw_pressing := Callable()
	var artwork := {}
	var path = opening.hollow.route
	if is_instance_valid(path) and is_instance_valid(path.day) and is_instance_valid(path.day.glen):
		draw_pressing=path.day.glen.draw_keepsake
		for gift in path.day.glen.keepsakes():
			artwork[gift.id]=gift
	if is_instance_valid(path) and is_instance_valid(path.day) and is_instance_valid(path.day.loom):
		var page := WEAVING.page(path.day.loom.bench.record())
		if not page.is_empty():
			artwork[page.id] = page
	var entries := []
	for id in _notes.memories:
		if artwork.has(id):
			entries.push_front(artwork[id])
		elif MEMORIES.has(id) and (id!="glen_cross" or not artwork.has("glen_kept_flower")):
			entries.push_front({"id":id,"title":MEMORIES[id][0],"words":MEMORIES[id][1]})
	return {"thoughts":list,"memories":entries,"photo":opening.photo_frame,
		"day":day,"draw_pressing":draw_pressing}

func _remember(id: String) -> void:
	if not _notes.memories.has(id) and MEMORIES.has(id):
		_notes.memories.append(id)
		_updated = true

func _offer(id: String,title: String,words: String,point := Vector3.INF,
		radius := 1.12, checklist: Array = [], search := false,urgent := false) -> void:
	list.append({"id":id,"title":title,"words":words,"point":point,"radius":radius,
		"tracked":false,"main":list.is_empty(),"checklist":checklist,"search":search,"urgent":urgent})

func _above() -> void:
	var s = opening
	var feet: Vector3 = s.player_position()
	if s.shutter_count>0 and s.phase!=&"ride":
		_remember("moving_day")
	if s.home.window_seen: _remember("window")
	if s.home.revealed: _remember("strawberry_box")
	if s.phase in [&"home_complete",&"porch",&"departed",&"log_climb",&"bank",&"small",&"meeting"]:
		_remember("lunch_map")
	if s.gear.ready_to_leave(): _remember("ready")
	if s.trail.kickabout.goals>0: _remember("goal")
	if s.trail.invited: _remember("butterfly")
	if s.trail.dirt: _remember("log")
	if s.phase in [&"small",&"meeting"]: _remember("clover")
	_active = s.phase in [&"wait",&"inside",&"home_complete",&"porch",&"departed",&"small"]
	match s.phase:
		&"ride",&"arrival":
			_offer("new_home","Our new house","Mum says we’re almost there. I wonder which window will be mine.")
		&"wait":
			if s.photo_ready:
				_offer("moving_day","One family picture","Mum and Dad are waiting in the flowers by the porch. I can choose how we pose.",s.PHOTO_MARK,2.15)
			else:
				_offer("moving_day","By the cherry tree","The movers are busy. I can explore, or ask Mum when we can go in.",s.PHOTO_MARK,2.15)
		&"photo",&"departure",&"dash":
			_offer("inside","A new front door","Which room is mine? I hope I can see the trees.")
		&"inside",&"box":
			if s.home.return_called:
				_offer("lunch","Lunch is ready","Down the stairs and into the kitchen. My place is at the table.",Vector3(3.56,.12,-4.23))
			else:
				_offer("strawberry_box","My strawberry box","I’ll go upstairs and look for the box by my bed.",BOX)
			_window(s)
		&"lunch":
			_offer("paper_map","A map on the table","What’s that place Mum is showing me?")
		&"home_complete":
			if _dressing:
				_active = false
				return
			if not s.gear.ready_to_leave():
				_offer("outfit","Get ready upstairs","I left my things beside the strawberry box. I can get ready there.",BOX,1.25,[
					_item("Trainers",s.gear.has_item(&"trainers")),_item("Scarf",s.gear.has_item(&"scarf")),
					_item("Goggles",s.gear.goggles_worn)])
				if not s.map_taken:
					_offer("paper_map","Mum’s map","I’d better take the folded map from the front door.",DOOR)
			elif not s.map_taken:
				_offer("paper_map","Mum’s map","Mum left the map by the front door. I’ll take it with me.",DOOR)
			else:
				_offer("go","Out to the park","Through the front door and down the path by the playing field.",DOOR)
			_window(s)
		&"porch",&"departed",&"log_climb":
			if feet.z<0.5 and feet.x<12.:
				_offer("go","Back to the park","I can get back out through the front door.",DOOR)
			elif not s.trail.invited and feet.x < 69.:
				_offer("butterfly","Past the playing field","There’s a flash of colour by the fence. I’ll follow the path past the goal.",s.trail.INVITE,3.)
			elif not s.trail.dirt and feet.x>108.:
				_offer("log","Over the fallen tree","I can climb where the bark dips low. The flowers grow right up to it.",s.trail.SADDLE-s.trail.LOG_FORWARD*1.15,1.15)
			else:
				_offer("park","Follow the butterfly","I’ll keep to the trail. If I lose sight of the butterfly, I can look for the pink flowers.",s.trail._route_perch(feet),.45)
		&"bank",&"small":
			var p: Vector3 = s.trail.mini_to_cm(feet)
			var x := 55 if p.x<49. else 115 if p.x<109. else 196
			_offer("clover","A sound in the clover","I heard a soft plip under the leaves. I can follow the little path and listen.",s.trail.mini_point(x,20 if x==55 else 45,0),1.3)
		&"meeting":
			_offer("pip","Someone is here","I think she heard me.")

func _window(s: Node) -> void:
	if not s.home.window_seen:
		_offer("window","A look outside","What can I see from the bedroom window?",Vector3(4.17,3.1,-2.26))

static func _item(label: String, done: bool) -> String:
	return label + ("  1/1" if done else "  0/1")

func _below() -> void:
	var h = opening.hollow
	var r = h.route
	_remember("pip")
	if h.returned_with>0 or (is_instance_valid(h.web) and h.web.count>0):
		_remember("web")
	if not is_instance_valid(r):
		_offer("dew","Little drops of water","Pip is tending a spider’s web. I could try, or I could just watch.")
		return
	if r.phase==&"map":
		_offer("paper","The little house","Maybe Pip knows how to get back to the house Mum drew.")
		return
	_remember("paper")
	var path = r.traversal
	var feet: Vector3 = path.local_feet
	var d := -feet.z
	_active = true
	if r.phase==&"trail":
		if d<7.1 and not path.has_climbed:
			_offer("climb","Up the bank","Pip is waiting on the ledge. I’ll run up to it and jump.",Vector3(0.,2.2,-7.95),.8)
		elif d<14.9:
			_offer("branch","Along the branch","The broad branch leads to the golden leaves. One foot in front of the other.",Vector3(0.,2.2,-16.15),.8)
		elif d<26.75:
			_offer("vine","Over the stream","Jump from the golden leaves. Once I’m swinging, I can jump again on the way up.",Vector3(0.,2.2,-18.15 if d<18.2 else -27.72),.45)
		else:
			_remember("crossing")
			_offer("tree","A light in the roots","Pip’s waiting for me under the big Tree.",TREE)
		return
	var w = r.moss
	var c = r.council
	if path.has_swung or opening.trip._snapshot.get("gestures",{}).get("swung",false):
		_remember("crossing")
	_remember("tree")
	if w.beat==&"idle":
		_active = c.beat==&"wait"
		_offer("meet_briar","A word with Briar","When I’m ready, I can find Briar beside the roots.",path.to_local(c.company.builder.global_position))
	elif not w.completed:
		_active = w.beat in w.FREE
		var tasks := [_item("Forked twig",w.gathered>=1),_item("Loose moss",w.gathered>=2)]
		match w.beat:
			&"escort",&"twig",&"pluck":
				_offer("twig","A forked twig","Briar needs a little forked twig. I’ll look just past the roots.",NOOK.STICK,1.95,tasks,true)
			&"moss",&"lift":
				_offer("moss","A little soft moss","The loose moss is further along the path. I’ll leave the roots alone.",NOOK.MOSS,2.,tasks,true)
			&"weave",&"tie":
				_offer("weave","Two loops and a tuck","I can tie the roof or let Briar finish it.",NOOK.BED,1.55,["Loops  %d/2" % w.seams])
			_:
				_offer("carry","A bed by the red flower","I’ll meet Briar beside the little bed and spread the moss out.",NOOK.BED,1.6,tasks)
	else:
		_remember("nest")
		var day = r.day
		if day.beat==&"morning":
			_remember("home")
			_remember("goodnight")
			_morning(day,feet)
		elif day.beat in [&"home",&"down",&"dream",&"up"]:
			_active = day.beat==&"home"
			_remember("home")
			_offer("home","Time to turn in","When I’m ready I can sit at the edge of the bed and sleep until morning.",PILLOW)
		elif c.return_phase==&"done":
			_offer("room","Follow Nell home","Past the moss nest, around the bend and up to the round window.",COTTAGE)
		else:
			_active = c.return_phase in [&"leave",&"gather_wait"]
			_offer("return","Back to the Tree","Pip will want to know how the dormouse is doing. I can find her at the Tree.",TREE,2.)


# An unfinished errand at home remains in the journal on an outing.
# Within each stretch, keep the order the resident offered. Moving a few
# steps must not reverse the compass. Explicit tracking still wins in refresh.
func _local_walk(glen:Node, feet:Vector3, choices:Array) -> void:
	if feet.x < 32.2:
		return
	var hollow := feet.x >= 101.2
	var reach := feet.x >= 65.1
	var bank := feet.x >= 56.3
	for note: Dictionary in choices:
		if note.id in ["glen_call","glen_breakfast","glen_ramble"] or not note.point.is_finite():
			continue
		var x:float = note.point.x
		var nearby := (x>=101.2 if hollow else x>=65.1 and x<101.2 if reach
			else x>=55.5 and x<65.1 if bank else x>31.1 and x<56.3)
		if nearby:
			_offer(note.id,note.title,note.words,note.point,note.radius,[],false,note.urgent)
			return
	if hollow:
		# All the little voyages can be finished. Keep the pause by
		# the water local unless a player has already chosen an errand.
		for pin:Dictionary in glen.pins():
			if pin.id=="glen_rain_pool":
				_offer(pin.id,"The still pool","If I stand very still, I can see where the last ripple goes.",pin.point,pin.radius)
				return
	if not reach or hollow:
		return
	# Once both bridges are finished the banks can still be enjoyed. Only
	# reuse a destination that the garden has actually recorded as visited.
	var preferred := "glen_farshore" if feet.x >= 83. else "glen_leaves"
	for pin:Dictionary in glen.pins():
		if pin.id == preferred:
			var words := "I wonder if the water sounds different from this side." if preferred=="glen_farshore" else "I could take a closer look at the flower we grew across the stream."
			_offer(pin.id,"A moment by the water",words,pin.point,pin.radius)
			return

func _morning(day: Node, feet: Vector3) -> void:
	var g = day.garden
	if not is_instance_valid(g) or day._garden_problem or g._condition.is_empty():
		_offer("room","In the guest room","There’s a place to sit by the window while the garden wakes up.",PILLOW)
		return
	var action = day.maker
	var patch: Dictionary = g._condition
	var eastern: Array = []
	var planted := -1
	var thirsty := -1
	var empty := -1
	for index in g._plants.size():
		var flower: Dictionary = g._plants[index]
		if flower.is_empty():
			if empty<0:
				empty=index
			continue
		planted=index
		if thirsty<0 and flower.thirsty and not flower.watering:
			thirsty=index
		if flower.stage>=2 and feet.distance_to(g._position(index))<3.6:
			_remember("bloom")
	if patch.seeds>0 or patch.material>0 or patch.built or planted>=0:
		_remember("seeds")
	if planted>=0:
		_remember("sow")
	if patch.built:
		_remember("bee_home")
	if is_instance_valid(day.glen):
		var d: Dictionary = day.glen.record.state
		if d.seen: _remember("glen")
		if d.tickled>=0: _remember("glen_daisy")
		if d.outing.meal>=0: _remember("breakfast")
		if not d.memories.is_empty() or (d.has("river") and d.river.arrived>=0):
			for gift in day.glen.keepsakes():
				if gift.id not in _notes.memories:
					_notes.memories.append(gift.id)
					_updated=true
		if d.restoration==3: _remember("glen_pool")
		eastern = day.glen.thoughts()
		_local_walk(day.glen,feet,eastern)
		for event in eastern:
			if event.id in ["glen_call","glen_breakfast","glen_ramble"] or (event.id=="glen_oak_post" and feet.x<32.2):
				_offer(event.id,event.title,event.words,event.point,event.radius,[],false,event.urgent)
	if planted<0 and patch.seeds<1 and patch.ready:
		_offer("seeds","Where are the seeds?","I hear something rattling. Outside the cottage, I’ll look among the tall pods on the left.",PLOT.GATHER,1.7,[],true)
	if patch.seeds>0 and empty>=0:
		_offer("sow","Plant a little garden","The soft earth is on the right as I come out. I can choose a seed or plant the one in my hand.",g._position(empty),1.24,["Seeds in my pocket  %d" % patch.seeds])
	if thirsty>=0:
		_offer("water","A drink for my flower","I can water the dry soil. Sometimes Pip gets here first.",g._position(thirsty))
	if is_instance_valid(day.glen):
		for t in eastern:
			if t.id in ["glen_call","glen_breakfast","glen_ramble"] or (t.id=="glen_oak_post" and feet.x<32.2) or not list.is_empty() and list[0].id == t.id:
				continue
			_offer(t.id,t.title,t.words,t.point,t.radius,[],false,t.urgent)
	if is_instance_valid(day.rounds) and is_instance_valid(day.rounds.neighbours):
		var pip: Node3D = day.rounds.neighbours.pip
		if is_instance_valid(pip) and pip.is_visible_in_tree():
			var at: Vector3 = day.route.traversal.to_local(pip.global_position)
			var gap := Vector2(at.x-feet.x,at.z-feet.z).length()
			if gap<1.5 and _notes.tracked=="pip_visit":
				_remember("pip_visit")
			elif gap>=1.5 or not _notes.memories.has("pip_visit"):
				_offer("pip_visit","Find Pip","She’ll be busy with the flowers and the web. Perhaps I can catch up with her.",at,1.46)
	if is_instance_valid(action) and is_instance_valid(action.workshop):
		_bridge(day,action,action.workshop.state())
	if not patch.built:
		if patch.material>0:
			_offer("bee_home","A little house of reeds","The stump by the flower beds has room for my bundle.",g._position(g.STUMP),1.2,["Reed bundle  1/1"])
		elif planted>=0 and patch.ready:
			_offer("reeds","A bundle of reeds","I’ll gather the ripe pods by the path. The hollow reeds might make a good nest.",PLOT.GATHER,1.85,[],true)
	if is_instance_valid(day.loom) and day._solo:
		var panels: Dictionary = day.loom.bench.record()
		if panels.stool >= 0 or panels.rack >= 0:
			_remember("my_weaving")
		elif int(_notes.map.get("loom",0)) >= 2:
			_offer("loom","Briar’s frame","Briar left some coloured strips under the bells. I could try a little weaving of my own.",day.loom.HERE,.7)
	if day._clock.time_of_day>=18. or day._clock.time_of_day<6. or list.is_empty():
		_offer("rest","My bed by the window","I can sleep till morning, or stay out a bit longer.",PILLOW)
	_active = not ((is_instance_valid(day.loom) and day.loom.active()) or g.watching or g.hands.active or g.tending.phase!=&"" or day.reply.visible \
		or (is_instance_valid(day.glen) and day.glen.busy()) \
		or (is_instance_valid(day.window_view) and day.window_view.active) \
		or (is_instance_valid(day.desk) and day.desk.phase!=&"") \
		or (is_instance_valid(day.rounds) and (day.rounds.watching or day.rounds.active)) \
		or (is_instance_valid(action) and action.phase not in [&"",&"carry"]))

func _bridge(day: Node,work: Node,state: Dictionary) -> void:
	if state.is_empty():
		return
	if not state.learned:
		if work.hand.available() and is_instance_valid(work.hand.actor):
			var briar: Vector3 = day.route.traversal.to_local(work.hand.actor.global_position)
			_offer("bridge","Briar’s idea","Briar might know a way across the stream. I’ll ask by the moss nest.",briar,1.35)
		return
	_remember("bridge_lesson")
	if state.complete:
		_remember("bridge")
		return
	if state.delegated:
		_offer("bridge","Briar’s at the stream","I can see how the bridge is coming along or leave Briar to it.",work.BANK,1.2)
	elif state.supplied:
		var title: String = "Tie the loops" if state.placed>=4 else "Lay the bridge panels"
		_offer("bridge",title,"Follow the gold loops along the bank. I can ask Briar to help.",work._next_anchor(state),.99,["Panels  %d/4"%state.placed,"Loops  %d/2"%state.knots])
	elif work.phase in [&"carry",&"lift",&"set"]:
		_offer("bridge","Back to the stream","I’ll set the hazel down at the two gold rings beside the vine.",work.BANK,.98,["Hazel bundle  1/1"],false,true)
	else:
		var need := maxi(0,2-int(state.cord))
		var words := "There’s a loose end in the cut hazel between the Tree and the moss nest. A fresh strand will grow back."
		if need==0:
			words = "I can plan the bridge at the cut hazel. Two cords are enough for the plain weave."
		_offer("bridge","Hazel for the bridge",words,work.HEAP,2.55,
			["Cords  %d/2"%mini(2,state.cord),"Hazel bundle  0/1"],true)
