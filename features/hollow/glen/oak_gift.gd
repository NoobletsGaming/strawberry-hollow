extends Node3D
## A small delivery at the cottage. An active appointment or an existing
## prompt keeps priority, and the unopened parcel waits without a deadline.
const BOOK := preload("res://features/hollow/glen/oak_book.gd")
const THREAD := preload("res://features/hollow/glen/blooms/seed_drift.gd")
const PACK := preload("res://features/hollow/glen/visitors/hazel/oak_parcel.gd")
const B := preload("res://features/hollow/glen/seed_book.gd")
# The western edge of the stoop keeps the tray, letter and flower beds
# free even on a morning when every one of them is waiting for a visit.
const PORCH := Vector3(25.24,2.20,-38.66)
const APPROACH := Vector3(24.76,2.20,-38.32)
var glen: Node3D
var packet: PACK
var ground: Node3D
var _hinted := false
var _allowed := true
var _line := ""

func setup(view: Node3D) -> void:
	name = "AtTheFrontStep"
	glen = view
	position = PORCH + Vector3.UP*.040
	rotation.y = -.42
	hide()

func village(clear: bool) -> void:
	_allowed = clear
	if not clear and glen.mode != "untie_oak":
		sleep()

func sleep() -> void:
	_hinted = false
	hide()

func _available(d: Dictionary) -> bool:
	return _allowed and BOOK.parcel(d) and glen.mode == "" and not glen.opening._is_paused() \
		and not glen.day.away and glen.day.beat == &"morning" and glen.opening.gameplay_camera.current \
		and glen.opening.adaptive_actor.player._controls_enabled and not glen.breakfast.active() \
		and not glen.breakfast.pending() and not glen.G.WALK.together(d) \
		and glen.breakfast.prompt == "" and glen.breakfast._free()

func _build(line: String) -> void:
	if not packet:
		ground = preload("res://features/hollow/glen/land/front_step.gd").new()
		add_child(ground)
		ground.setup()
		packet = PACK.new()
		add_child(packet)
		packet.setup()
		packet.reveal(.0)
	if line != _line:
		_line = line
		var first: Color = THREAD.TINTS[B.gene(line,B.MARKS)]
		var second: Color = THREAD.TINTS[B.gene(line,B.SHAPE)]
		packet.ribbon(first.darkened(.21),second.lerp(Color("fff0b1"),.48))

func advance(_delta: float, d: Dictionary, feet: Vector3) -> void:
	if feet.z < -39.30 or feet.distance_to(PORCH) > 9.7 or not _available(d):
		sleep()
		return
	_build(d.hazel.line)
	ground.present(.0,glen.G.season(d))
	show()
	if not _hinted and feet.distance_to(PORCH) < 2.45:
		glen.sound.cue("rustle","cup",1,PORCH)
		_hinted = true

func offered(feet: Vector3) -> bool:
	return visible and feet.z >= -39.30 and feet.distance_to(PORCH) < 1.14 and _available(glen.record.state)

func view(progress: float) -> Dictionary:
	packet.reveal(progress)
	ground.present(progress,glen.G.season(glen.record.state))
	var focus := packet.knot().lerp(packet.gift_tip(),smoothstep(.23,.82,progress))
	focus.y = clampf(focus.y,.0,.066)
	var narrow := get_viewport().get_visible_rect().size.aspect() < 1.35
	var reach := (1.40 if narrow else 1.0)*lerpf(.975,1.22,smoothstep(.1,.9,progress))
	var eye := transform*(Vector3(.165,.289,.374)*reach)
	return {"eye":eye,"aim":transform*(focus*.57-Vector3.UP*.045),"fov":41.0}

func finish() -> void:
	if packet:
		packet.reveal(.0)
	sleep()
