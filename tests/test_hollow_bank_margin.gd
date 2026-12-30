extends "res://tests/sandboxed_test.gd"
## All height and area measurements are bank metres before the scale change.
const BANK := preload("res://features/act_opening/bank_recovery.gd")
const MARGIN := preload("res://features/hollow/bank/leaf_mould.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: "+label)
	else:
		print("PASS: ",label)

func _run() -> void:
	var bank := BANK.new()
	var first := Node3D.new()
	var next := Node3D.new()
	var begin := Time.get_ticks_usec()
	MARGIN.dress(first, bank._ground_height)
	var elapsed := Time.get_ticks_usec()-begin
	MARGIN.dress(first, bank._ground_height)
	MARGIN.dress(next, bank._ground_height)
	var item := first.get_node("LeafMould") as MeshInstance3D
	_check(first.get_child_count()==1 and item.mesh.get_surface_count()==1 and item.mesh == next.get_node("LeafMould").mesh, "One shared mesh even after a replay")
	var data := item.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var ids: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var near := INF
	var max_height := -INF
	var low := INF
	var area := INF
	var west := 0
	var east := 0
	var sane := true
	var grounded := PackedByteArray()
	grounded.resize(v.size())
	for i in v.size():
		var p := v[i]
		var rise := p.y-bank._ground_height(p.x,p.z)
		sane = sane and p.is_finite() and n[i].is_finite() and absf(n[i].length()-1.) < .001
		near = minf(near, absf(p.z))
		max_height = maxf(max_height,rise)
		low = minf(low,rise)
		if rise < 0.0:
			grounded[i] = 1
			if p.z < 0.0: west += 1
			else: east += 1
	for step in 3:
		for i in range(0,ids.size(),3):
			var a := ids[i]
			var b := ids[i+1]
			var c := ids[i+2]
			if step == 0:
				area = minf(area,(v[b]-v[a]).cross(v[c]-v[a]).length())
			if grounded[a] or grounded[b] or grounded[c]:
				grounded[a]=1
				grounded[b]=1
				grounded[c]=1
	print("MARGIN vertices ",v.size()," triangles ",ids.size()/3," lane ",near," height ",low," to ",max_height," min double area ",area," cold build usec ",elapsed)
	_check(sane and area>1e-9 and ids.size()<45000 and ids.size()>9000, "Finite lit triangles within the surface budget")
	_check(near>.19 and max_height<.064 and low>-.013, "Nothing above Chibi's foot or in the sliding lane")
	_check(west>200 and east>200 and not grounded.has(0), "Every tuft and every stone is rooted on the slant")
	_check(item.mesh.get_aabb().end.x < -1.02 and item.mesh.get_aabb().position.x > -5.6, "No intrusion on the carving or the start of the slope")
	first.free()
	next.free()
	# A geometry-only fixture never attaches these to an opening scene.
	bank._thought.free()
	bank._wisp.free()
	bank.free()
	print("HOLLOW BANK MARGIN ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
