extends "res://tests/sandboxed_test.gd"
## The acorn reflects a completed piece on display in this adventure. It
## never comes from a gift, a technique, an unfinished piece or a timer.
const FROST := preload("res://features/hollow/immersion/winter/winter.gd")
const VISIT := preload("res://features/hollow/immersion/visitor.gd")
const WRAP := preload("res://features/hollow/workshop/woven.gd")
const YEAR := preload("res://features/hollow/immersion/year.gd")
const NIGHT := preload("res://features/hollow/immersion/lantern/lights.gd")
const CALLS := preload("res://features/hollow/immersion/chorus.gd")
const BIRD := preload("res://features/hollow/immersion/wren/wren.gd")
const SEAT := FROST.MARK+Vector3(1.04,.68,.04878)
const SPOT := Vector3(19.67,2.201,-31.34)
const HOUR := 17.3
var failures := 0
var checks := 0
var story := FROST.new()
var bank := Node3D.new()
var year := YEAR.new()
var night := NIGHT.new()
var birds: Array[VISIT] = []
var voices := CALLS.new()
var wren := BIRD.new()


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures<6:
			push_error(label)


func _cloth() -> void:
	for n in 252:
		year.read(n)
		_expect(FROST.bare(year)==(n%84>=58),"A full autumn nest leaves the fork occupied")
	for bad: Variant in [null,[],true,{},false,1,"",{"learned":true},{"stool":"11"},
			{"rack":-1,"stool":24},{"rack":NAN},{"rack":10.1},{"stool":INF},{"rack":true}]:
		_expect(FROST.yarn(bad)==-1,"No invention for an absent or invalid cloth")
	for a in range(-1,24):
		for b in range(-1,24):
			var weaving: Dictionary={"stool":float(b),"rack":a}
			var old := weaving.duplicate()
			var code := FROST.yarn(weaving)
			var on_rack := a>=0 and WRAP.pattern_of(a)==3
			var on_stool := b>=0 and WRAP.pattern_of(b)==3
			_expect(weaving==old and code==(a if on_rack else (b if on_stool else -1)),
					"Rack, stool and an unchanged record")


func _wake() -> void:
	for member in birds:
		member.wake(73,HOUR)
	voices.reset(73)
	night.dusk.exposed = true
	night.dusk.rain = .0
	story.dress(bank,21)


func _sample(dt: float, held := false, hour := HOUR) -> void:
	for member in birds:
		member.advance(dt,SPOT,.0,true,held)
	voices.advance(dt,birds,SPOT,not held,hour,.12)
	var v := birds[1]
	wren.position = v.feet
	wren.rotation = Vector3(v.lean,v.yaw,v.bank)
	wren._body.rotation.y = .0
	wren.pose(v.elapsed,v.gaze.x,v.gaze.y,v.peck,v.flight,v.flap,v.song,v.blink,v.crouch)
	story.advance(dt,hour,.76,night,SPOT,.0,held,v,wren,voices)


func _motion(dt: float) -> void:
	_wake()
	var start := .0
	var touched := 0
	var seen := false
	var busy := false
	var contacts := 0
	var passed := false
	var previous := -1.
	for j in ceili(39./dt):
		_sample(dt)
		if story.age<.0:
			if previous>=.0:passed=true
			previous = story.age
			continue
		if previous<.0:start=birds[1].age
		if previous<.0 and story.touched>=.0:
			busy = true
		if story.touched>=.0 and story.touched>previous:
			touched += 1
		if story.pearl.visible:
			seen=true
		if story.tip.y<=FROST.POOL.y:
			contacts+=1
		busy=busy or birds[1].song>.001 or birds[1].peck>.001
		previous=story.age
	_expect(start>2.47 and not busy,"A first landing, peck and voice keep the perch")
	_expect(contacts>0 and seen and touched==1 and passed and story.visits==1 and not story.pearl.visible,
			"One real drink with no repeat at %.3f seconds per frame"%dt)


func _interrupt() -> void:
	_wake()
	for i in 700:
		_sample(.05)
		if story.age>.38:
			break
	_expect(story.age>.38 and story.touched<.0 and story.visits==0,"A dip has started but the bird has not drunk")
	_sample(.05,true)
	_expect(story.age<.0 and not story._quiet and story.visits==0,"Opening a book before contact costs no visit")
	for i in 20:
		_sample(.05)
	_expect(story.age<.0,"The dip does not snap back on closing a page")
	for i in 1200:
		_sample(.05)
		if story.pearl.visible:
			break
	_expect(story.pearl.visible and story.visits==1,"Another chance to drink without a walk away")
	story.lens(SPOT,FROST.POOL+Vector3.UP*1.6,true)
	_expect(not story.pearl.visible and story.cap.visible,"A cutaway never leaves an unsupported bead")
	_sample(.05,true)
	for i in 900:
		_sample(.05)
	_expect(story.visits==1 and story.age<.0,"The real sip counts even if interrupted on the way up")


func _turn() -> void:
	_wake()
	wren._rig.visible=false
	for i in 90:
		_sample(.06)
	_expect(story.age<.0 and story.visits==0,"The lens can conceal a rig without hiding the actor")
	wren._rig.visible=true
	for i in 600:
		_sample(.05)
		if story.touched>=.0:break
	_expect(story.touched>=.0 and story.touched==story.age,"Reached the first crossing frame")
	story.lens(SPOT,FROST.POOL+Vector3.UP*1.6,true)
	_expect(story.visits==0 and story.age<.0 and not story._quiet and not story.pearl.visible,
		"The lens took priority on the very first frame of contact")
	for i in 600:
		_sample(.05)
		if story.touched>=.0:break
	_expect(story.touched>=.0 and story.visits==1,"A clear view of the drink is still possible")


func _run() -> void:
	_cloth()
	root.add_child(bank)
	bank.add_child(night)
	night.setup()
	bank.add_child(wren)
	wren.setup(1)
	for i in 2:
		var visitor := VISIT.new()
		visitor.setup(SEAT if i else SEAT+Vector3.LEFT*2.08,i)
		birds.append(visitor)
	_expect(bank.get_child_count()==2 and not story.cap,"Nothing to construct until needed")
	_interrupt()
	_turn()
	for dt: float in [.12,1./16.,1./24.,1./30.,1./60.]:
		_motion(dt)
	_wake()
	night.dusk.rain=.13
	for j in 260:_sample(.055)
	_expect(story.visits==0,"No conflict with a shower")
	night.dusk.rain=.0
	for j in 250:_sample(.055,true)
	for j in 250:_sample(.055,false,8.1)
	_expect(story.visits==0,"Leave the conversation and the morning hops in peace")
	story.lens(FROST.POOL,SPOT)
	_expect(not story.cap.visible,"The whole cup clears the lens")
	story.lens(SPOT,FROST.POOL+Vector3.UP*1.6)
	_expect(story.cap.visible,"Restore the same cup after the turn")
	for j in 700:
		_sample(.05)
		if story.touched>=.0:break
	_expect(story.touched>=.0,"A new quiet opportunity")
	_sample(.05,true)
	_expect(story.age<.0 and not story.pearl.visible and not story.glance.is_finite(),
			"Immediate handoff when another activity begins")
	var count := bank.get_child_count()
	for code in [22,10,23,9,-1]:
		story.dress(bank,code)
		_expect(story.cap.visible==(code>=0) and bank.get_child_count()==count
				and (code<0 or story.cap.cloth==code), "A dyed or packed piece never leaves a duplicate")
	bank.free()
	print("OAK THREAD ",checks," checks ",failures," failures")
	quit(int(failures>0))
