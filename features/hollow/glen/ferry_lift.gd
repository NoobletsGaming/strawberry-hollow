extends RefCounted
## Temporary models, never an inventory. The saved pot stays where it was
## until every lowering motion finishes. Cancelling reveals the originals.
const ROOT := preload("res://features/hollow/glen/blooms/root_transfer.gd")
const G := preload("res://features/hollow/glen/garden.gd")
const F := G.FERRY
var yard: Node3D
var roots: Array[ROOT] = []
var hoist := preload("res://features/hollow/glen/blooms/reed_hoist.gd").new()
var _bank := Transform3D.IDENTITY
var _holders: Array[Transform3D] = []
var _draw_back := .0
var _to_boat := false
var _offset := 0
var _count := 0
var _soil := Transform3D.IDENTITY
var _destination := Vector3.INF
var _active := false
var _field := false
var _side := 0

func setup(host: Node3D) -> void:
	yard = host
	yard.add_child(hoist)
	hoist.hide()

func _place(index: int, p: Dictionary, d: Dictionary) -> void:
	while roots.size() <= index:
		var moving := ROOT.new()
		moving.name = "OnTheWay%d" % roots.size()
		yard.add_child(moving)
		roots.append(moving)
	var amount := G.growth({"age":F.age(p,d.minute)})
	roots[index].start(G.BOOK.looks(p.code,p.tag,false),amount,G.season(d))

func finish(slipped := false) -> void:
	if slipped and not _holders.is_empty():
		_draw_back = .36
	else:
		_draw_back = .0
		_holders.clear()
		hoist.finish()
	for model in roots:
		model.end()
	if _active and not _field:
		for i in yard.boat.pot_count():
			yard.boat.pot_node(i).show()
			yard.cargo[i].show()
		yard._minute = -1
		yard.glen._dirty = true
	_active = false
	_field = false
	_count = 0

func relax(delta: float) -> void:
	if _draw_back > .0:
		_draw_back = maxf(_draw_back - delta,.0)
		hoist.pose(_bank,_holders,smoothstep(.0,.36,_draw_back))
		if _draw_back <= .0:
			_holders.clear()

func begin_field(d: Dictionary, soil: Vector3) -> void:
	finish()
	if not F.carrying(d):
		return
	_active = true
	_field = true
	_place(0,d.ferry.tray[0],d)
	roots[0].pot_scales(.30,.30)
	_destination = yard.glen.to_global(soil+Vector3.UP*.052)
	_soil = yard.yoke.global_transform*yard.yoke.plant_mount(0)

func plant(delta: float, work: Node3D, d: Dictionary) -> void:
	if not _active or not _field:
		return
	var p: float = work.progress
	var target: Vector3 = work._seed.global_position if work._seed.visible else work.to_global(work._hand())
	work._seed.hide()
	if p >= work.CONTACT[&"plant"] or not work.active:
		finish()
		return
	var hand := _soil
	hand.origin = _soil.origin.lerp(target+Vector3.UP*.024,smoothstep(.0,.2,p))
	var earth := Transform3D(Basis.from_scale(Vector3.ONE*.46),_destination)
	var tip := inverse_lerp(.35,.54,p)
	roots[0].pose(delta,G.hour(d),hand,earth,tip,true,false)

func begin_boat(d: Dictionary, loading: bool, side: int) -> void:
	finish()
	_field = false
	_to_boat = loading
	_side = side
	var f: Dictionary = d.ferry
	var moving: Array = f.tray if loading else f.aboard
	_offset = f.aboard.size() if loading else 0
	_count = moving.size()
	if _count == 0 or _count+_offset > F.MAX_POTS:
		return
	_active = true
	for i in _count:
		_place(i,moving[i],d)
		roots[i].pot_scales(.30 if loading else 1.0,1.0 if loading else .30)

func required_pots() -> int:
	return _count+_offset if _active and not _field else 0

func aboard(delta: float, phase: float, d: Dictionary) -> bool:
	if not _active or _field:
		return false
	var boat: Node3D = yard.boat
	if boat.pot_count() != _count+_offset:
		boat.setup(_count+_offset)
		for i in _offset:
			yard.cargo[i].transform = boat.plant_mount(i)
	var bank: Transform3D = yard.glen.global_transform * yard.LANE.shore_pose(_side)
	_bank = bank
	_holders.clear()
	var completed := true
	for i in _count:
		var spot := i+_offset
		var berth: Transform3D = boat.global_transform * boat.plant_mount(spot)
		var x := .0 if _count == 1 else (.106 if i == 0 else -.106)
		var shore := bank * Transform3D(Basis(Vector3.UP,PI)*Basis.from_scale(Vector3.ONE*.26),Vector3(x,.54,-.32))
		var amount := clampf((phase-float(i)*.20)/.79,.0,1.0)
		if amount < 1.0:
			completed = false
		boat.pot_node(spot).hide()
		yard.cargo[spot].hide()
		var first := shore if _to_boat else berth
		var last := berth if _to_boat else shore
		roots[i].pose(delta,G.hour(d),first,last,amount,true,true)
		_holders.append(roots[i].pot_frame())
	hoist.pose(bank,_holders,1.0)
	return completed
