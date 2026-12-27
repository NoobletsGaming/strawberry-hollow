extends Node3D
## Bank-local metres. Build from the cottage lip towards the jump lip.
## No inventory or input authority. Only a complete receipt opens the path.
const LEAF := preload("res://features/hollow/making/windfall.gd")
const LOOM := preload("res://features/hollow/moss/loom.gd")
const CRAFT := preload("res://features/hollow/making/reedwork.gd")
const HOME := Vector3(-1.28,2.20,-27.34)
const BRIAR := Vector3(-0.49,2.20,-27.09)
const END := Vector3(-1.28,2.20,-18.47)
const CROSSED := Vector3(-1.28,2.20,-25.96)
const KNOT_L := Vector3(-1.74,2.27,-26.82)
const KNOT_R := Vector3(-0.82,2.27,-26.82)
const LIP := Vector3(-1.28,2.20,-26.75)
const SPAN := 7.75
const BAY := SPAN / 4.0
const CENTER := LIP + Vector3.BACK * (SPAN*0.5)
const BLUEPRINT := [0,0,0,0]
const SAMPLE := Vector3(-1.28,2.245,-27.012)
const SAMPLE_SCALE := 0.18
const WIDTH := 1.04
const HINGE := Vector3(-0.46,-0.128,0)

signal creak(at: Vector3, strength: float)

var windfall: LEAF
var walkable := false
var surface: StaticBody3D
var bars: StaticBody3D
var _wood: Node3D
var _bearers: MeshInstance3D
var _bays: Array[Node3D] = []
var _cloth: Array[MeshInstance3D] = []
var _seams: Array[MeshInstance3D] = []
var _wraps: Array[MeshInstance3D] = []
var _planks: Array[Mesh] = []
var _stitches: Array[Mesh] = []
var _turns: Array[Mesh] = []
var _pegs: Array[MeshInstance3D] = []
var _plain: Mesh
var _tall: Array[Mesh] = []
var _garland: MeshInstance3D
var _gate: CollisionShape3D
var _ropes: Array[CollisionShape3D] = []
var _deck: Array = []
var _lacing := 0
var _placed := 0
var _knots := 0
var _supplied := false
var _piece := -1
var _progress := 0.0
var _clock := 0.0
var _cool := 0.0
var _impulse := 0.0
var _age := 10.0
var _strike := 0.0
var _last := Vector3.INF
var _stride := 0.0


static func anchor(piece: int) -> Vector3:
	if piece >= 0 and piece < 4:
		return LIP + Vector3.BACK * (BAY*(piece+0.5))
	if piece == 4:
		return KNOT_L
	return KNOT_R if piece == 5 else Vector3.INF


static func sample_point(piece: int) -> Vector3:
	var point := anchor(piece)
	if not point.is_finite():
		return Vector3.INF
	return SAMPLE + Basis(Vector3.UP,PI*0.5)*(point-CENTER)*SAMPLE_SCALE


static func _range_ok(n: Variant, limit: int) -> bool:
	return (n is int or n is float) and n >= 0 and n <= limit and n == floorf(n)


static func _valid(plan: Dictionary) -> bool:
	if not (plan.get("supplied") is bool) or not (plan.get("deck") is Array) or plan.deck.size() != 4:
		return false
	if not _range_ok(plan.get("lacing"),1) or not _range_ok(plan.get("placed"),4) \
			or not _range_ok(plan.get("knots"),2):
		return false
	for panel in plan.deck:
		if not _range_ok(panel,1):
			return false
	return (plan.supplied or plan.placed == 0) and (plan.knots == 0 or plan.placed == 4)


func _shape(body: StaticBody3D, where: Vector3, size: Vector3) -> CollisionShape3D:
	var shape := BoxShape3D.new()
	shape.size = size
	var box := CollisionShape3D.new()
	box.shape = shape
	box.position = where
	box.disabled = true
	body.add_child(box)
	return box


func setup() -> void:
	reset()
	_wood = Node3D.new()
	_wood.name = "HazelAndRush"
	add_child(_wood)
	_wood.hide()
	surface = StaticBody3D.new()
	surface.name = "FinishedDeck"
	surface.collision_layer = 0
	surface.collision_mask = 0
	add_child(surface)
	_gate = _shape(surface,CENTER + Vector3.DOWN*0.059,Vector3(WIDTH,0.118,SPAN))
	bars = StaticBody3D.new()
	bars.name = "KnottedOff"
	bars.collision_layer = 0
	bars.collision_mask = 0
	add_child(bars)
	bars.hide()
	for z: float in [0.021,SPAN-0.021]:
		_ropes.append(_shape(bars,LIP+Vector3(0,0.301,z),Vector3(0.96,0.078,0.054)))


func _take(m: LOOM) -> Mesh:
	var piece := m.piece(_wood,"Pattern")
	var mesh := piece.mesh
	piece.free()
	return mesh


func _craft() -> void:
	# Allocate the kit on first work only. Changing a design or revisiting
	# the bank reuses these surfaces, including all four identical ties.
	var m := LOOM.new()
	CRAFT.bearers(m,SPAN)
	_bearers = m.piece(_wood,"SplitHazel")
	CRAFT.wood(m,BAY)
	_planks.append(_take(m))
	CRAFT.reeds(m,BAY)
	_planks.append(_take(m))
	for style in 2:
		CRAFT.selvedge(m,BAY,style)
		_stitches.append(_take(m))
		for turn in 3:
			CRAFT.knot(m,style,turn)
			_turns.append(_take(m))
	for i in 4:
		var bay := Node3D.new()
		_wood.add_child(bay)
		bay.name = "Leaf%d" % (i+1)
		_bays.append(bay)
		var sheet := MeshInstance3D.new()
		bay.add_child(sheet)
		_cloth.append(sheet)
		var edge := MeshInstance3D.new()
		bay.add_child(edge)
		_seams.append(edge)
	# Cast the two raised cords and their pegs as one piece so the
	# bright rim stays attached while the hazel comes down over it.
	CRAFT.peg(m)
	_plain = _take(m)
	for mark in [KNOT_L,KNOT_R]:
		var side := -1.0 if mark == KNOT_L else 1.0
		for bend in 4:
			var f := float(bend)/4.0
			var arc := Basis(Vector3.BACK,-side*0.48) * Basis(Vector3.RIGHT,f*1.20)
			var up := arc.y * (1.0-0.89*f)
			var eye := up*0.248 + Vector3.UP*0.027
			CRAFT.peg(m)
			for k in [-1.0,1.0]:
				m.loop(eye+arc.z*(0.014*k),arc.x*(0.151-0.096*f),up*0.195,
					0.024-0.009*f,"ffe48c" if k > 0.0 else "e68c2c")
			m.cord([up*0.096,Vector3.ZERO,Vector3(0.039*side,-0.061,-0.033)],
				[0.022,0.025,0.016],"fab836",7)
			m.loop(Vector3.UP*0.018,Vector3.RIGHT*0.055,Vector3.BACK*0.055,0.013,"ffcc59")
			_tall.append(_take(m))
		var peg := MeshInstance3D.new()
		peg.mesh = _plain
		peg.position = mark
		_wood.add_child(peg)
		_pegs.append(peg)
		for turn in 3:
			var stitch := MeshInstance3D.new()
			peg.add_child(stitch)
			_wraps.append(stitch)
	CRAFT.cordon(m)
	var flax := _take(m)
	for shape in _ropes:
		var flags := MeshInstance3D.new()
		flags.mesh = flax
		flags.position = shape.position - Vector3.UP*0.301
		bars.add_child(flags)
		if shape == _ropes[0]:
			_garland = flags


func carry_loops(held: bool, fold := 0.0) -> void:
	if _supplied or not is_instance_valid(_bearers):
		return
	_wood.visible = held
	_bearers.visible = not held
	for bay in _bays:
		bay.hide()
	for wrap in _wraps:
		wrap.hide()
	var bend := clampi(roundi(fold*4.0),0,4)
	for i in _pegs.size():
		_pegs[i].mesh = _tall[4*i+bend] if held and bend < 4 else _plain


func _colliders() -> void:
	var blocked := _supplied and not walkable
	bars.visible = blocked
	# An inactive body has no layers even during a deferred shape change.
	# There is no box under the span while its far edge is still swinging.
	bars.collision_layer = 1 if blocked else 0
	surface.collision_layer = 1 if walkable else 0
	_gate.set_deferred("disabled",not walkable)
	for rope in _ropes:
		rope.set_deferred("disabled",not blocked)


## Expected receipt: supplied, deck[4] (0 planks, 1 reed), lacing (0 gold,
## 1 red), placed 0..4 and knots 0..2. Unfamiliar data cannot open a bridge.
func sync(plan: Dictionary) -> bool:
	if not is_instance_valid(_wood):
		return false
	var ok := plan.is_empty() or _valid(plan)
	var was := walkable
	_supplied = ok and not plan.is_empty() and plan.supplied
	_placed = int(plan.placed) if _supplied else 0
	_knots = int(plan.knots) if _supplied else 0
	_lacing = int(plan.lacing) if _supplied else 0
	_deck = plan.deck.duplicate() if _supplied else BLUEPRINT.duplicate()
	walkable = _supplied and _placed == 4 and _knots == 2
	if walkable and not was:
		windfall = LEAF.new()
		windfall.name = "Aloft"
		add_child(windfall)
		windfall.setup(LIP,SPAN,WIDTH,KNOT_L)
	elif not walkable and is_instance_valid(windfall):
		windfall.free()
		windfall = null
	if not walkable or not was:
		_last = Vector3.INF
		_stride = 0.0
		_age = 10.0
	if _supplied and not is_instance_valid(_bearers):
		_craft()
	_wood.transform = Transform3D.IDENTITY
	for peg in _pegs:
		peg.mesh = _plain
	_wood.visible = _supplied
	_colliders()
	work(-1,0.0)
	return ok


## Unpaid design. Turn the same four surfaces across Chibi's knees at
## model scale. No colliders, changes to receipts or full-size ghost floor.
## sync(current_receipt) clears it even if she simply walks away.
func preview(deck: Array, lacing: int) -> bool:
	if not is_instance_valid(_wood) or _supplied or deck.size() != 4 or lacing not in [0,1]:
		return false
	for choice in deck:
		if not _range_ok(choice,1):
			return false
	if not is_instance_valid(_bearers):
		_craft()
	for peg in _pegs:
		peg.mesh = _plain
	var across := Basis(Vector3.UP,PI*0.5).scaled(Vector3.ONE*SAMPLE_SCALE)
	_wood.transform = Transform3D(across,SAMPLE-across*CENTER)
	_bearers.transform = Transform3D(Basis.IDENTITY,CENTER)
	for i in 4:
		_bays[i].transform = Transform3D(Basis.IDENTITY,anchor(i))
		_cloth[i].mesh = _planks[int(deck[i])]
		_seams[i].mesh = _stitches[lacing]
		_bays[i].show()
	for i in 6:
		_wraps[i].mesh = _turns[lacing*3+i%3]
		_wraps[i].scale = Vector3.ONE
		_wraps[i].show()
	_wood.show()
	return true


## Preview or animate only the next operation. Neither a preview nor 100%
## hand motion commits anything. An optional sample chooses a different
## surface on that preview only. work(-1,0) restores the receipt.
func work(piece: int, progress: float, sample := -1, lower := 0.0) -> void:
	if not _supplied:
		return
	# Fold the leaves away from the tying hand. The barrier itself
	# remains in place until the second knot is recorded. Releasing
	# or interrupting the work stands the warning upright again.
	var dipping := piece == 5 and _placed == 4 and _knots == 1
	_garland.rotation.x = 1.51*clampf(lower,0.0,1.0) if dipping else 0.0
	var upcoming := _placed + _knots
	_piece = piece if upcoming < 6 and piece == upcoming else -1
	_progress = clampf(progress,0.0,1.0) if _piece >= 0 and is_finite(progress) else 0.0
	var preview := sample if sample in [0,1] and _piece >= 0 and _piece < 4 else -1
	for i in 4:
		var kind := preview if i == _piece and preview >= 0 else int(_deck[i])
		_cloth[i].mesh = _planks[kind]
		_seams[i].mesh = _stitches[_lacing]
		_bays[i].visible = i < _placed or (i == _piece and _progress > 0.0)
	for i in 6:
		var tied := clampf(_knots*3.0+(_progress*3.0 if _piece >= 4 else 0.0)-i,0.0,1.0)
		var wrap := _wraps[i]
		wrap.visible = tied > 0.0
		wrap.mesh = _turns[_lacing*3 + i%3]
		wrap.scale = Vector3.ONE*maxf(0.001,smoothstep(0.0,1.0,tied))
	_drape()


func _drape() -> void:
	# The near edge is hinged to the western runner. Pull the first turn
	# snug and the mat still rocks. Tuck the second and both sides settle.
	var ties := _knots + (_progress if _piece >= 4 else 0.0)
	var loose := 1.0-smoothstep(0.0,2.0,ties)
	var tip := -loose*(0.69 + 0.044*sin(2.34*_clock))
	var turn := Basis(Vector3.BACK,tip)
	var hinge := HINGE - turn*HINGE
	_bearers.transform = Transform3D(turn,CENTER+hinge)
	for i in 4:
		var bay := _bays[i]
		if not bay.visible:
			continue
		var center := anchor(i)
		var unfurl := smoothstep(0.0,1.0,_progress) if i == _piece else 1.0
		var panel := turn
		var dip := 0.0
		if walkable:
			var wave := _age - absf(center.z-_strike)/7.6
			if wave >= 0.0 and wave < 1.1:
				var pulse := _impulse*sin(wave*17.0)*exp(-4.3*wave)
				dip = -0.014*pulse
				panel = Basis(Vector3.RIGHT,0.006*pulse)
		elif i == _piece:
			# Unroll along the runners. The growing edge rises, the foot
			# already on the stringer stays fixed in the worker's hands.
			var fold := 0.29*sin(PI*unfurl)
			panel = turn*Basis(Vector3.RIGHT,-fold)
			var edge := Vector3.BACK*(0.5*BAY)
			center += panel * (edge*unfurl) - turn*edge
		bay.transform = Transform3D(panel.scaled_local(Vector3(1,1,maxf(0.002,unfurl))),
				center + hinge + Vector3.UP*dip)


## Also available to the actor testing the first tread. Keep the ripple
## entirely in the fibre layer. A stepped-on board never launches a body.
func step(at: Vector3, strength := 1.0) -> void:
	if not walkable or not _over(at) or not is_finite(strength):
		return
	_strike = at.z
	_impulse = clampf(strength,0.0,1.3)
	_age = 0.0
	if _cool <= 0.0 and _impulse > 0.2:
		_cool = 0.64
		creak.emit(at,_impulse)


static func _over(p: Vector3) -> bool:
	return p.is_finite() and absf(p.x-LIP.x) <= WIDTH*0.5 and absf(p.y-LIP.y) < 0.13 \
		and p.z >= LIP.z and p.z <= LIP.z+SPAN


func advance(delta: float, feet: Vector3, grounded: bool) -> void:
	if not _supplied or delta <= 0.0 or not is_finite(delta):
		return
	if walkable:
		windfall.advance(delta)
	_clock += delta
	_cool -= delta
	_age += delta
	if walkable and grounded and _over(feet):
		if _last.is_finite():
			var travel := feet.distance_to(_last)
			_stride += minf(travel,0.45)
			if _stride >= 0.72:
				_stride -= 0.72
				step(feet,clampf(travel/maxf(delta,0.001)*0.24,0.32,1.0))
		else:
			_stride = 0.0
			step(feet)
		_last = feet
	else:
		_last = Vector3.INF
	_drape()


func reset() -> void:
	for node in [surface,bars,_wood,windfall]:
		if is_instance_valid(node):
			node.free()
	windfall = null
	surface = null
	bars = null
	_wood = null
	_bearers = null
	_gate = null
	_ropes.clear()
	_bays.clear()
	_cloth.clear()
	_seams.clear()
	_wraps.clear()
	_turns.clear()
	_garland = null
	_pegs.clear()
	_plain = null
	_tall.clear()
	_planks.clear()
	_stitches.clear()
	_supplied = false
	walkable = false
	_age = 10.0
	_cool = 0.0
	_clock = 0.0
	_last = Vector3.INF
