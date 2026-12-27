extends "res://tests/sandboxed_test.gd"
## Headless presentation fixture. Use real HUD binding and map controls with
## synthetic stage observations. No simulation commands, save or travel API.
const CHART := preload("res://features/hollow/journal/path_home.gd")
const MAP_VIEW := preload("res://ui/menu/journal/level_map_view.gd")
const SITES := preload("res://features/hollow/meadow/sites.gd")
const POCKETS := preload("res://features/hollow/nursery/pockets.gd")

class Leaf extends RefCounted:
	var phase := &"still"

class LocalHand extends RefCounted:
	var actor := Node3D.new()
	var away := false
	var ready := false
	var testing := false

	func available() -> bool:
		return true

class LocalGarden extends RefCounted:
	var current := true
	var _dirty := false

	func _owns() -> bool:
		return current

class LocalWorkshop extends RefCounted:
	var cut := -1
	var reads := 0

	func _bound() -> bool:
		return true

	func _read() -> Dictionary:
		reads += 1
		# Pods can also stock the satchel without a visit to cut hazel.
		return {"cut":cut,"collected":2}


class Visit extends Node:
	var rounds := {"watching":false,"_spot":&"","_view":0.0,
		"_then":{"spring_shared":false,"gifts":0,"refills":2,"shared":true}}
	var beat := &"home"
	var away := false
	var _solo := true
	var _garden_problem := false
	var route := {"traversal":{"local_feet":Vector3(27,2.2,-42),"bridge_ready":false}}
	var maker := {"bridge":{"walkable":false,"_deck":[1.0,0.0,1.0,0.0],"_lacing":1,"windfall":Leaf.new()}}
	var opening := {}
	var garden := {}
	var notebook := {"_active":true,"pages":preload("res://features/hollow/journal/home_journal.gd").new()}

var chart := CHART.new()
var day := Visit.new()
var hud := TouchControlsHUD.new()
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, why: String) -> void:
	if not ok:
		failed = true
		push_error("CHART " + why)


func _bind() -> void:
	root.add_child(day)
	day.opening = {"adaptive_actor":{"hud":hud}}
	day.notebook.pages.refresh({"beads":[[1.76,0.6552,0.036],[2.21,0.55,0.026]]})
	hud.bind_journal_level_progress(day.notebook.pages)
	var cradle := Node3D.new()
	day.add_child(cradle)
	cradle.position = POCKETS.CRADLE
	var pots: Array[Node3D] = []
	for pos: Vector3 in SITES.PLACES:
		var mound := Node3D.new()
		day.add_child(mound)
		mound.position = pos
		pots.append(mound)
	day.garden = {"sim":LocalGarden.new(),"flowers":{},"_plants":[{},{},{}],"_layout":{"carried_id":0},
		"tending":{"sling":{"cradle":cradle}},"terrain":{"pots":pots,"roof":{"visible":false},
		"reed_bank":{"position":SITES.SHELTER}}}


func _controls() -> void:
	var view := MAP_VIEW.new()
	day.add_child(view)
	for small in [false,true]:
		view.configure(small)
		view.bind_level_map(hud._level_map_geometry,hud._level_map_area_name,hud._level_map_pins,
			hud._level_map_travel,hud._level_map_marker_provider)
		view.set_interaction_active(true)
		var point := CHART.project(day.route.traversal.local_feet)
		_expect(view.get_local_marker_map_position(&"local_player").is_equal_approx(point / CHART.PAGE.size),
			"Portrait drifted from her feet")
		var buttons: Array[Rect2] = []
		for pin: Dictionary in hud._level_map_pins:
			_expect(pin.kind == &"landmark" and view.select_map_waypoint(pin.id)
				and view._travel_button.disabled and not view._travel_button.visible,"Travel exposed")
			var button: Button = view._pin_buttons[pin.id]
			if pin.id in [&"spring",&"hazel"]:
				var intended := Vector3(724,0,64) if pin.id == &"spring" else Vector3(470,0,98)
				_expect(pin.position == intended and view._selected_waypoint_label.text == pin.label
					and button.accessibility_description.begins_with(pin.label),"Wrong place or description")
			_expect(button.focus_mode == Control.FOCUS_ALL,"Unreachable pin")
			for other in buttons:
				_expect(not other.intersects(button.get_rect()),"Overlapping targets: " + str(pin.id))
			buttons.append(button.get_rect())
		view.set_interaction_active(false)
	view.free()


func _briar_labels(nest: String, crossing: String) -> void:
	chart.refresh()
	var nests := []
	var crossings := []
	for pin: Dictionary in hud._level_map_pins:
		if pin.id == &"nest":
			nests.append(pin.label)
		elif pin.id == &"crossing":
			crossings.append(pin.label)
		else:
			_expect(not str(pin.label).contains("Briar"),"Unexpected Briar pin " + str(pin))
	_expect(nests == [nest] and crossings == [crossing],
		"Expected %s / %s, got %s / %s" % [nest,crossing,nests,crossings])


func _exercise() -> void:
	chart.open(day)
	_expect(hud._level_map_geometry == null,"Cottage revealed before waking")
	day.beat = &"morning"
	day._solo = false
	chart.open(day)
	_expect(chart.geometry == null,"Practice inherited a chart")
	day._solo = true
	chart.open(day)
	var initial := chart.geometry
	if initial == null or initial.mesh == null or initial.mesh.get_surface_count() == 0:
		_expect(false,"No illustrated page")
		return
	_expect(initial.landmarks.size() == 5 and not hud._level_map_travel.is_valid()
		and chart.facts.beads.size() == 2 and not chart.facts.bridge and not chart.facts.meadow,
		"Unseen discoveries or missing keepsake")
	_controls()
	var trail: Dictionary = day.route.traversal
	var old: Vector3 = chart.marker().position
	trail.local_feet = Vector3(0,2.2,-22.88)
	for step in 45:
		chart.refresh()
	_expect(chart.geometry == initial and chart.marker().position != old,"Movement must not redraw the page")
	var g: Dictionary = day.garden
	trail.local_feet = POCKETS.CRADLE
	g.flowers[2] = true
	g._plants[2] = {"id":81,"stage":2,"petal":1}
	g.terrain.roof.visible = true
	g.sim._dirty = true
	chart.refresh()
	_expect(chart.geometry == initial,"Uncommitted state")
	g.sim._dirty = false
	chart.refresh()
	_expect(chart.facts.blooms[2] == 3 and chart.facts.petals[2] == 1
		and chart.facts.nursery and chart.facts.reed == CHART.project(SITES.SHELTER),"Bed or house missing")
	_controls()
	g._layout.carried_id = 81
	chart.refresh()
	_expect(chart.facts.carrying and chart.facts.blooms[2] == 0,"Duplicated the carried flower")
	g._layout.carried_id = 0
	g.terrain.pots[2].position = POCKETS.CRADLE
	g.tending.sling.cradle.position = SITES.PLACES[2]
	g.terrain.reed_bank.position = POCKETS.EAST_REEDS
	chart.refresh()
	_expect(not chart.facts.carrying and chart.facts.blooms[2] == 3
		and chart.facts.pots[2] == CHART.project(POCKETS.CRADLE)
		and chart.facts.cradle == CHART.project(SITES.PLACES[2])
		and chart.facts.reed == CHART.project(POCKETS.EAST_REEDS),"Incorrect home after move")
	_controls()
	# An actor in plain view is not an introduction. Check both ends of the path.
	var hand := LocalHand.new()
	day.add_child(hand.actor)
	day.maker["hand"] = hand
	var book = day.notebook.pages
	# Pip once stood beside Chibi at council. That is not meeting Briar.
	var before := {"gestures":{"stood_beside":true},"beads":[[1.76,0.6552,0.036],[2.21,0.55,0.026]]}
	book.refresh(before)
	_briar_labels("Moss nest","The vine")
	hand.away = true
	hand.ready = true
	_briar_labels("Moss nest","The vine")
	before["seams"] = 2
	book.refresh(before)
	_expect(int(book._fields.seams) == 0,"A map name cannot unlock the binding")
	_briar_labels("Moss nest","Briar · The vine")
	hand.ready = false
	_briar_labels("Moss nest","The vine")
	hand.away = false
	_briar_labels("Briar · Moss nest","The vine")
	var moved := chart.geometry
	day.maker.bridge.walkable = true
	chart.refresh()
	_expect(chart.geometry == moved,"Unwalkable deck disclosed")
	trail.bridge_ready = true
	hud.menu_open = true
	chart.refresh()
	_expect(chart.geometry == moved,"Menu rebuilt during pause")
	hud.menu_open = false
	chart.refresh()
	var paid: Array[int] = [1,0,1,0]
	_expect(chart.facts.bridge and chart.facts.deck == paid and chart.facts.lacing == 1
		and not chart.facts.caught,"Wrong deck or early leaf")
	day.maker.bridge.windfall.phase = &"caught"
	chart.refresh()
	_expect(chart.facts.caught,"Missing tucked leaf")
	# A recorded lesson alone also identifies her. Never leave her previous label behind.
	before.erase("seams")
	book.refresh(before)
	book._fields["briar_plan"] = true
	hand.away = true
	hand.testing = true
	_briar_labels("Moss nest","Briar · Woven bridge")
	hand.actor.hide()
	_briar_labels("Moss nest","Woven bridge")
	hand.actor.show()
	hand.testing = false
	hand.away = false
	_briar_labels("Briar · Moss nest","Woven bridge")
	_controls()
	g.sim.current = false
	_expect(chart.marker().is_empty(),"Another owner saw the marker")
	chart.refresh()
	_expect(hud._level_map_geometry == null and hud._level_map_pins.is_empty()
		and not hud._level_map_marker_provider.is_valid() and chart.facts.is_empty(),"Owner change kept the chart")
	g.sim.current = true
	chart.open(day)
	_expect(chart.geometry != null and chart.facts.nursery,"Returning to the changed beds")
	chart.reset()
	_expect(hud._level_map_geometry == null and hud.journal_level_progress_provider == day.notebook.pages,
		"Replay did not isolate the map from the diary")


func _stop_label(id: StringName) -> String:
	for pin: Dictionary in hud._level_map_pins:
		if pin.id == id:
			return pin.label
	return ""


func _earned_stops() -> void:
	var school := LocalWorkshop.new()
	var book = day.notebook.pages
	var morning := {"stage":"morning","seams":2}
	book.refresh(morning)
	day.maker.workshop = school
	day.maker.bridge.walkable = false
	day.maker.bridge._supplied = false
	day.maker._found_hazel = false
	day.maker.phase = &""
	day.route.traversal.bridge_ready = false
	var visit: Dictionary = day.rounds
	chart.open(day)
	_expect(_stop_label(&"hazel").is_empty() and _stop_label(&"spring").is_empty(),
		"Autonomous refills, stock or an introduction disclosed a stop")
	var same := chart.geometry
	visit.watching = true
	visit._spot = &"tea"
	visit._view = 1.0
	chart.refresh()
	visit._spot = &"spring"
	visit._view = 0.2
	chart.refresh()
	_expect(chart.geometry == same and school.reads == 1,"Short or unrelated look made a discovery")
	visit._view = 0.48
	chart.refresh()
	visit.watching = false
	chart.refresh()
	_expect(_stop_label(&"spring") == "Spring · The little pool" and not chart.facts.refilled,
		"A look should last the visit, without claiming a refill")
	day.maker._found_hazel = true
	chart.refresh()
	_expect(_stop_label(&"hazel") == "Cut hazel · By the path" and not book._fields.has("briar_plan"),
		"Seeing wood is not a lesson")
	chart.reset()
	day.maker._found_hazel = false
	chart.open(day)
	_expect(_stop_label(&"hazel").is_empty() and _stop_label(&"spring").is_empty(),
		"A look without an existing receipt crossed a reset")
	book.refresh(morning,true)
	chart.refresh()
	_expect(chart.facts.hazel and not chart.facts.supplied,"Briar's directions never reached the page")
	day.maker.phase = &"carry"
	chart.refresh()
	_expect(_stop_label(&"hazel") == "Hazel · Where it lay","A spare load appeared in transit")
	day.maker.phase = &""
	chart.refresh()
	_expect(_stop_label(&"hazel") == "Cut hazel · By the path","Returned wood still missing")
	day.maker.bridge._supplied = true
	chart.refresh()
	_expect(chart.facts.supplied and _stop_label(&"hazel") == "Hazel · Where it lay",
		"Supplied wood described as available")
	chart.reset()
	day.maker.bridge._supplied = false
	book.refresh(morning)
	school.cut = 0
	visit._then.spring_shared = true
	visit._then.gifts = 1
	var care: Dictionary = visit._then.duplicate(true)
	day.garden.sim._dirty = true
	chart.open(day)
	_expect(chart.geometry == null,"Dirty receipts made a map")
	day.garden.sim._dirty = false
	chart.refresh()
	_expect(_stop_label(&"spring") == "Spring · I shared water" and chart.facts.hazel
		and not book._fields.has("briar_plan"),"A prior cut or refill was lost")
	var reads := school.reads
	_cradle_targets()
	_expect(visit._then == care and school.cut == 0 and school.reads == reads,
		"Drawing the map changed a receipt or repeatedly read the workshop")


func _cradle_targets() -> void:
	# Put the empty sling at every possible patch. For each arrangement
	# pick up each of its three roots in turn, then put all three down.
	var g: Dictionary = day.garden
	for vacant in 4:
		g.tending.sling.cradle.position = POCKETS.bed_position(vacant)
		for i in 3:
			g.terrain.pots[i].position = POCKETS.bed_position((vacant+1+i)%4)
			g.flowers[i] = true
			g._plants[i] = {"id":81+i,"stage":2,"petal":i}
		for held in [0,1,2,-1]:
			g._layout.carried_id = 81+held if held >= 0 else 0
			chart.refresh()
			_expect(chart.facts.hazel and chart.facts.spring and chart.facts.nursery,
				"Lost a landmark with vacant patch %d" % vacant)
			for i in 3:
				_expect(chart.facts.blooms[i] == (0 if i == held else 3),"Wrong flower while carrying")
			_controls()


func _run() -> void:
	_bind()
	_exercise()
	_earned_stops()
	chart.reset()
	hud.free()
	day.free()
	print("HOLLOW_CHART ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
