extends "res://tests/sandboxed_test.gd"
## Drive the real Rainwater input owner with a silent frog. This isolates
## mixed input and interruption from camera picking and audio hardware.
const PLAY := preload("res://features/hollow/glen/rain/play.gd")
const DROPS := preload("res://features/hollow/glen/rain/drops.gd")


class TestOpening extends RefCounted:
	var paused := false
	func _is_paused() -> bool:
		return paused
	func _enable_runner() -> void:
		pass


class TestDay extends RefCounted:
	var away := false


class TestRecord extends RefCounted:
	var owner := true
	var state := {"minute":480,"rain":{"cast":-1,"bank":[480,-1]}}
	func owns() -> bool:
		return owner


class TestPen extends RefCounted:
	func stop() -> void:
		pass


class TestGlen extends Node3D:
	var opening := TestOpening.new()
	var day := TestDay.new()
	var record := TestRecord.new()
	var pen := TestPen.new()
	var commits := 0
	func _commit(_verb: String, _site: int, _arg: Variant) -> bool:
		commits += 1
		return true


class TestFrog extends Node3D:
	var selected := 1
	var busy := false
	var hits: Array[int] = []
	func quiet() -> bool:
		return not busy
	func choice() -> int:
		return selected
	func choose(dir: int) -> void:
		if not busy:
			selected = posmod(selected+signi(dir),3)
	func invite(_wait: bool) -> void:
		pass
	func spot(_index: int) -> Vector3:
		return Vector3.ZERO
	func tap(_answer := false) -> bool:
		if busy:
			return false
		hits.append(selected)
		busy = true
		return true


class TestRill extends RefCounted:
	func ripple(_slot: int, _point: Vector3, _age: float) -> void:
		pass


class TestYard extends Node3D:
	var glen: Node3D
	var play: RefCounted
	var skipper: Node3D
	var rill := TestRill.new()


class Probe extends "res://features/hollow/glen/rain/counterpoint.gd":
	func _nearest(_point: Vector2) -> int:
		return 0


var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ",label)
	else:
		failures += 1
		push_error("FAIL: " + label)


func _run() -> void:
	var yard := TestYard.new()
	root.add_child(yard)
	var glen := TestGlen.new()
	yard.add_child(glen)
	var frog := TestFrog.new()
	yard.add_child(frog)
	var drops := DROPS.new()
	yard.add_child(drops)
	var play := PLAY.new()
	var probe := Probe.new()
	var tabs: Node = play.tabs
	glen.add_child(tabs)
	yard.glen = glen
	yard.play = play
	yard.skipper = frog
	play.yard = yard
	play.glen = glen
	play.paper.yard = yard
	play.paper.duet = probe
	play.mode = "play_splash"
	play.time = 1.0
	play.cooldown = 0.0
	probe.yard = yard
	probe.skip = frog
	probe.sound = drops
	probe._day = 0
	probe._revision = 0
	drops.withdrawn.connect(probe._interrupted)
	var size := root.get_visible_rect().size
	var point := Vector2(size.x*.42,size.y*.42)

	# Holding a ring while using E/controller must not count two strokes.
	_check(play._pointer(point,4,true,false), "A touch owns the ring")
	play.press()
	_check(frog.hits.is_empty(), "A held touch blocks a competing confirmation")
	if not frog.hits.is_empty():
		frog.busy = false
		probe._settled()
		play.cooldown = 0.0
	play._pointer(point,4,false,false)
	_check(frog.hits==[0], "Releasing the ring makes exactly one stroke")
	frog.hits.clear()
	frog.busy = false
	probe._settled()
	play.cooldown = 0.0

	# A cancelled touch cannot become an answer on a later release.
	play._pointer(point,5,true,false)
	play._pointer(point,5,false,true)
	play._pointer(point,5,false,false)
	_check(frog.hits.is_empty(), "Cancel and a late release make no stroke")

	# A release can arrive while the menu owns input. Focus/pause invalidates
	# the visit even if a queued release reaches the old owner on resume.
	play._pointer(point,6,true,false)
	glen.opening.paused = true
	var up := InputEventScreenTouch.new()
	up.index = 6
	up.position = point
	up.pressed = false
	play.input(up)
	drops.notification(Node.NOTIFICATION_PAUSED)
	glen.opening.paused = false
	play.input(up)
	_check(play.done and frog.hits.is_empty() and glen.commits==0,
		"A resumed release cannot complete the interrupted visit")

	# The final receipt is refused if ownership changes after the last landing.
	play.done = false
	probe._missed_focus = false
	probe.reply = "210"
	probe._heard = "210"
	probe.old = ""
	probe.listening = true
	glen.record.owner = false
	probe._arrived(glen.record.state)
	_check(play.done and glen.commits==0, "A stale owner cannot save the last reply")

	# A changed day, boat, bank or revision also invalidates a pending answer.
	glen.record.owner = true
	play.done = false
	probe.listening = false
	_check(probe._same(glen.record.state), "An unchanged visit remains eligible")
	for change in ["day","boat","bank","revision"]:
		var state: Dictionary = {"minute":480,"rain":{"cast":-1,"bank":[480,-1]}}
		match change:
			"day": state.minute = 1440
			"boat": state.rain.cast = 480
			"bank": state.rain.bank[0] = -1
			"revision": state.frog_song = {"revision":1}
		_check(not probe._same(state), "Reject a changed " + change)

	yard.free()
	quit(1 if failures else 0)
