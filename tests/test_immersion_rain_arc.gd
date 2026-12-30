extends "res://tests/sandboxed_test.gd"
## Exercise both inner wings at several render rates. Nothing here owns time
## or creates a resident in the real adventure.
const WING:=preload("res://features/hollow/immersion/shelter/underwing.gd")
const WREN:=preload("res://features/hollow/immersion/wren/wren.gd")
const VISIT:=preload("res://features/hollow/immersion/visitor.gd")
const PERCH:=preload("res://features/hollow/immersion/verge/hedgerow.gd")
const LEAVES:=preload("res://features/hollow/immersion/lantern/lights.gd")
const YEAR:=preload("res://features/hollow/immersion/year.gd")
const CALLS:=preload("res://features/hollow/immersion/chorus.gd")
const LESSON:=preload("res://features/hollow/immersion/family/lesson.gd")
var failures:=0

class Shower extends Node:
	func weather() -> Dictionary:
		return {"cloud":.74,"breeze":.42,"drizzle":.92,"mist":.12,"sky_exposed":true}


func _initialize() -> void:
	call_deferred("_run")


func _check(ok:bool,label:String) -> void:
	if not ok:
		failures+=1
		push_error(label)
	else:
		print("PASS ",label)


func _phrases() -> void:
	var song:=CALLS.new()
	song.reset(26)
	song._hearing=2.
	song._hush=false
	song._answer=1
	song._song_wait=9.
	_check(not song.between_phrases(WING.LENGTH),"Listen for the other bird before moving")
	song._answer=-1
	song._song_wait=3.31
	_check(not song.between_phrases(WING.LENGTH),"No shortened gesture before the next phrase")
	song._song_wait=8.
	_check(song.between_phrases(WING.LENGTH),"Room between two songs")
	var young:=LESSON.new()
	young.wake(26,.73,true,Vector3.UP,Vector3.ZERO)
	young._still=5.9
	_check(not young.branch_free(WING.LENGTH),"The young bird gets the jump")
	young._rest=17.
	young.heard(0)
	_check(not young.branch_free(WING.LENGTH),"An answer from the nest has priority")
	young.hush()
	_check(young.branch_free(WING.LENGTH),"A quiet nest after the youngster returns")
	young.phase=LESSON.Phase.TWIG
	_check(not young.branch_free(WING.LENGTH),"No raised wing over the youngster")


func _length(lights:LEAVES) -> float:
	var top:=lights.clovers[1].drops()[0]
	var centres:=lights.beads[1].centers()
	return top.distance_to(centres[0]) if centres.size()>0 else .0


func _cycle(hz:int,today:int,stop:bool) -> void:
	var shower:=Shower.new()
	var year:=YEAR.new()
	year.read(today)
	var lights:=LEAVES.new()
	root.add_child(lights)
	lights.setup()
	lights.wake(shower,year,8.1,.42)
	var branch:=PERCH.new()
	var pair:Array[VISIT]=[]
	var birds:Array[WREN]=[]
	for i in 2:
		var visitor:=VISIT.new()
		visitor.setup(WING.MARK+branch.perch(i),i)
		visitor.wake(today,8.1)
		visitor._peck_wait=1.92
		pair.append(visitor)
		var bird:=WREN.new()
		root.add_child(bird)
		bird.setup(i)
		birds.append(bird)
	var gesture:=WING.new()
	root.add_child(gesture)
	gesture.setup()
	gesture.wake(today)
	var feet:=WING.MARK+Vector3(.1,.0,-3.46)
	var dt:=1./hz
	var first:=_length(lights)
	var largest:=first
	var launched:=false
	var seen:=false
	var landed:=false
	var nearest:=INF
	var apex:=-INF
	var released:=-INF
	var no_overlap:=true
	for frame in 8*hz:
		var quiet:=stop and seen
		lights.advance(dt,shower,8.1,.42,feet,.0,quiet)
		for i in 2:
			var v:=pair[i]
			v.advance(dt,feet,.0,true,quiet)
			var bird:=birds[i]
			bird.position=v.feet
			bird.rotation.y=v.yaw
			bird.pose(v.elapsed,v.gaze.x,v.gaze.y,v.peck,v.flight,v.flap,v.song,v.blink,v.crouch)
		gesture.advance(dt,lights,feet,.0,quiet,birds,pair,true)
		largest=maxf(largest,_length(lights))
		var bead:=gesture.drop
		if not bead.visible:continue
		no_overlap=no_overlap and gesture.which==today%2 and pair[gesture.which].peck==.0 and not quiet
		seen=true
		if bead.flight<.0:continue
		if not launched:
			launched=true
			released=bead.point.y
		if bead.flight>=bead.SPAN:
			landed=true
			continue
		apex=maxf(bead.point.y,apex)
		for bird in birds:
			for sample in [Vector3(0,.60,.01),Vector3(0,.91,-.27)]:
				nearest=minf(nearest,(bird.transform*sample-WING.MARK).distance_to(bead.point))
	var tag:=" at %d Hz, wing %d"%[hz,today%2]
	_check(no_overlap and seen and gesture.trips==1 and gesture.which==-1 and not gesture.drop.visible,"Cast then fold"+tag)
	if not stop:
		_check(launched and landed and apex>released+.15 and nearest>.43,
				"Arc clears the nearest body centre by %.4f"%nearest+tag)
		_check(first>.01 and largest>1.23*first and absf(_length(lights)-first)<.0001,
				"One droplet gathers and settles, ratio %.3f"%(largest/maxf(.001,first))+tag)
	else:
		_check(not launched and largest<=first+.0001,"No spurious splash if interrupted"+tag)
	for bird in birds:bird.free()
	gesture.free()
	branch.free()
	lights.free()
	shower.free()


func _run() -> void:
	_phrases()
	for hz in [15,30,60]:
		for date in [26,27]:
			_cycle(hz,date,false)
	_cycle(24,26,true)
	await process_frame
	quit(1 if failures else 0)
