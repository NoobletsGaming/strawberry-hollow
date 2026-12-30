extends RefCounted
## A taller, sheltering edge around the stream. Each shape starts at a real
## trunk or bank. The open centres of the two paths catch the morning sun.
const M := preload("res://features/hollow/glen/land/reach_map.gd")
const S := preload("res://features/hollow/glen/land/sculpt.gd")
const L := preload("res://features/hollow/glen/land/greenhouse_growth.gd")
const CROWN := preload("res://features/hollow/glen/land/rain_canopy_clover.gd")
const DARK := Color("648835")
const LIGHT := Color("a9c63a")
const RIVER_FLOWERS := preload("res://features/hollow/glen/land/river_flowers.gd")
const SHOAL_FLOWERS := preload("res://features/hollow/glen/land/shore_blossoms.gd")
const REED_BANK := preload("res://features/hollow/glen/land/reed_bank.gd")
const RAIN_WOOD := preload("res://features/hollow/glen/land/rain_wood.gd")
const EDGE := [Vector2(69,-49), Vector2(75,-48.5), Vector2(80,-49.9),Vector2(87,-49),
	Vector2(92,-48.3),Vector2(100,-47.8),Vector2(100.4,-42.5),Vector2(99.5,-36.2),
	Vector2(99.8,-31.1),Vector2(98.2,-24.3),Vector2(93.2,-24.4),Vector2(87.9,-23),
	Vector2(81.4,-23.5),Vector2(76.7,-23.8),Vector2(71.4,-24.3),Vector2(67.4,-26.1)]
var _rng := RandomNumberGenerator.new()
var _edge: Array[Transform3D] = []
var _canopy: Array[Transform3D] = []
var _thicket: Array[Transform3D] = []
var _fronds: Array[Transform3D] = []
var _stalks: Array[Transform3D] = []
var _moss: Array[Transform3D] = []
var _blossoms: Array[Transform3D] = []
var _banks := preload("res://features/hollow/glen/land/stream_dressing.gd").new()
var _grass: Array[Transform3D] = []
var _step := 0
var count := 0

func _scale(low: float, high: float) -> float:
	return _rng.randf_range(low,high)

func _frame(p: Vector2, size: float, offset := -.046, long := 1.0, tall := 1.0) -> Transform3D:
	var base := Vector3(p.x,M.terrain(p)+offset,p.y)
	return Transform3D(Basis(Vector3.UP,_scale(0.0,TAU)).scaled_local(Vector3(size*long,size*tall,size)),base)

func _dots(out: Array[Transform3D], place: Transform3D, centre: Vector3, n: int, size: float) -> void:
	for j in n:
		var a := 2.39996*j+place.origin.x
		var at := centre+Vector3(cos(a),sin(a*2.0)*.35,sin(a))*size*.57
		var b := Basis(Vector3.UP,a)*_scale(.67,1.04)*size
		out.append(place * Transform3D(b,at))

## Move only the old eastern forest edge beyond the new walk. Preserve each
## instance's rotation, scale and depth in the soil, and the random sequence.
func _move_rain_edge(items: Array[Transform3D]) -> void:
	for i in items.size():
		var frame := items[i]
		var p := Vector2(frame.origin.x, frame.origin.z)
		if p.x < M.RAIN_JOIN_X + 0.20 or p.y < M.RAIN_Z_MIN - 0.5 or p.y > M.RAIN_Z_MAX + 0.5:
			continue
		var q := p + Vector2(14.7, 0.0)
		frame.origin += Vector3(14.7, M.terrain(q) - M.terrain(p), 0.0)
		items[i] = frame

func _rise() -> void:
	_rng.seed = 55271
	# Lower stools follow the bends of the stream. The second rank of
	# trees varies in size and height so no level skyline remains.
	for i in EDGE.size():
		var a: Vector2 = EDGE[i]
		var b: Vector2 = EDGE[(i+1)%EDGE.size()]
		var away := (a-Vector2(84,-36)).normalized()
		var frame := _frame(a+away*.62,_scale(1.07,1.63),-.45,1.0,_scale(.82,1.18))
		_edge.append(frame)
		if i < EDGE.size()-1:
			var back := a.lerp(b,.53) + away*_scale(3.25,5.58)
			_edge.append(_frame(back,_scale(1.28,2.19),-.64))
			for j in 6:
				var p := a.lerp(b,float(j)/6.0)+away*_scale(-.19,1.7)
				_thicket.append(_frame(p,_scale(1.35,2.5),-.15,1.28,_scale(.67,1.24)))
				_stalks.append(_frame(p+away*_scale(.05,1.4),_scale(1.24,2.95)))
				_fronds.append(_frame(p-away*_scale(.21,.59),_scale(.63,1.37)))
				var q := p-away*_scale(.2,.71)
				if q.x < 68.4 or q.x > 97.94 or q.y < -47.34 or q.y > -25.4:
					_moss.append(_frame(q,_scale(.95,1.64),-.08,1.37,1.4))
	# The old eastern edge moves out of the new glade before its crowns are
	# generated, keeping the branches and their leaves together.
	for edge_group: Array[Transform3D] in [_edge, _thicket, _stalks, _fronds, _moss]:
		_move_rain_edge(edge_group)
	# The maple crowns and the arched woodland share one leaf mesh.
	for tree: Vector2 in M.TREES:
		var here := _frame(tree,1.0)
		_dots(_canopy,here,Vector3(.2,7.6,.15),5,2.61)
		_dots(_canopy,here,Vector3(.2,9.42,.05),3,3.18)
	for frame in _edge:
		_dots(_canopy,frame,Vector3(.85,5.24,0),4,2.56)
		_dots(_canopy,frame,Vector3(-.25,7.34,.0),3,2.66)
	# The roots and two giant leaves frame the entrance from the frog pool.
	for p: Vector2 in [Vector2(69.1,-37.6),Vector2(70.65,-33.65),Vector2(73.15,-38.48),
			Vector2(75.15,-34.95),Vector2(78.95,-35.27),Vector2(79.48,-41.64),
			Vector2(85.93,-39.8),Vector2(86.22,-34.15), Vector2(89.64,-42.75),
			Vector2(86.79,-27.55),Vector2(78.41,-27.52),Vector2(92.77,-35.59)]:
		_stalks.append(_frame(p,_scale(1.43,2.06),-.03))

func _open(p: Vector2, margin: float) -> bool:
	if p.x < 68.75 or p.x > 97.55 or p.y < M.Z_MIN or p.y > M.Z_MAX:
		return false
	if absf(p.x-M.stream_x(p.y)) < M.stream_width(p.y)+.72:
		return false
	if p.distance_to(Vector2(76,-40)) < 1.28+margin or p.distance_to(Vector2(71.1,-42.95)) < 1.6+margin:
		return false
	if p.distance_to(Vector2(91.8,-39.4)) < 2.1+margin or p.distance_to(Vector2(78.5,-33.25)) < 1.05+margin:
		return false
	for z: float in M.BRIDGE_Z:
		if absf(p.y-z) < 1.38+margin and absf(p.x-M.stream_x(p.y)) < 3.05+margin:
			return false
	for q: Vector2 in M.PLOTS:
		if p.distance_to(q) < 1.8+margin:
			return false
	for q: Vector2 in M.VIEWS:
		if p.distance_to(q) < .76+margin:
			return false
	return true

func _patches() -> void:
	for j in 26:
		var p := Vector2(_scale(68.8,97.5),_scale(M.Z_MIN,M.Z_MAX))
		if not _open(p,.02):
			continue
		var d := M.trail_distance(p)
		if d < .61:
			continue
		var size := _scale(.48,1.32) * smoothstep(.50,1.42,d)
		if j % 2 == 0 and size > .22:
			_moss.append(_frame(p,size*.48,-.043,1.24,.72))
		for k in _rng.randi_range(5,10):
			var a := k*2.39996+p.x
			var q := p + Vector2(cos(a),sin(a))*_scale(.045,.65)
			if not _open(q,.0):
				continue
			_grass.append(_frame(q,_scale(.28,1.43),-.026))
			if size < .21:
				continue
			if k == 0 and j % 4 == 0:
				_fronds.append(_frame(q,size*_scale(.32,.73),-.028))
			elif k == 1 and j % 3 != 2:
				_blossoms.append(_frame(q,maxf(.49,size*_scale(.63,1.14)),-.02))
			elif k == 3:
				_thicket.append(_frame(q,size*_scale(.29,.58),-.04))

func _batch(host: Node3D, label: String, mesh: ArrayMesh, transforms: Array[Transform3D], distance := 0.0) -> void:
	if transforms.is_empty():
		return
	# A forest-wide MultiMesh submits every leaf, even when only a single
	# fern is in view. Keep shared mesh resources and cull by small groves.
	if transforms.size() < 90:
		_pile(host,label,mesh,transforms,distance)
		return
	var regions := {}
	for at in transforms:
		var tile := Vector2i(floori((at.origin.x-67)/11),floori((at.origin.z+50)/10))
		if not regions.has(tile):
			var part: Array[Transform3D] = []
			regions[tile] = part
		regions[tile].append(at)
	for tile: Vector2i in regions:
		_pile(host,label,mesh,regions[tile],distance)

func _pile(host: Node3D, label: String, mesh: ArrayMesh, transforms: Array[Transform3D], distance: float) -> void:
	# Preserve the random sequence and all other districts. Remove only the
	# handful of tall blades under the ferry lens at this bank.
	if label.begins_with("FineGrass") or label.begins_with("Underwood") or label.begins_with("Hillock"):
		var kept: Array[Transform3D] = []
		for at: Transform3D in transforms:
			var p := Vector2(at.origin.x, at.origin.z)
			if label.begins_with("Hillock"):
				if not REED_BANK._near_tie(p, 0.80):
					kept.append(at)
			elif not REED_BANK.lens_near(p, 0.72 if label.begins_with("FineGrass") else 0.90):
				kept.append(at)
		transforms = kept
		if transforms.is_empty():
			return
	var pile := MultiMesh.new()
	pile.transform_format = MultiMesh.TRANSFORM_3D
	pile.mesh = mesh
	pile.instance_count = transforms.size()
	for j in transforms.size():
		pile.set_instance_transform(j,transforms[j])
	var draws := MultiMeshInstance3D.new()
	draws.name = label
	draws.set_meta(&"surface",label)
	draws.multimesh = pile
	draws.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if distance > 0:
		draws.visibility_range_end = distance
		draws.visibility_range_end_margin = 1.4
	host.add_child(draws)
	count += draws.multimesh.instance_count

func _draw(host: Node3D, s: S, label: String, places: Array[Transform3D], distance := .0) -> void:
	if s.wood.count:
		_batch(host,label+"Wood",s.wood.finish(host._bark),places,distance)
	if s.herbs.count:
		_batch(host,label+"Buds",s.herbs.finish(host._paint),places,distance)
	if s.foliage.count:
		_batch(host,label+"Leaves",s.foliage.finish(host._leaf),places,distance)
	if s.stone.count:
		_batch(host,label+"Stone",s.stone.finish(host._stone),places,distance)
	if s.moss.count:
		_batch(host,label+"Velvet",s.moss.finish(host._moss),places,distance)

func _bole(s: S) -> void:
	s.tube(s.wood,[Vector3(0,-.43,0),Vector3(.08,1.05,0),Vector3(-.23,3.71,.43),
		Vector3(.84,5.11,.31),Vector3(-.29,7.74,.02)],
		[1.31,.79,.61,.43,.11],Color.WHITE,11,4,.19,2.35)
	for j in 5:
		var a := j*2.4
		var d := Vector3(cos(a),0,sin(a))
		s.tube(s.wood,[Vector3.UP*1.22,d*1.18+Vector3.UP*.30,d*2.38-Vector3.UP*.05],
			[.38,.25,.022],Color.WHITE,8,3,.15)
		s.tube(s.wood,[Vector3(-.07,3.42+.13*j,.29),d*1.35+Vector3.UP*(4.37+j*.31),
			d*2.3+Vector3.UP*(5.42+j*.22)],[.35,.20,.05],Color.WHITE,8,4,.15)
		for k in 3:
			var p := d*(.77+.17*k)+Vector3.UP*(.62-k*.10)
			s.cushion(p,Vector2(.21,.25),.21,a+k)
			if k == 0:
				s.mushroom(p,.23,a)

func _sprout(s: S, tall: bool) -> void:
	var lime := LIGHT.srgb_to_linear()
	var jade := DARK.srgb_to_linear()
	for j in (4 if tall else 3):
		var a := 2.4*j
		var at := Vector3(cos(a),0,sin(a))*.17
		if tall:
			at.y = .087*j-.02
		L.spray(s,at,.48 if tall else .33,a,jade.lerp(lime,.16+.13*j))
	if tall:
		s.crown(Vector3(0,.18,0),Vector3(.59,.33,.51),.46)
	else:
		L.clover(s,Vector3.ZERO,.51,2.05,jade.lerp(lime,.48))

## Spread the permanent scenery over the approach, before the hill appears.
func prepare(host: Node3D) -> bool:
	var step := _step
	_step += 1
	if step == 0:
		_rise()
	elif step == 1:
		if not _banks.prepare(host):
			_step -= 1
			return false
	elif step < 24:
		_patches()
	else:
		var s := S.new()
		var green := DARK.lerp(LIGHT,.36).srgb_to_linear()
		match step:
			24:
				_bole(s)
				_draw(host,s,"Willow",_edge)
			25:
				_sprout(s,true)
				_draw(host,s,"RiverCrown",_canopy)
			26:
				_sprout(s,false)
				_draw(host,s,"Underwood",_thicket)
			27:
				CROWN.append(s,Vector3.ZERO,1.0,.2,green)
				var leaf := CROWN.material()
				# Keep the dedicated leaf material in the existing seasonal update.
				host._hearts.append(leaf)
				if s.herbs.count:
					_batch(host,"CanopyCloverBuds",s.herbs.finish(host._paint),_stalks)
				if s.foliage.count:
					_batch(host,"CanopyCloverLeaves",s.foliage.finish(leaf),_stalks)
			28:
				s.fern(Vector3.ZERO,1.0,1.69,green)
				_draw(host,s,"NewFrond",_fronds,40.0)
			29:
				for i in 4:
					var a := i*2.4
					s.cushion(Vector3(cos(a)*.28,.0,sin(a)*.28),Vector2(.62,.52),.22+.14*sin(a),a)
				_draw(host,s,"Hillock",_moss)
			30:
				var upright: Array[Transform3D] = []
				for flower: Transform3D in _blossoms:
					if not SHOAL_FLOWERS.replaces(Vector2(flower.origin.x,flower.origin.z)):
						upright.append(flower)
				count += RIVER_FLOWERS.mount(host,upright,40.0)
			31:
				for j in 5:
					var a := j*2.4
					var p := Vector3(cos(a)*.09,0,sin(a)*.07)
					s.tuft(p,.145+.025*cos(a),a,green.lerp(LIGHT.srgb_to_linear(),.20*j))
				_draw(host,s,"FineGrass",_grass,34.0)
			32:
				RAIN_WOOD.mount(host)
			_:
				return true
	return false
