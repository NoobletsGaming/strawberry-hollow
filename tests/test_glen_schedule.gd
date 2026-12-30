extends "res://tests/sandboxed_test.gd"
## Exercise the real care service. No scene and no synthetic changes to the
## assigned actor or its due tick after a delivery has begun.
const CARE := preload("res://features/hollow/rounds/care.gd")
const K := CARE.KEY
const M := CARE.GARDEN
var failures := 0
var world: SimWorld
var id := 0
var rule: CARE

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, text: String) -> void:
	if ok:
		print("PASS: ",text)
	else:
		failures += 1
		push_error("FAIL: "+text)

func _start(beads := 2) -> void:
	world = SimWorld.new(704,1860)
	world.once(K)
	id = world.spawn({K:CARE.initial(0,beads)})
	rule = CARE.new()
	rule.active = true

func _to(tick: int) -> Dictionary:
	while world.tick < tick:
		world.tick += 1
		rule.step(world,SimWorld.TICK_MINUTES,PackedInt64Array([id]))
	return world.get_component(id,K)

func _run() -> void:
	_start()
	var normal := _to(18)
	_check(normal.kind == "web" and normal.phase == "notice" and normal.portions == 1,
		"The ordinary first sip still starts a refill")
	var expected := _to(84)
	_start()
	_check(rule.breakfast_window(0),"One brief appointment")
	var held := _to(18)
	_check(held.phase == "idle" and held.sips == 1 and held.portions == normal.portions \
			and held.next_sip == normal.next_sip and held.request == 0 and CARE.valid(held),
		"The scheduled sip still happens and no actor is reserved")
	_check(not rule.breakfast_window(18) and _to(21).phase == "idle","A repeated invitation cannot extend the wait")
	rule.breakfast_done()
	var resumed := _to(22)
	_check(resumed.phase == "notice" and resumed.kind == "web" and resumed.started == 22 and resumed.request == 1,
		"When friends leave the table the next tick starts the refill")
	_check(_to(95).delivered == expected.delivered and _to(95).portions == expected.portions and _to(95).sips == expected.sips,
		"One delivery and the same water after the visit")
	_start()
	rule.breakfast_window(0)
	_check(_to(35).phase == "idle" and not rule.breakfast_window(35) and _to(36).phase == "notice",
		"An abandoned appointment expires within 36 world minutes")
	_start(1)
	rule.breakfast_window(0)
	_check(_to(18).phase == "notice" and _to(18).kind == "web","An empty web cannot be postponed")
	_start()
	_to(18)
	rule.breakfast_window(19)
	_check(_to(84) == expected,"An assigned job follows exactly the same clock")
	_start()
	rule.breakfast_window(0)
	_to(17)
	var root_id := world.spawn({M.SITE:{"id":String(M.SITES[0]),"watering":""},
			PlantRules.IDENTITY:{"def":M.SPECIES},PlantRules.MOISTURE:{"level":0.0},PlantRules.GROWTH:{"age":0}})
	var dry := _to(18)
	_check(dry.sips == 1 and dry.phase == "notice" and dry.kind == "flower" and dry.target == root_id,
		"An urgently dry root is noticed even with a spare web portion")
	quit(1 if failures else 0)
