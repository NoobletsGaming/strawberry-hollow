extends Node3D
## The outgoing note uses the postmaster already walking the round.
## There is a single sheet. Only its last few inches of travel are local
## animation. Leaving the area never changes where tomorrow's note lands.
const PRESS := preload("res://features/hollow/neighbours/press.gd")
const LOOM := preload("res://features/hollow/moss/loom.gd")
const NOOK := preload("res://features/hollow/moss/nook.gd")
const SLIDE := preload("res://assets/audio/grove/SFX_Grove_CupSlide.wav")
const WINDOW := Vector3(27.52,2.221,-39.71)
const SLIP := Vector3(28.726,2.943,-42.6)
const AT_STEP := Transform3D(Basis(Vector3.UP,-0.26),WINDOW)
var sheet: Node3D
var _peg: Node3D
var _day: Node
var _time := 0.0
var _flutter := -1.0
var _slot := &""
var _last := {}
var _tick := -1.0
var _audio: AudioStreamPlayer3D


func setup(day: Node) -> void:
	_day = day
	sheet = PRESS.new()
	sheet.name = "ForYou"
	add_child(sheet)
	var loom := LOOM.new()
	loom.cord([Vector3(0,0.006,-0.064),Vector3(-0.001,0.02,-0.092),Vector3(0,0.001,-0.112)],
		[0.009,0.014,0.008],"b06831",9)
	loom.loop(Vector3(0,0.014,-0.085),Vector3.RIGHT*0.022,Vector3.BACK*0.013,0.0026,"f2ab44")
	loom.oval(Vector3(0,0.018,-0.084),Vector3(0.007,0.004,0.007),"dc6723","ffce51")
	_peg = loom.piece(sheet,"LittleAcornClip")
	if DisplayServer.get_name() != "headless":
		_audio = AudioStreamPlayer3D.new()
		add_child(_audio)
		_audio.stream = SLIDE
		_audio.position = WINDOW
		_audio.bus = &"Foley"
		_audio.unit_size = 1.4
		_audio.max_distance = 6.0
		_audio.max_db = -12.0
		_audio.volume_db = -13.0
	hide()


func send(note: Dictionary) -> void:
	if not note.is_empty():
		_flutter = 0.0


func _show(where: StringName, note: Dictionary, closed: bool) -> void:
	if _slot != where or _last != note:
		_slot = where
		_last = note.duplicate()
		sheet.present(note.motif,int(note.get("pigment",0)),note.recipient,1.0 if closed else 0.0,1.0)
		_peg.visible = not closed
	show()


func _to_sill(dt: float) -> void:
	if _flutter < 0.0:
		sheet.transform = AT_STEP
		return
	_flutter += dt
	var u := smoothstep(0.0,1.88,_flutter)
	# A slip of paper catches the breeze. Keep it above the stool and
	# take the last bend through the open curtains instead of the wall.
	var p := SLIP.bezier_interpolate(Vector3(28.12,3.98,-42.53),Vector3(27.06,3.75,-40.3),WINDOW,u)
	var bank := sin(PI*u)
	var tilt := Basis.from_euler(Vector3(0.29*sin(2*TAU*u)*bank,-0.49+u*0.23,-0.38*bank*cos(TAU*u)))
	sheet.transform = Transform3D(tilt,p)
	if u>=1.0:
		_flutter = -1.0


func _on_round(post: Node3D, now: float, note: Dictionary, delta: float) -> void:
	var bag: Node3D = post._letter
	var u := smoothstep(float(note.pickup),float(note.pickup)+1.65,now)
	var from_bag := global_transform.affine_inverse()*bag.global_transform
	var side := Basis(Vector3.RIGHT,PI*0.5).rotated(Vector3.BACK,0.17)
	var pocket := from_bag*Transform3D(side,Vector3(0.012,0.083,0.011))
	var lift := pocket.origin+Vector3(0,0.137,-0.072)
	# At 07:57 the postman may reach the door before the note. Follow
	# the moving sheet into his pocket without snapping it to the sill.
	var start := AT_STEP
	if _flutter >= 0.0:
		_to_sill(delta)
		start = sheet.transform
	var p := start.origin.bezier_interpolate(start.origin+Vector3(0,0.27,0.02),lift,pocket.origin,u)
	sheet.transform = Transform3D(start.basis.slerp(pocket.basis,u),p)
	if u>=1.0:
		_flutter = -1.0
	if _audio and _tick>0.0 and _tick<note.pickup and now-_tick<1.0:
		_audio.play()


func _kept(note: Dictionary, post: Node3D) -> void:
	var mark: Transform3D
	var size := 1.16
	var wave := 0.054*sin(_time*2.54)+0.018*cos(_time*4.8)
	match note.recipient:
		"briar":
			# Pinned to the right of the blanket, underneath the knot.
			mark = Transform3D(Basis(Vector3.UP,0.86)*Basis(Vector3.RIGHT,1.31+wave),
				NOOK.BED+Vector3(0.573,0.385,0.024))
		"bee":
			var bank: Node3D = _day.garden.terrain.reed_bank
			if not is_instance_valid(bank) or not bank.is_visible_in_tree():
				hide()
				return
			# Ride with the reed bank when the nursery changes places.
			mark = global_transform.affine_inverse()*bank.global_transform*Transform3D(
				Basis(Vector3.UP,0.35)*Basis(Vector3.RIGHT,1.33+wave),Vector3(0.163,0.354,0.295))
			size = 0.92
		"snail":
			if not post.snail.is_visible_in_tree():
				hide()
				return
			mark = global_transform.affine_inverse()*post._letter.global_transform*Transform3D(
				Basis(Vector3.RIGHT,1.43+wave),Vector3(0,-0.007,0.053))
			size = 0.56
		_:
			hide()
			return
	_show(&"kept",note,false)
	sheet.transform = mark.scaled_local(Vector3.ONE*size)


func advance(delta: float, note: Dictionary) -> void:
	_time += delta
	if note.is_empty() or _day.beat!=&"morning" or not _day.rounds:
		hide()
		_tick = -1.0
		_flutter = -1.0
		return
	var post: Node3D = _day.rounds.visits.post
	var now: float = _day._clock.world_minutes
	if note.delivered:
		_kept(note,post)
	elif not note.picked_up:
		_show(&"step",note,true)
		_to_sill(delta)
	elif post.snail.is_visible_in_tree():
		_show(&"pocket",note,true)
		_on_round(post,now,note,delta)
	else:
		# Behind the bluebells the path is out of view.
		hide()
	_tick = now
