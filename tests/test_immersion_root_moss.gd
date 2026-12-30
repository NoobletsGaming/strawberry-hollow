extends "res://tests/sandboxed_test.gd"
## Real joins, grounded rims, stone clearance and a single draw surface.
const PERCH := preload("res://features/hollow/immersion/verge/hedgerow.gd")
const BED := preload("res://features/hollow/immersion/verge/root_moss.gd")
const VERGE := preload("res://features/hollow/immersion/rise.gd")
const LIGHTS := preload("res://features/hollow/immersion/lantern/lights.gd")
const NAP := preload("res://features/hollow/immersion/nap/nap.gd")
var checks := 0
var faults := 0


func _expect(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		faults += 1
		if faults<7:
			push_error(why)


func _verify(form, budget: int) -> void:
	var count: int = form.indices.size()
	_expect(count>150 and count<budget*3 and count%3==0,"One small contribution to the existing batch")
	var inverted := 0
	for j in range(0,count,3):
		var a: int = form.indices[j]
		var b: int = form.indices[j+1]
		var c: int = form.indices[j+2]
		var p: Vector3 = form.points[a]
		var cross: Vector3 = (form.points[b]-p).cross(form.points[c]-p)
		var normal: Vector3 = form.normals[a]+form.normals[b]+form.normals[c]
		if cross.dot(normal)>=.0:
			inverted += 1
	_expect(inverted==0,"Correct facing, no collapsed triangles. Unexpected %d"%inverted)


func _test_stone() -> void:
	var g := PERCH.Geometry.new()
	BED._pebble(g)
	_verify(g,400)
	var reserved := NAP.new()
	var above := 0
	for j in g.points.size():
		var p: Vector3 = g.points[j]
		var base := VERGE.sample_surface(p.x,p.z)
		_expect(not reserved._reserved(Vector2(p.x,p.z)), "Room for the wing approach")
		_expect(g.colors[j].a==1. and p.y<base.y+.084, "Stone stays still below the leaves")
		if p.y>base.y:
			above+=1
		if j>=g.points.size()-20:
			_expect(p.y < base.y-.010,"The skirt disappears into the turf")
	_expect(above>70,"Enough of the pebble is above ground")
	reserved.free()
	for x in range(-25,26):
		for z in range(-25,26):
			var before := BED.bank(BED.STONE+Vector2(x,z)*.01)
			var p := BED.landing(before)
			var clearance := Vector2(p.x,p.z).distance_to(BED.STONE)
			_expect(clearance>=.1769 and p.is_equal_approx(VERGE.sample_surface(p.x,p.z)),
				"Windfall follows the soil beside the stone")


func _mounds() -> void:
	var shade := LIGHTS.new()
	shade.setup()
	var rng := RandomNumberGenerator.new()
	rng.seed=7639163
	for index in BED.PAD.size():
		var g := PERCH.Geometry.new()
		BED._cushion(g,index,rng)
		_verify(g,615)
		for j in g.points.size():
			var p: Vector3 = g.points[j]
			var base := VERGE.sample_surface(p.x,p.z)
			_expect(p.is_finite() and g.normals[j].is_normalized() and g.colors[j].a==.0,
				"Rooted geometry has no wind displacement")
			_expect(p.x>=-1.36 and p.x<=1.49 and p.z>=-1.27 and p.z<=-.78 and p.y<base.y+.08,
					"The cushion remains local, well below all three leaves")
			if j>=65 and j<=80:
				_expect(p.y<base.y-.010,"Uneven edge below the bank")
		for i in shade.clovers.size():
			var leaf = shade.clovers[i]
			for drop: Vector3 in leaf.drops():
				var where: Vector3 = shade._stems[i].transform*drop
				for p: Vector3 in g.points:
					_expect(p.distance_squared_to(where)>.021,"Dew and low wing clearance")
	var all := PERCH.Geometry.new()
	BED.lay(all)
	_verify(all,2380)
	print("Local moss triangles ",all.indices.size()/3)
	shade.free()


func _fringe() -> void:
	var grass := preload("res://features/hollow/immersion/tufts.gd").new()
	var data := grass._ribbon().surface_get_arrays(0)
	var pts: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var labels: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	var stone := PERCH.Geometry.new()
	BED._pebble(stone)
	var bound := .0
	for p: Vector3 in stone.points:
		bound = maxf(bound,Vector2(p.x,p.z).distance_to(BED.STONE))
	var closest := INF
	var tested := 0
	# Test a separating plane for each entire curved blade. This includes
	# all its triangles, not just the corners at a particular gust angle.
	for frond in 135*5:
		var base := pts[frond*15+1]
		var radial := Vector2(base.x,base.z)-BED.STONE
		_expect(radial.length()>=BED.TUFT_BASE-.00001, "The root remains beside the stone")
		_expect(base.y<VERGE.sample_surface(base.x,base.z).y-.01,"The grass is planted")
		var away := radial.normalized()
		var wind := .073*absf(away.x)+.035*absf(away.y)
		for j in range(15*frond,15*frond+15):
			var mark := Vector2(pts[j].x,pts[j].z)-BED.STONE
			var gap := mark.dot(away)-wind*labels[j].x-bound
			closest=minf(closest,gap)
			tested+=1
	print("FRONDS ",tested," moving points, narrowest separation ",closest)
	_expect(closest>.002,"All grass clears the stone under full wind")
	grass.free()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_stone()
	_fringe()
	_mounds()
	print("WILLOW ROOTS ",checks," checks ",faults," failures")
	quit(int(faults>0))
