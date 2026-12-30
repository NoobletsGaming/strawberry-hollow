extends Node3D
## The pots change places as whole plants. The leaf awning and reed stand
## in the soil beside them, so the same seed can try a different light.
const KIT := preload("res://features/hollow/glen/blooms/garden_kit.gd")
const STEP := preload("res://features/hollow/glen/blooms/berry_step.gd")
const PLANT := preload("res://features/hollow/glen/blooms/strawberry.gd")
const G := preload("res://features/hollow/glen/garden.gd")
const H := G.H
const BERRY := Vector3(44.93,2.20,-40.36)

var bush := PLANT.new()
var tin := STEP.new()
var tools: Array[KIT] = []
var _last := -1
var _known := false
var _from := -1
var _to := -1
var _lift := 0.0

func setup(points: Array) -> void:
	for i in G.WILD:
		var kit := KIT.new()
		kit.name = "Kit%d" % i
		kit.position = points[i]
		add_child(kit)
		kit.setup(i)
		tools.append(kit)
	tin.position = BERRY
	add_child(tin)
	tin.setup()
	bush.position = BERRY
	add_child(bush)
	bush.setup(7)

func show_state(d: Dictionary) -> void:
	var h: Dictionary = d.habitat
	for i in G.WILD:
		tools[i].present(h.shade == i,h.reed == i,h.moving == i)
	var berry: Dictionary = h.berry
	tin.present(berry.raised)
	var age := float(berry.age)/H.RIPEN
	var leaves := .72 if berry.picked == G.day(d) else 1.0
	bush.present(leaves,3 if berry.fed >= 0 else 0,age,G.season(d),berry.drink == 0)
	if _known and _last != berry.fed and berry.fed >= 0:
		bush.respond("pollinate")
	_last = berry.fed
	_known = true

func move_pots(source: int, dest: int) -> void:
	_from = source
	_to = dest
	_lift = 0.0

func advance(delta: float, hour: float, lens: Vector3, beds: Array) -> void:
	for kit: KIT in tools:
		kit.advance(delta,hour)
		kit.view_from(lens-kit.position if lens.is_finite() else Vector3.INF)
	tin.advance(delta,hour)
	bush.position.y = BERRY.y+tin.lift()
	bush.advance(delta,hour)
	if _from >= 0:
		_lift = minf(1.0,_lift+delta/1.04)
		for i: int in [_from,_to]:
			var start := tools[_to if i == _from else _from].position
			var finish := tools[i].position
			var y := sin(_lift*PI)
			var arc := Vector3.UP*(.41 if i == _from else .75)
			arc += (finish-start).normalized().cross(Vector3.UP)*.44
			var offset := start.lerp(finish,smoothstep(0,1,_lift)) + arc*y - finish
			beds[i].transplant(offset if _lift < 1.0 else Vector3.ZERO)
		if _lift >= 1.0:
			_from = -1
			_to = -1

func visits(crowns: Array) -> void:
	crowns.append(bush.position+bush.pollen_point())
	crowns.append(BERRY+Vector3(STEP.RAIL_X-.39,STEP.RAIL_TOP-.10,0))

func frame(d: Dictionary) -> Dictionary:
	var berry: Dictionary = d.habitat.berry
	var fruit := smoothstep(6.0,54.0,berry.age)
	var focus := bush.position + bush.pollen_point().lerp(bush.berry_point(),fruit)
	var point := focus.lerp(BERRY+Vector3(STEP.RAIL_X,STEP.RAIL_TOP,0),lerpf(.46,.23,fruit))
	point.y += lerpf(.14,.02,fruit)
	var eye := point + Vector3(1.37,.79,2.64).lerp(Vector3(.94,.67,1.69),fruit)
	return {"eye":eye,"aim":point,"fov":42.0}
