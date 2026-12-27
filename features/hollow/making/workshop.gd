extends RefCounted
## One paid ordinary crossing. The small things travel in the satchel.
## A hazel bundle belongs to one live trip from the heap to the bank.
const ORDER := preload("res://features/hollow/making/receipt.gd")
const BLUEPRINT := ORDER.BLUEPRINT
const CARE := &"hollow_care"
const STREAM := preload("res://features/hollow/creek/bank.gd")

var _garden
var _world: SimWorld
var _rounds: WeakRef
var _id := 0
var _ticket: RefCounted
var _design := {}
var _previous := {}


func bind(garden: Node) -> bool:
	_garden = garden
	_world = garden._world
	# A real, validated creek root is also one seed from the same packet.
	# Check the durable debit on reload, even on a visit without a bridge.
	var shelf := STREAM.root(_world)
	if shelf<0 or (shelf>0 and (garden._meadow<=0 or _world.get_field(shelf,STREAM.KEY,&"home")!=garden._meadow)):
		return false
	var rows := _world.query([ORDER.KEY])
	if rows.is_empty():
		return not _world.has_happened(ORDER.KEY) and (shelf==0 or _stock(garden,ORDER.EMPTY,shelf))
	if rows.size() != 1 or not _world.has_happened(ORDER.KEY) or not _world.has_happened(CARE) \
			or _world.query([CARE]) != rows:
		return false
	_id = rows[0]
	var row := _read()
	if row.is_empty():
		return false
	return _stock(garden,row,shelf)


func _stock(garden: Node, row: Dictionary, shelf: int) -> bool:
	# Pods supply three seeds and one bundle together. Use durable sowing
	# marks even if a species was set aside or its flower moved beds.
	var harvests := 0
	if garden._meadow:
		var seeds := int(garden._field(&"seeds"))+int(shelf>0)
		for site in garden.SITES:
			seeds += int(_world.has_happened(site))
		harvests = int(garden._field(&"material")) + int(garden._field(&"built") >= 0) + int(row.reeds_paid)
		if seeds != harvests * 3:
			return false
	elif row.reeds_paid != 0:
		return false
	# Without a heap cut, each cord must come from a distinct harvest.
	return row.cut >= 0 or row.collected <= harvests


func attach(rounds: RefCounted) -> void:
	_rounds = weakref(rounds)
	_id = rounds._id
	if not _garden.changed.is_connected(_saved):
		_garden.changed.connect(_saved)


func _saved() -> void:
	if not _garden._dirty:
		_previous = {}


func _bound() -> bool:
	if not is_instance_valid(_garden) or not _garden._owns() or _garden._world != _world or not _rounds:
		return false
	var rounds = _rounds.get_ref()
	return rounds != null and rounds._bound() and rounds._garden == _garden and rounds._world == _world \
		and rounds._id == _id and _id > 0 and _world.has_component(_id,CARE)


func _read() -> Dictionary:
	if not _world.has_component(_id,ORDER.KEY):
		return {} if _world.has_happened(ORDER.KEY) else ORDER.EMPTY.duplicate()
	if not _world.has_happened(ORDER.KEY):
		return {}
	return ORDER.decode(_world.get_component(_id,ORDER.KEY),_world.tick)


func state() -> Dictionary:
	if not _bound():
		return {}
	if _garden._dirty and not _previous.is_empty():
		return _previous.duplicate(true)
	var row := _read()
	if row.is_empty():
		return {}
	var now: float = _garden._clock.world_minutes
	var fraction := clampf((now - _world.minute_of(_world.tick)) / SimWorld.TICK_MINUTES,0.0,0.99999)
	var reeds := int(_garden._field(&"material")) if _garden._meadow else 0
	return ORDER.view(row,_world.tick,fraction,reeds)


func _available(act := true) -> Dictionary:
	if not _bound() or _ticket != null or _garden._saving or _garden.pending or _garden._trip._busy \
			or _garden.nursery.active() or _garden._trip.read().get("stage") != "morning":
		return {}
	var rounds = _rounds.get_ref()
	var now: float = _garden._clock.world_minutes
	var due := floori((now-_world.start_minute)/SimWorld.TICK_MINUTES)
	if rounds.session.time.now_minutes() != now or due < _world.tick or due > _world.tick + 1:
		return {}
	if act and due != _world.tick and (not _garden.sync() or _world.tick != due or _garden.pending):
		return {}
	var care: Dictionary = rounds.state()
	if care.is_empty() or care.phase == "gift" or care.chibi_root != 0 \
			or (rounds._rule.held != 0 and _world.tick < rounds._rule.held_until):
		return {}
	return _read()


func _store(row: Dictionary) -> bool:
	if ORDER.decode(row,_world.tick).is_empty():
		return false
	if not _world.has_component(_id,ORDER.KEY):
		return not _world.has_happened(ORDER.KEY) and _world.add_component(_id,ORDER.KEY,row) and _world.once(ORDER.KEY)
	for field in row:
		if _world.get_field(_id,ORDER.KEY,field) != row[field]:
			_world.set_field(_id,ORDER.KEY,field,row[field])
	return true


func _commit(row: Dictionary, delivery := false) -> bool:
	# A failed write stays dirty for the meadow's normal retry. Keep the
	# last committed bridge visible. Never offer a second debit or a refund.
	var before := state()
	if before.is_empty() or not _store(row):
		return false
	if delivery and row.reeds_paid == 1:
		_world.set_field(_garden._meadow,_garden.MEADOW,&"material",int(before.reeds)-1)
	_previous = before
	return _garden._save_change()


## Inside the existing meadow gather. Preserve its seeds and loose reeds,
## and share the same save. No rounds means an ordinary isolated meadow.
func _harvest() -> bool:
	if not _rounds:
		return true
	var row := _read() if _bound() else {}
	if row.is_empty() or _ticket != null or not _garden.state().ready \
			or (not _garden._meadow and _world.has_happened(_garden.MEADOW)):
		return false
	if ORDER.cord(row) >= ORDER.capacity(row):
		return true
	_previous = state()
	row.collected += 1
	return _store(row)


func learn() -> bool:
	var row := _available()
	if row.is_empty() or row.learned >= 0:
		return false
	row.learned = _world.tick
	return _commit(row)


func gather() -> bool:
	var row := _available()
	if row.is_empty() or ORDER.cord(row) >= ORDER.capacity(row) \
			or (row.cut >= 0 and _world.tick < row.cut + ORDER.MINUTES):
		return false
	row.cut = _world.tick
	row.collected += 1
	return _commit(row)


func upgrade() -> bool:
	var row := _available()
	if row.is_empty() or row.learned < 0 or row.widened >= 0 or ORDER.cord(row) < 1:
		return false
	row.widened = _world.tick
	return _commit(row)


func _enough(row: Dictionary, mask: int, lacing: int) -> bool:
	if row.is_empty() or mask < 0 or row.learned < 0 or row.supplied >= 0 or ORDER.cord(row) < 2+lacing:
		return false
	return mask == 0 or (_garden._meadow > 0 and int(_garden._field(&"material")) > 0)


func can_carry(deck: Array, lacing: int, blueprint: bool) -> bool:
	return _enough(_available(false),ORDER.pattern(deck,lacing,blueprint),lacing)


func lift(deck: Array, lacing: int, blueprint: bool) -> int:
	var mask := ORDER.pattern(deck,lacing,blueprint)
	if not _enough(_available(),mask,lacing):
		return 0
	_design = {"mask":mask, "lacing":lacing, "blueprint":blueprint}
	_ticket = RefCounted.new()
	return _ticket.get_instance_id() & 0x7fffffffffffffff


func carrying() -> bool:
	return _ticket != null and _bound()


func cancel(ticket: int) -> bool:
	if _ticket == null or ticket != (_ticket.get_instance_id() & 0x7fffffffffffffff):
		return false
	_ticket = null
	_design = {}
	return true


func deliver(ticket: int) -> bool:
	var design := _design
	if not cancel(ticket):
		return false
	var row := _available()
	if not _enough(row,design.mask,design.lacing):
		return false
	row.merge(design,true)
	row.supplied = _world.tick
	row.reeds_paid = int(row.mask != 0)
	row.cord_paid = 2 + row.lacing
	return _commit(row,true)


func place(piece: int, shared: bool) -> bool:
	var row := _available()
	if row.is_empty() or row.supplied < 0 or row.asked >= 0 or piece != row.worked or piece >= ORDER.PIECES:
		return false
	if shared:
		row.shared |= 1 << piece
	row.worked += 1
	row.last = _world.tick
	if row.worked == ORDER.PIECES:
		row.due = _world.tick
	return _commit(row)


func delegate() -> bool:
	var row := _available()
	if row.is_empty() or row.supplied < 0 or row.asked >= 0 or row.worked >= ORDER.PIECES:
		return false
	row.asked = _world.tick
	row.due = row.asked + (ORDER.PIECES-row.worked)*ORDER.MINUTES
	return _commit(row)
