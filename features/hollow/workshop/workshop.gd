extends Node3D
## Briar's open workshop. The route owns controls, camera and saving. This
## helper only commits a design when the last pass has been tucked away.
const BENCH := preload("res://features/hollow/workshop/bench.gd")
const WOVEN := preload("res://features/hollow/workshop/woven.gd")
const FORM := preload("res://features/hollow/art/forms.gd")
const WOOD := preload("res://features/hollow/workshop/wood.gdshader")
const SITE := Vector3(11.85, 2.20, -35.03)
const STEP_APPROACH := SITE + Vector3(0, 0, 0.91)
const STEP_LOW := SITE + Vector3(0, 0.11, 0.69)
const STAND := SITE + Vector3(0, 0.22, 0.48)
const CAMERA := SITE + Vector3(-1.36, 1.08, -.30)
const FOCUS := SITE + Vector3(0, 0.59, 0)
const EMPTY := {"rack": -1, "stool": -1}
const PULL_TIME := 0.82
const PASSES := 4
const TABLE_AT := Vector3(0, 0.49, -0.07)
const TABLE_SIZE := Vector3(1.56, 0.14, 0.60)

var _record := EMPTY.duplicate()
var _phase: StringName = &"idle"
var _pattern := 0
var _colour := 0
# These are granted by an actual pressing or parcel in the same garden.
# Keep the menu order stable even if the pigments were made in reverse.
const PRESSED := ["bilberry", "marigold", "lilac"]
var _dyes := PackedInt32Array([0,1,2])
var _patterns := 3
var _pass := 0
var _time := 0.0
var _built := false
var _work := MeshInstance3D.new()
var _cut := WOVEN.material(0.0)
# Only the threads on this rack respond to its walking camera. WOVEN.solid
# is also used on the stool in the cottage and may outlive this workshop.
var _samples := WOVEN.material()
var _sight_live := false
var _display := MeshInstance3D.new()
var _preview := MeshInstance3D.new()
var _shuttle := Node3D.new()
var _seats: Array[WeakRef] = []
var _windings: Array[ArrayMesh] = []
var _wrap := MeshInstance3D.new()
var _bench: BENCH
var contacts: StaticBody3D
var _walker: Node3D
var _walk_lens: Camera3D

func setup(walker: Node3D = null, walk_lens: Camera3D = null) -> void:
	if _built:
		return
	_built = true
	position = SITE
	_bench = BENCH.new()
	_bench.name = "BriarsShelter"
	add_child(_bench)
	_bench.build()
	# A standalone preview never needs the walking cutaway.
	_walker = walker
	_walk_lens = walk_lens
	set_process(walker != null and walk_lens != null)
	_contacts()
	_work.name = "WarpOnTheFrame"
	_work.position = BENCH.frame_point(0, 0.588, 0)
	_work.scale = Vector3(BENCH.FRAME_SCALE, 1, BENCH.FRAME_SCALE)
	_work.mesh = WOVEN.mesh_for(0)
	_work.material_override = _cut
	add_child(_work)
	var sample := WOVEN.make(0)
	sample.material_override = _samples
	sample.name = "BriarsSample"
	sample.position = Vector3(-0.39, 1.015, -0.505)
	sample.rotation.x = PI * 0.5
	sample.scale = Vector3.ONE * 0.59
	add_child(sample)
	_display.name = "FinishedOnRack"
	_display.position = Vector3(0.39, 1.015, -0.505)
	_display.rotation.x = PI * 0.5
	_display.scale = Vector3.ONE * 0.59
	_display.material_override = _samples
	add_child(_display)
	_preview.name = "ColourSample"
	_preview.position = Vector3(0.59, 0.567, 0.04)
	_preview.rotation.y = -0.12
	_preview.scale = Vector3.ONE * 0.29
	_preview.material_override = WOVEN.solid()
	add_child(_preview)
	_shuttle.name = "HazelShuttle"
	_shuttle.scale = Vector3(BENCH.FRAME_SCALE, 1, 1)
	add_child(_shuttle)
	_make_shuttle()
	_sync()

func _process(_delta: float) -> void:
	if not _built or not is_instance_valid(_bench):
		return
	var enabled := is_instance_valid(_walker) and is_instance_valid(_walk_lens) \
		and _walker.is_visible_in_tree() and _walk_lens.current \
		and _walker.global_position.distance_squared_to(global_position) < 16.0
	if not enabled and not _sight_live:
		return
	_sight_live = enabled
	var eye := _walk_lens.global_position if enabled else Vector3.ZERO
	var feet := _walker.global_position if enabled else Vector3.ZERO
	_bench.sight(eye, feet, enabled)
	BENCH.pass_view(_samples, eye, feet, enabled)
	BENCH.pass_view(_cut, eye, feet, enabled)

func _box(at: Vector3, size: Vector3, tilt := 0.0) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var part := CollisionShape3D.new()
	part.position = at
	part.rotation.x = tilt
	part.shape = shape
	contacts.add_child(part)

func _contacts() -> void:
	# The top has a small overhang. Narrow legs leave the space beneath it
	# open, and two sloped shapes follow the roof instead of blocking the room.
	contacts = StaticBody3D.new()
	contacts.name = "WorkshopContacts"
	add_child(contacts)
	_box(TABLE_AT, TABLE_SIZE)
	for x: float in [-0.90, 0.90]:
		for z: float in [-0.54, 0.54]:
			_box(Vector3(x, 0.68, z), Vector3(0.095, 1.36, 0.095))
	for x: float in [-0.63, 0.63]:
		for z: float in [-0.20, 0.19]:
			_box(Vector3(x, 0.23, z), Vector3(0.09, 0.46, 0.13))
	for side: float in [-1.0, 1.0]:
		_box(Vector3(0, 1.55, side * 0.375), Vector3(2.18, 0.10, 0.86), side * 0.403)

func _make_shuttle() -> void:
	var f := FORM.new()
	f.oval(Vector3.ZERO, Vector3(0.091, 0.017, 0.024), Color("b77b45"), Basis.IDENTITY, 18, 9, 0.14)
	# A narrow handle lets Chibi pull the shuttle while its nose travels
	# through the warp. Two collars hold the grip to the carved stem.
	f.path(Vector3(0, 0, 0.014), Vector3(0, 0.003, 0.15), Vector3(0, 0.003, 0.265),
		0.013, 0.009, Color("a76c39"), 10, 8, 0.03)
	f.oval(Vector3(0, 0.003, 0.160), Vector3(0.021, 0.018, 0.095), Color("c48c52"),
		Basis.IDENTITY, 14, 8, 0.07)
	for z: float in [0.105, 0.235]:
		var ring := PackedVector3Array()
		var radii := PackedFloat32Array()
		for j in 13:
			var a := TAU * j / 12.0
			ring.append(Vector3(0.018 * cos(a), 0.003 + 0.016 * sin(a), z))
			radii.append(0.0035)
		f.twig(ring, radii, Color("895535"), 5)
	var finish := ShaderMaterial.new()
	finish.shader = WOOD
	f.finish(_shuttle, "ShuttleWood", finish)
	for colour in WOVEN.DYES:
		var thread := FORM.new()
		var tint: Color = WOVEN.COLOURS[colour][1]
		for turn in 7:
			var x := -0.047 + turn * 0.0155
			var points := PackedVector3Array()
			var widths := PackedFloat32Array()
			for j in 13:
				var a := TAU * j / 12.0
				points.append(Vector3(x + 0.002 * sin(a), 0.018 * cos(a), 0.025 * sin(a)))
				widths.append(0.005)
			thread.twig(points, widths, tint, 6)
		_windings.append(thread.mesh(WOVEN.solid()))
	_wrap.name = "ShuttleThread"
	_wrap.material_override = WOVEN.solid()
	_shuttle.add_child(_wrap)

## A blank record has no player-made panel. Invalid records leave the current
## work untouched, allowing the save owner to reject or recover it.
func restore(record: Dictionary) -> bool:
	var clean := EMPTY.duplicate()
	if not record.is_empty():
		if record.size() != 2:
			return false
		for slot: String in ["rack", "stool"]:
			var value: Variant = record.get(slot)
			if not (value is int or value is float) or not is_finite(float(value)) \
					or float(value) != floorf(float(value)) or value < -1 or value >= WOVEN.CODE_COUNT:
				return false
			clean[slot] = int(value)
	_record = clean
	cancel()
	_sync()
	return true

func record() -> Dictionary:
	return _record.duplicate()

func active() -> bool:
	return _phase != &"idle"

func begin(oak := false, pigments: Array = []) -> bool:
	if active() or not _built:
		return false
	_patterns = 4 if oak else 3
	_dyes = PackedInt32Array([0,1,2])
	for i in PRESSED.size():
		if PRESSED[i] in pigments:
			_dyes.append(i+3)
	_phase = &"choose"
	_pattern = 0
	_colour = 0
	_pass = 0
	_time = 0.0
	_sync()
	return true

func cycle_pattern() -> bool:
	if _phase != &"choose":
		return false
	_pattern = (_pattern + 1) % _patterns
	_sync()
	return true

func cycle_colour() -> bool:
	if _phase != &"choose":
		return false
	_colour = _dyes[(_dyes.find(_colour)+1) % _dyes.size()]
	_sync()
	return true

func pull() -> bool:
	if _phase not in [&"choose", &"ready"]:
		return false
	_phase = &"pull"
	_time = 0.0
	return true

func advance(delta: float) -> void:
	if _phase != &"pull":
		return
	_time = minf(PULL_TIME, _time + maxf(0.0, delta))
	if _time >= PULL_TIME:
		_pass += 1
		_phase = &"finish" if _pass == PASSES else &"ready"
	_sync()

func ready_to_finish() -> bool:
	return _phase == &"finish"

## The caller persists this record in its normal save. A failed save can be
## rolled back with restore(previous_record). Cancelling never changes either slot.
func finish(to_stool: bool) -> Dictionary:
	if not ready_to_finish():
		return {}
	_record["stool" if to_stool else "rack"] = WOVEN.design(_pattern, _colour)
	cancel()
	return record()

func cancel() -> void:
	_phase = &"idle"
	_pass = 0
	_time = 0.0
	_sync()

func _progress() -> float:
	# The last quarter of each stroke moves the shuttle to the next pair
	# of strands, or tucks its nose beneath the final rail.
	var motion := smoothstep(0.0, PULL_TIME * 0.75, _time) if _phase == &"pull" else 0.0
	return clampf((_pass + motion) / float(PASSES), 0.0, 1.0)

func _lane(index: int) -> float:
	return BENCH.FRAME_CENTRE.z + BENCH.FRAME_SCALE * WOVEN.SIZE.y \
		* ((index * 2 + 1) / float(WOVEN.COUNT) - 0.5)

func view() -> Dictionary:
	return {"phase": _phase, "pass": _pass, "pattern": _pattern, "colour": _colour,
		"code": WOVEN.design(_pattern, _colour), "progress": _progress(),
		"dyes": _dyes.duplicate(), "patterns": _patterns,
		"can_finish": ready_to_finish(), "rack": _record.rack, "stool": _record.stool}

func focus_point() -> Vector3:
	return to_global(BENCH.frame_point(0, 0.59, 0))

func step_slide(amount: float) -> void:
	if _bench:
		_bench.step_slide(amount)

func support_point(side: float) -> Vector3:
	# The front rail is bowed very slightly. Rest the other hand on its crest.
	return to_global(BENCH.frame_point(clampf(side, -1.0, 1.0) * 0.215, 0.582, 0.296))

func work_point() -> Vector3:
	# On the far pair of strands the fingers slide towards the end of the
	# carved grip. Follow the oval surface as well as its centreline.
	var far := 1.0 - clampf(inverse_lerp(_lane(0), _lane(PASSES - 1), _shuttle.position.z), 0.0, 1.0)
	var grip := lerpf(0.085, 0.240, far)
	var crown := 0.003 + 0.018 * sqrt(maxf(0.0, 1.0 - pow((grip - 0.160) / 0.095, 2.0))) + 0.004
	return _shuttle.to_global(Vector3(0, crown, grip))

func _sync() -> void:
	if not _built:
		return
	var code := WOVEN.design(_pattern, _colour)
	_work.mesh = WOVEN.mesh_for(code)
	_cut.set_shader_parameter(&"completion", _progress())
	_display.visible = _record.rack >= 0
	if _display.visible:
		_display.mesh = WOVEN.mesh_for(_record.rack)
	_preview.visible = active()
	if _preview.visible:
		_preview.mesh = WOVEN.mesh_for(code)
	if not _windings.is_empty():
		_wrap.mesh = _windings[_colour]
	var progress := _progress()
	var which := mini(PASSES - 1, _pass)
	var travel := 1.0 if _phase == &"finish" else 0.0
	var lane := _lane(which)
	var tuck := 1.0 if _phase == &"finish" else 0.0
	if _phase == &"pull":
		travel = smoothstep(0.0, PULL_TIME * 0.75, _time)
		var settle := smoothstep(PULL_TIME * 0.75, PULL_TIME, _time)
		if which < PASSES - 1:
			lane = lerpf(lane, _lane(which + 1), settle)
		else:
			tuck = settle
	if which % 2:
		travel = 1.0 - travel
	_shuttle.position = Vector3((lerpf(-0.32, 0.32, travel) + 0.045 * tuck) * BENCH.FRAME_SCALE,
		0.616 - 0.020 * tuck, lane + 0.070 * tuck * BENCH.FRAME_SCALE)
	_shuttle.rotation.y = 0.08 * sin(progress * TAU * PASSES)
	_shuttle.rotation.z = 0.40 * tuck
	_sync_seats()

## Place this node at the top centre of an existing seat. The woven insert is
## hidden until the player chooses to take a finished panel home.
func seat_for_stool() -> Node3D:
	var seat := Node3D.new()
	seat.name = "WovenSeat"
	var panel := MeshInstance3D.new()
	panel.name = "Panel"
	panel.material_override = WOVEN.solid()
	seat.add_child(panel)
	var binding := MeshInstance3D.new()
	binding.name = "Binding"
	binding.material_override = WOVEN.solid()
	seat.add_child(binding)
	_seats.append(weakref(seat))
	_sync_seats()
	return seat

func _sync_seats() -> void:
	for i in range(_seats.size() - 1, -1, -1):
		var seat: Node3D = _seats[i].get_ref()
		if not is_instance_valid(seat):
			_seats.remove_at(i)
			continue
		var panel := seat.get_node("Panel") as MeshInstance3D
		var binding := seat.get_node("Binding") as MeshInstance3D
		seat.visible = _record.stool >= 0
		if seat.visible:
			panel.mesh = WOVEN.mounted_for(_record.stool)
			binding.mesh = WOVEN.rim_for(WOVEN.dye_of(_record.stool))

## A freestanding stool, for locations without an existing seat. Its origin
## is the floor, and its rim supports the same insert used in the guest room.
func make_stool() -> Node3D:
	var stool := Node3D.new()
	stool.name = "HazelStool"
	var frame := FORM.new()
	for i in 3:
		var a := TAU * i / 3.0 + 0.41
		var spread := Vector3(cos(a), 0, sin(a))
		var foot := Vector3(spread.x * 0.25, 0.015, spread.z * 0.23)
		var top := Vector3(spread.x * 0.18, 0.390, spread.z * 0.16)
		frame.path(foot, foot.lerp(top, 0.52) + spread * 0.008,
			top, 0.031, 0.024, Color("895535"), 8, 8, 0.04)
	var rim := PackedVector3Array()
	var width := PackedFloat32Array()
	for i in 65:
		var a := TAU * i / 64.0
		rim.append(Vector3(0.212 * cos(a), 0.396 + 0.002 * sin(a * 3.0), 0.191 * sin(a)))
		width.append(0.022)
	frame.twig(rim, width, Color("c48c52"), 9, 0.04, 0.10)
	var finish := ShaderMaterial.new()
	finish.shader = WOOD
	frame.finish(stool, "BoundHazelFrame", finish)
	var seat := seat_for_stool()
	seat.position.y = 0.443
	seat.scale = Vector3(0.76, 0.8, 0.72)
	stool.add_child(seat)
	return stool
