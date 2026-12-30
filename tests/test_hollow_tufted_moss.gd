extends "res://tests/sandboxed_test.gd"
## The slope and the first level stretch meet under the colony. Every
## anchor follows the higher surface and no random draws leak downstream.
const FOREST := preload("res://levels/act_i/layout/first_clover/woodland.gd")
const MOSS := preload("res://levels/act_i/layout/first_clover/tufted_moss.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var wood := FOREST.new()
	wood.rng.seed = 26719
	var old := RandomNumberGenerator.new()
	old.seed = wood.rng.seed
	for i in MOSS.SITES * 10:
		old.randf_range(0.,1.)
	MOSS.grow(wood)
	var cap := wood.get_node("BankToe") as MeshInstance3D
	var data := cap.mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var ids: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
	var low := INF
	var high := -INF
	var roots := 0
	var tips := 0
	for i in positions.size():
		var p := positions[i]*100.
		var relief := p.y-maxf(.10,-p.x/3.0-1.2)
		if ids[i].x > 8.36:
			tips += 1
		else:
			if relief < -.005:
				roots += 1
		low = minf(low,relief)
		high = maxf(high,relief)
	var faces := floori(float((cap.mesh as ArrayMesh).surface_get_array_index_len(0))/3.)
	var ok := old.state == wood.rng.state and roots >= MOSS.SITES*MOSS.SIDES and tips > 1000 \
		and low > -.25 and high <= 1.72 and faces < 35000 and faces >= 20000
	print("ROOTED MOSS triangles=",faces," roots=",roots," shoots=",tips," relief=",low,"..",high," stable=",old.state == wood.rng.state)
	wood.free()
	quit(0 if ok else 1)
