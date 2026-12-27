extends "res://tests/sandboxed_test.gd"
## Exercise the real garden prompts, seed mesh and camera margins without
## mounting a save. The previous-evening replay covers clocks, hands and E.
const GLADE := preload("res://features/hollow/meadow/glade.gd")
const CREW := preload("res://features/hollow/rounds/neighbours.gd")
const PODS := GLADE.PLOT.GATHER
const INSIDE := Vector3(26.61,2.2,-42.40)
const OUTSIDE := Vector3(27.0,2.2,-36.70)

class Bank extends Node3D:
	var gameplay_camera := Camera3D.new()
	var cutaway := Camera3D.new()
	var traversal := {"grounded":true,"local_feet":Vector3.ZERO}
	var rounds := {}
	var sounds: Node
	var leaves := 0
	var phase := &"hollow"

	func spot(_at: Vector3, _best: float) -> StringName:
		return &""

	func cue(sound: StringName, _pitch: float) -> void:
		if sound == &"leaf":
			leaves += 1

	func _is_paused() -> bool:
		return false


var bank := Bank.new()
var garden := GLADE.new()
var crew := CREW.new()
var failed := false
var heard := false
var bent := false
var step_seconds := 0.125


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, why: String) -> void:
	if not ok:
		push_error("FIRST_HINT " + why)
		failed = true


func _bind(view: SubViewport) -> void:
	view.own_world_3d = true
	view.size = Vector2i(640,360)
	root.add_child(view)
	view.add_child(bank)
	bank.sounds = bank
	bank.rounds = {"neighbours":crew,"visits":bank}
	bank.add_child(bank.gameplay_camera)
	bank.add_child(bank.cutaway)
	bank.add_child(crew)
	crew.pip = Node3D.new()
	crew.add_child(crew.pip)
	bank.add_child(garden)
	garden.route = bank
	garden._opening = bank
	garden._wake = bank
	garden.sim = GLADE.GARDEN.new()
	garden.add_child(garden.sim)
	garden.hands = GLADE.HANDS.new()
	garden.add_child(garden.hands)
	garden.terrain = GLADE.PLOT.new()
	garden.add_child(garden.terrain)
	garden.terrain.setup()
	garden.choices = GLADE.LEAVES.new()
	garden.add_child(garden.choices)
	garden.choices.setup(bank,&"keys")
	bank.gameplay_camera.position = Vector3(27,4.5,-34.15)
	bank.gameplay_camera.look_at(PODS+Vector3.UP*0.69)
	bank.cutaway.transform = bank.gameplay_camera.transform


func _begin(restored := false) -> void:
	crew._clock = 0.0
	crew._start_seeds(not restored)
	crew.pip.position = PODS+Vector3(0.48,0.59,-0.82)
	crew.pip.show()
	garden._found_pods = false
	garden._tremble = -1.0
	garden.terrain.tufts.show()
	garden._condition = {"patch":1.0,"ready":true,"seeds":0,"material":0,"resident":false,"built":false,"tracks":false}
	garden.choices.clear()
	garden.site = -1
	bank.leaves = 0
	bank.traversal.local_feet = INSIDE
	bank.traversal.grounded = true
	bank.gameplay_camera.transform = bank.cutaway.transform
	bank.cutaway.make_current()
	heard = false
	bent = false


func _outside() -> void:
	bank.traversal.local_feet = OUTSIDE
	bank.gameplay_camera.make_current()


func _sample(duration: float) -> void:
	# Same ordering as day.advance. Only rendering state changes here.
	for i in ceili(duration/step_seconds):
		var feet: Vector3 = bank.traversal.local_feet
		garden.pods_in_view = false
		garden.pip_in_view = false
		garden._space(step_seconds,feet)
		garden._prompt(step_seconds,feet)
		if garden.choices.visible and garden.choices.message.begins_with("Pip"):
			_check(garden.pods_in_view and garden.pip_in_view,"Line requires both subjects")
			heard = true
		crew._clock += step_seconds
		crew._seeds(step_seconds,garden)
		if crew._visiting_pods:
			crew.pip.position = crew._seed_stop(PODS+Vector3.UP,CREW.PIP_HERE)
		else:
			crew.pip.position = CREW.PIP_HERE
		if garden._tremble > 0.0:
			var t := garden.terrain._t
			var natural := 0.045*sin(2.4*t)+0.028*sin(3.8*t+0.43)
			bent = bent or absf(garden.terrain.tufts.rotation.z-natural) > 0.01


func _morning() -> void:
	_begin()
	_sample(3.65)
	_check(not heard and bank.leaves == 0 and not bent and crew.seed_pending,"No brush at the pillow")
	# Same composition as the walking camera, but the doorway still owns it.
	bank.traversal.local_feet = OUTSIDE
	_sample(0.4)
	_check(not heard and bank.leaves == 0,"The cutaway cannot spend the invitation")
	_outside()
	_sample(0.65)
	_check(heard and not bent and crew.seed_pending,"Pip looks at the child before the shake")
	bank.gameplay_camera.rotate_y(PI)
	_sample(0.9)
	_check(not garden.choices.visible and bank.leaves == 0,"Turning away mid-line waits")
	bank.gameplay_camera.transform = bank.cutaway.transform
	_sample(4.3)
	_check(crew._rattled and bent and bank.leaves == 1 and not crew.show_pods \
		and not crew.seed_pending and not crew._visiting_pods,"One visible brush then on to the spring")
	_check(garden._condition.seeds == 0 and garden._condition.ready and not garden.hands.active,"The choice remains Chibi's")


func _late() -> void:
	_begin()
	_sample(15.0)
	_check(not crew._visiting_pods and not crew.show_pods and crew.seed_pending and bank.leaves == 0,
		"The water round can start without Chibi")
	_outside()
	bank.gameplay_camera.rotate_y(PI)
	_sample(1.0)
	_check(not heard and not bent and bank.leaves == 0,"No offscreen breeze")
	bank.gameplay_camera.transform = bank.cutaway.transform
	garden.terrain.tufts.hide()
	_sample(0.75)
	_check(crew.seed_pending and bank.leaves == 0,"No hidden seed heads")
	garden.terrain.tufts.show()
	_sample(2.0)
	_check(not heard and bent and bank.leaves == 1 and not crew.seed_pending,"A quiet breeze when Pip has gone")
	bank.traversal.local_feet = INSIDE
	_sample(0.4)
	_outside()
	_sample(2.0)
	_check(bank.leaves == 1 and not heard and garden._tremble < 0.0,"Returning does not repeat it")


func _alternatives() -> void:
	_begin()
	_sample(3.65)
	_outside()
	_sample(0.45)
	bank.traversal.local_feet = Vector3(26.4,2.2,-31.38)
	_sample(0.5)
	_outside()
	_sample(10.0)
	_check(heard and not crew.seed_pending and bank.leaves == 0,"Walking past the invitation declines it")
	_begin()
	_sample(2.75)
	_outside()
	bank.traversal.local_feet = PODS+Vector3.RIGHT*0.85
	_sample(0.33)
	_check(garden.site == GLADE.WILD and garden.armed and garden._action == &"gather" \
		and garden.choices.first == "Gather" and not heard,"A fast approach gets Gather immediately")
	garden._condition.seeds = 3
	garden._condition.ready = false
	_outside()
	_sample(12.0)
	_check(not crew.seed_pending and not heard and not bent,"No invitation after collecting")
	_begin(true)
	_outside()
	_sample(15.0)
	_check(not heard and not bent and bank.leaves == 0 and not crew.seed_pending,"No bedside replay through Atlas")
	_begin()
	garden.after_sleep()
	_outside()
	_sample(12.0)
	_check(not heard and not bent and bank.leaves == 0,"Do not carry the first lesson into a later day")


func _through_the_hazel() -> void:
	var courier := CREW.new()
	courier._web = true
	var start := CREW.PIP_HERE
	var end := Vector3(0.50,0.71,0.20)
	var last := start
	var count := 0
	var lowest := INF
	var furthest := 0.0
	for sample in range(601):
		var p := courier._flight(start,end,sample/600.0)
		if p.x>1.67 and p.x<12.31 and p.z<-30.72:
			count += 1
			lowest = minf(lowest,p.y)
		furthest = maxf(furthest,last.distance_to(p))
		last = p
	_check(count>72 and lowest>4.58 and furthest<0.30 and last.is_equal_approx(end)
		and courier._flight(start,end,0.0).is_equal_approx(start),"A continuous arc over the bundle with both web marks intact")
	courier.free()


func _run() -> void:
	_through_the_hazel()
	var view := SubViewport.new()
	_bind(view)
	for hz: float in [8.0,60.0]:
		step_seconds = 1.0/hz
		_morning()
		_late()
		_alternatives()
	view.free()
	print("HOLLOW_FIRST_HINT ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
