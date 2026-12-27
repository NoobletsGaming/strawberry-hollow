extends RefCounted
## One shelf fed by the creek. The meadow owns the seed. The field and
## the stream share the same simulation, without a fourth reed-house slot.
const KEY := &"hollow_creek_bank"
const HOME := &"hollow_meadow"
const KIND := &"meadow_flower"
const BED := Vector3(2.77,2.20,-16.35)
const MARKS := [&"schema",&"home",&"sown",&"petal",&"first",&"last",&"held"]
const SIP := 0.046875
const DAWN := 7*60
const DUSK := 18*60


static func _whole(x: Variant, low: int, high: int) -> bool:
	return (x is int or x is float) and is_finite(float(x)) and x==floorf(x) and x>=low and x<=high


static func _unit(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value>=0 and value<=1


## -1 means an inconsistent save. A missing bank is an ordinary earlier
## visit. Never mend or plant into a record whose roots do not match.
static func root(world: SimWorld) -> int:
	var plants := world.query([KEY])
	if not world.has_happened(KEY):
		return 0 if plants.is_empty() else -1
	if plants.size()!=1:
		return -1
	var id := plants[0]
	var row := world.get_component(id,KEY)
	var grass := world.query([HOME])
	if not world.has_happened(HOME) or grass.size()!=1 or row.size()!=MARKS.size() or not row.has_all(MARKS) \
			or row.schema!=1 or not _whole(row.home,1,grass[0]) or int(row.home)!=grass[0] \
			or not _whole(row.sown,0,world.tick) or not _whole(row.petal,0,2) \
			or world.get_field(id,PlantRules.IDENTITY,&"def")!=KIND or world.has_component(id,&"hollow_site") \
			or not world.has_component(id,PlantRules.GROWTH) or not world.has_component(id,PlantRules.NECTAR) \
			or not world.has_component(id,PlantRules.MOISTURE):
		return -1
	# A creek flower is not one of the cottage roots checked at the
	# bedside. Check its simulation values before spending a seed or
	# presenting a pose. Only the meadow species can grow at this root.
	if not _whole(world.get_field(id,PlantRules.GROWTH,&"stage"),0,2) \
			or not _unit(world.get_field(id,PlantRules.GROWTH,&"progress")) \
			or not _unit(world.get_field(id,PlantRules.NECTAR,&"amount")) \
			or not _unit(world.get_field(id,PlantRules.MOISTURE,&"level")):
		return -1
	for field in [&"first",&"last",&"held"]:
		if not _whole(row[field],-1,world.tick) or (row[field]!=-1 and row[field]<row.sown):
			return -1
	if (row.first==-1)!=(row.last==-1) or row.last<row.first \
			or (row.held!=-1 and (row.first==-1 or row.held<row.first)) \
			or (row.first!=-1 and world.get_field(id,PlantRules.GROWTH,&"stage")!=2):
		return -1
	return id


static func daylight(world: SimWorld) -> bool:
	var sun := posmod(floori(world.minute_of(world.tick)),1440)
	return sun>=DAWN and sun<DUSK


## Called on the same minute as care, including catch-up while asleep.
## The spring moistens a wick of moss. The visitor follows nectar, never
## spending the contents of a flask or diverting a neighbour's errand.
static func flow(world: SimWorld) -> void:
	if not world.has_happened(KEY) or world.tick%15!=0:
		return
	var id := root(world)
	if id<=0:
		return
	if world.get_field(id,PlantRules.MOISTURE,&"level",0.0)<0.71:
		var soak := WaterPlant.new(id,0.243,"creek")
		if soak.check(world).is_empty():
			soak.apply(world)
	if world.get_field(id,PlantRules.GROWTH,&"stage")!=2 or not daylight(world):
		return
	var nectar := float(world.get_field(id,PlantRules.NECTAR,&"amount"))
	var last := int(world.get_field(id,KEY,&"last"))
	if nectar<SIP or (last>=0 and (world.tick-last)*SimWorld.TICK_MINUTES<90.0):
		return
	world.set_field(id,PlantRules.NECTAR,&"amount",nectar-SIP)
	if last<0:
		world.set_field(id,KEY,&"first",world.tick)
	world.set_field(id,KEY,&"last",world.tick)


static func read(sim: Node) -> Dictionary:
	if not sim._owns() or sim._dirty:
		return {}
	var world: SimWorld = sim._world
	var id := root(world)
	if id<1:
		return {"id":0} if id==0 else {}
	var row := world.get_component(id,KEY)
	var day := daylight(world)
	var level := float(world.get_field(id,PlantRules.MOISTURE,&"level"))
	var stage := int(world.get_field(id,PlantRules.GROWTH,&"stage"))
	var nectar := float(world.get_field(id,PlantRules.NECTAR,&"amount"))
	# A brief dip in nectar just after a taste does not eject the visitor.
	var holding: bool = row.last>=0 and (world.tick-row.last)*SimWorld.TICK_MINUTES<=18.0
	return {"id":id,"petal":int(row.petal),"stage":stage,
		"progress":float(world.get_field(id,PlantRules.GROWTH,&"progress")),
		"moisture":level,"nectar":nectar,"held":row.held>=0,
		"visited":row.first>=0,"last":int(row.last),"light":day,
		"present":day and row.first>=0 and (holding or nectar>=SIP) and stage==2 and not sim._definition.is_thirsty(level)}


static func _ready_for(sim: Node) -> bool:
	return sim.enabled and sim._owns() and not sim._dirty and not sim.pending and sim.problem.is_empty() \
		and not sim.making.carrying() and not sim.nursery.active()


static func plant(sim: Node, petal: int) -> bool:
	if petal<0 or petal>2 or not _ready_for(sim) or not sim.sync() or not _ready_for(sim):
		return false
	var world: SimWorld = sim._world
	if not sim._meadow or root(world)!=0 or sim.state().seeds<1 or not world.once(KEY):
		return false
	var parts := PlantSpawn.components(sim._definition)
	parts[KEY] = {"schema":1,"home":sim._meadow,"sown":world.tick,"petal":petal,"first":-1,"last":-1,"held":-1}
	world.spawn(parts)
	world.set_field(sim._meadow,HOME,&"seeds",int(sim._field(&"seeds"))-1)
	return sim._save_change()


static func befriended(sim: Node, id: int) -> bool:
	if id<1 or not _ready_for(sim) or not sim.sync() or not _ready_for(sim):
		return false
	var fact := read(sim)
	if fact.get("id")!=id or not fact.present:
		return false
	if fact.held:
		return true
	var world: SimWorld = sim._world
	world.set_field(id,KEY,&"held",world.tick)
	return sim._save_change()
