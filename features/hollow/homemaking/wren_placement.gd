extends Node3D
## One carving serves as both the preview and the saved ornament. Keep the
## draft here, outside the garden record, even during a clock tick or quit.

const S := preload("res://features/hollow/glen/sites.gd")
const GROUND := preload("res://features/hollow/glen/land/ground.gd")
const LEDGER := preload("res://features/hollow/homemaking/wren_ledger.gd")
const PICKER := preload("res://features/hollow/homemaking/wren_picker.gd")
const BIRD := preload("res://features/hollow/homemaking/bark_wren.tscn")
const RADIUS := 0.14
const SWEEP := 0.48

var bird: Node3D
var picker: PICKER
var _host: Node3D
var _site := -1
var _revision := 0
var _turn := 0
var _from := 0.0
var _toward := 0.0
var _elapsed := 0.0
var _error := ""


func setup(host: Node3D) -> void:
	name = "BarkWrenPerch"
	_host = host


static func _side(perch: String) -> float:
	return -1.0 if perch == "left" else 1.0 if perch == "right" else 0.0


static func pose(frame: Transform3D, perch: String) -> Transform3D:
	var side := _side(perch)
	var at := frame * Vector3(side * 1.12, 0.0, -0.24)
	at.y = GROUND.render_height(at.x, at.z)
	# The carver left the pale breast facing the path on either side.
	var yaw := -0.32 if side < 0.0 else PI + 0.32
	return Transform3D(frame.basis * Basis(Vector3.UP, yaw), at)


func present(frame: Transform3D) -> void:
	var perch := picker.selected if _site >= 0 else LEDGER.perch(_host.record.state.house)
	if perch not in ["left", "right"]:
		if bird:
			bird.hide()
		return
	if not bird:
		bird = BIRD.instantiate()
		add_child(bird)
	var target := pose(frame, perch)
	if not bird.visible or not bird.transform.is_equal_approx(target):
		bird.transform = target
		bird.show()
		bird.reset_physics_interpolation()


func begin(site: int) -> void:
	if not picker:
		picker = PICKER.new()
		# The selector must receive the release of a captured pointer even
		# if it lands on a choice leaf. Give it input before the Glen card.
		_host.add_child(picker)
		picker.can_interact = _can_interact
		picker.choice_changed.connect(_choose)
	var h: Dictionary = _host.record.state.house
	_site = site
	_turn = h.turn
	_revision = LEDGER.revision(h)
	_error = ""
	picker.begin(LEDGER.perch(h),_host.card._mode)
	_toward = _side(picker.selected)
	_from = _toward
	_elapsed = SWEEP
	present(S.design_frame(site, _turn))


func finish() -> void:
	if _site < 0:
		return
	_site = -1
	picker.finish()
	var h: Dictionary = _host.record.state.house
	if h.site >= 0:
		present(S.design_frame(h.site, h.turn))
	elif bird:
		bird.hide()


func _can_interact() -> bool:
	return _site >= 0 and _host.mode == "wren" and not _host.day.away \
		and not _host.opening._is_paused() and not _host.record._writing


func _choose(perch: String) -> void:
	_from = _pan()
	_toward = _side(perch)
	_elapsed = 0.0
	_error = ""
	# A finger holding the old confirmation cannot pay for a new selection.
	_host.card.clear()
	# The picker consumes the navigation gesture before it reaches the
	# confirmation leaves. Keep their shortcuts in step with the selector.
	if _host.card._mode != picker._scheme:
		_host.card._mode = picker._scheme
		_host.card._layout()
	present(S.design_frame(_site, _turn))


func _pan() -> float:
	return lerpf(_from, _toward, smoothstep(0.0, SWEEP, _elapsed))


func advance(delta: float) -> void:
	_elapsed = minf(SWEEP, _elapsed + delta)


func shot() -> Dictionary:
	var frame := S.design_frame(_site, _turn)
	var side := _pan()
	# Pull out over the path while crossing the cottage. Both perches stay
	# in view when the little bird is tucked away.
	var wide := 1.0 - absf(side)
	var eye := frame * Vector3(1.0 * side, 0.92 + 0.75 * wide, 1.27 + 1.55 * wide)
	var aim := frame * Vector3(0.78 * side, 0.10 + 0.15 * wide, -0.20 + 0.08 * wide)
	return {"eye":eye, "aim":aim, "fov":35.0 + 6.0 * wide}


func _blocked(d: Dictionary) -> String:
	var h: Dictionary = d.house
	if h.site != _site or h.turn != _turn or h.built != S.M.STAGES or LEDGER.revision(h) != _revision:
		return "The cottage has changed. I’ll take another look."
	if not LEDGER.hands_free(d):
		return "I’ll set down what I’m carrying first."
	if _revision == 0 and not LEDGER.supplied(h):
		if h.stock[0] == 0 and h.stock[1] == 0:
			return "I need one piece of loose bark and one pinch of soft moss."
		return "I still need a pinch of soft moss." if h.stock[0] == 0 else "I still need a piece of loose bark."
	return ""


func words(d: Dictionary) -> Dictionary:
	var reason := _blocked(d)
	if reason != "":
		return {"label":"", "text":reason}
	var action := "Make and place"
	var note := "I’ll use one piece of loose bark and one pinch of soft moss."
	if _revision > 0:
		var current := LEDGER.perch(d.house)
		if picker.selected == current:
			action = "Leave it there" if current != "packed" else "Keep it safe"
			note = "I can try another spot whenever I like."
		elif picker.selected == "packed":
			action = "Put away"
			note = "I can set it out again whenever I like."
		else:
			action = "Set it out" if current == "packed" else "Move it here"
			note = "A new view for the same little bird."
	return {"label":action, "text":_error if _error != "" else note}


func _supported() -> bool:
	var at := pose(S.design_frame(_site, _turn), picker.selected).origin
	for axis: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var p := at + axis * RADIUS
		if not _host.contains(p) or absf(GROUND.render_height(p.x, p.z) - at.y) > 0.015:
			return false
	return true


func accept() -> bool:
	if not _can_interact() or not _host.record.owns():
		return false
	var d: Dictionary = _host.record.state
	if _blocked(d) != "":
		return false
	if picker.selected == LEDGER.perch(d.house):
		return true
	var feet: Vector3 = _host.route.traversal.local_feet
	if S.here(feet, 1.59) != "site%d" % _site or (picker.selected != "packed" and not _supported()):
		_error = "I’ll step back and find a better spot."
		return false
	var request := {"perch":picker.selected, "revision":_revision}
	if not _host._commit("set_bark_wren", _site, request):
		_error = _host._brief
		return false
	return true
