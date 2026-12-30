extends RefCounted
## Choose a real thumbprint of soil first, then a cutting. The pot in
## Chibi's hands is always offered first. A cancelled choice costs nothing.
const G := preload("res://features/hollow/glen/garden.gd")
const F := G.FERRY
const B := G.BOOK
const NAMES := ["Left","Middle","Right"]
const SPROUT := preload("res://features/hollow/glen/blooms/river_sprout.gd")
var yard: Node3D
var glen: Node3D
var slot := 1
var sources := []
var choice := 0
var notice := ""
var wait := .0
var time := .0
var turning := .0
var planted := false
var focus := .0
var _preview: SPROUT
var _last := -1
var _model := ""

func setup(host: Node3D) -> void:
	yard = host
	glen = host.glen

func begin() -> void:
	slot = 1
	sources.clear()
	choice = 0
	notice = ""
	wait = .0
	time = .0
	focus = .0
	turning = .0
	planted = false
	_last = -1
	_model = ""
	var d: Dictionary = glen.record.state
	if d.ferry.cups[slot].is_empty():
		for i in F.BEDS:
			if not d.ferry.cups[i].is_empty():
				slot = i
				break
	glen.pen.start("seedling")

func finish() -> void:
	if is_instance_valid(_preview):
		_preview.hide()
	glen.pen.stop()

func _choose(d: Dictionary) -> void:
	sources.clear()
	choice = 0
	var catalog: Array = d.lines.keys()
	catalog.erase(d.selected)
	catalog.reverse()
	catalog.push_front(d.selected)
	if F.carrying(d):
		sources.append("")
	sources.append_array(catalog)
	turning = .18
	_model = ""
	glen.pen.stop()

func turn(direction: int) -> void:
	if not sources.is_empty():
		choice = posmod(choice+direction,sources.size())
		turning = .1
	else:
		touch(posmod(slot+direction,F.BEDS))

func touch(value: int) -> void:
	if value < 0 or value >= F.BEDS or not sources.is_empty() or glen._time < .40:
		return
	slot = value
	yard.dish.ripple(slot)
	turning = .1
	wait = .0
	_last = -1

func press() -> void:
	if turning > .0 or time < .4:
		return
	var d: Dictionary = glen.record.state
	var p: Dictionary = d.ferry.cups[slot]
	var verb := ""
	var arg := ""
	if sources.is_empty():
		if p.is_empty():
			_choose(d)
			return
		if not F.free_arms(d):
			return
		verb = "lift_shoot"
	else:
		arg = sources[choice]
		verb = "return_shoot" if arg == "" else "pinch_shoot"
	if glen._commit(verb,slot,arg):
		var loc: Vector3 = yard.dish.transform*yard.dish.contact_point(slot)
		glen.sound.cue("gather" if verb == "lift_shoot" else "water","bell",4+slot,loc)
		yard.dish.ripple(slot)
		planted = verb != "lift_shoot"
		sources.clear()
		_model = ""
		_last = -1
		if is_instance_valid(_preview):
			_preview.hide()
		glen.pen.start("seedling")
		turning = .44
	notice = glen._brief
	wait = 2.2

func _show_preview(d: Dictionary) -> void:
	if not is_instance_valid(_preview):
		_preview = SPROUT.new()
		yard.dish.add_child(_preview)
		_preview.name = "InMyMind"
		_preview.setup(2)
	var code: String = sources[choice]
	if code == "":
		code = d.ferry.tray.back().code
	if _model != code or not _preview.visible:
		_preview.show()
		_preview.present(B.looks(code,d.last_tag+1,false),1.0,false,G.season(d),true)
		_model = code

func advance(delta: float) -> Dictionary:
	var d: Dictionary = glen.record.state
	var selecting := not sources.is_empty()
	wait = maxf(.0,wait-delta)
	turning = maxf(.0,turning-delta)
	time += delta
	focus = move_toward(focus,1.0 if selecting else .0,delta*2.4)
	var s := smoothstep(.0,1.0,focus)
	if _last != slot:
		for i in F.BEDS:
			var plant: Dictionary = d.ferry.cups[i]
			if not plant.is_empty():
				yard.cups[i].present(B.looks(plant.code,plant.tag,false),G.growth({"age":F.age(plant,d.minute)}),false,G.season(d),i==slot)
		_last = slot
	if selecting:
		_show_preview(d)
		var frame: Transform3D = yard.dish.plant_mount(slot)
		frame.basis *= Basis(Vector3.UP,.26*sin(time*1.26)+.12)
		frame.origin += Vector3.UP*(.012+.011*sin(time*2.6))
		_preview.transform = frame
		_preview.advance(delta,G.hour(d))
	var bed: Vector3 = yard.dish.plant_mount(slot).origin
	var look := Vector3(.0,.085,-.04).lerp(bed+Vector3.UP*.077,s)
	var eye := look+Vector3(.12,1.49,1.74).lerp(Vector3(.46,.59,.97),s)
	return {"eye":yard.dish.transform*eye,"aim":yard.dish.transform*look,"fov":lerpf(43.0,39.0,s)}

func words(delta: float, lens: Camera3D, tabs: Control) -> Dictionary:
	var d: Dictionary = glen.record.state
	var p: Dictionary = d.ferry.cups[slot]
	var action := ""
	var text := ""
	var name := ""
	var index := slot
	var total := F.BEDS
	var tint := Color("8ca359")
	if sources.is_empty():
		var points := []
		for i in F.BEDS:
			points.append(yard.dish.to_global(yard.dish.contact_point(i)+Vector3.UP*.035))
		glen.pen.project(delta,lens,points,slot,{})
		name = NAMES[slot]+"  ·  "
		if p.is_empty():
			name += "Empty"
			action = "Choose a cutting"
			text = "I can set a sprig here and let it drink."
		else:
			name += G.title(d,p.code)
			if F.free_arms(d):
				action = "Lift the pot"
				text = "Ready for the garden." if F.age(p,d.minute) >= G.bloom_age() else "It can keep growing on the way home."
			elif d.ferry.tray.size() >= F.MAX_POTS:
				text = "Two is plenty. I can set one back in an empty spot."
			else:
				text = "I’ll need my hands free to lift that."
	else:
		index = choice
		total = sources.size()
		var code: String = sources[choice]
		if code == "":
			name = G.title(d,d.ferry.tray.back().code)
			action = "Set it back"
			text = "It can stay here as long as it likes."
		else:
			name = G.title(d,code)
			action = "Plant a sprig"
			text = "When it grows up… "+B.detail(code,2)+" and "+B.detail(code,3)+"."
			tint = Color(SPROUT.LIGHT[B.gene(code,3)])
	tabs.update_slip(name,index,total,tint,glen.card._mode,turn)
	return {"label":action,"text":notice if wait > .0 else text}
