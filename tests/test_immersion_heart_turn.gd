extends "res://tests/sandboxed_test.gd"
## The leading lobe curves back underneath, well away from all six feet.
const BED := preload("res://features/hollow/immersion/lantern/leafbed.gd")
const WREN := preload("res://features/hollow/immersion/wren/wren.gd")
var checks := 0
var errors := 0


func _expect(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		if errors<8:
			push_error(why)


func _clover() -> void:
	var leaf := BED.new()
	leaf.setup()
	var skin := leaf._leaves.mesh
	var arrays := skin.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var labels: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var first := 0
	var high := -INF
	while first<labels.size() and labels[first].x<.0:
		high = maxf(high,points[first].y)
		first += 1
	_expect(first>0 and high<BED.HUB.y-.002, "The petiole ends below the three leaflets")
	var lowest := 1.
	var span := (BED.ROWS+1)*(BED.COLS+1)
	for k in range(first,first+span):
		var normal := normals[k]
		var coord := labels[k]
		lowest = minf(lowest,normal.y)
		if coord.x>.331 and coord.x<.68 and absf(coord.y)<.64:
			_expect(normal.y>.99, "The visitor can turn on a level centre")
	_expect(lowest<-.10 and lowest>-.6, "A turned tip without a fold back through the leaf")
	for side in 3:
		var slot := .70 if side==0 else (-.68 if side==1 else .68)
		var n := leaf._normal(side,.985,slot)
		_expect(n.y>.68, "Keep a downward-facing underside for the dew")
		_expect(leaf.drops()[side].distance_to(leaf._under(side,.985,slot))<1e-5, "Dew joins the skin")
	leaf.free()


func _foot(bird: WREN) -> void:
	# Each visible nail starts with an eight-vertex cross section that
	# mates to the last toe ring. The foot pad precedes the four toes.
	for root_node: Node3D in bird._feet:
		var mesh_node := root_node.get_child(0) as MeshInstance3D
		var arrays := mesh_node.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var start := points.size()-4*7*8
		if start<0:
			_expect(false, "A pad and four toes")
			return
		for toe in 4:
			for j in 8:
				var a := start+toe*7*8+3*8+j
				_expect(points[a].distance_to(points[a+8])<.00002,"Nail and toe meet")
				_expect(normals[a].dot(normals[a+8])>.9999,"No notch in the light")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_clover()
	for index in 2:
		var bird := WREN.new()
		bird.setup(index)
		_foot(bird)
		bird.free()
	print("HEART TURN ",checks," checks ",errors," failures")
	quit(int(errors>0))
