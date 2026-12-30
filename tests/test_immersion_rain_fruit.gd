extends "res://tests/sandboxed_test.gd"
## The berry hangs from the stem and the pips sit in its surface. Verify
## the same anchors at each end of the summer growth and gust ranges.
const PLANT := preload("res://features/hollow/immersion/underfoot/understory.gd")
const RISE := preload("res://features/hollow/immersion/rise.gd")
var failures := 0


func _check(ok:bool,label:String) -> void:
	if not ok:
		failures+=1
		push_error(label)
	else:
		print("PASS ",label)


func _initialize() -> void:
	var plants:=PLANT.new()
	var data:=PLANT.Geometry.new()
	plants._summer(data)
	_check(data.indices.size()<18000,"The summer bank still fits one small surface")
	var body_vertices:=(PLANT.BANDS+1)*PLANT.AROUND
	var healthy:=true
	var clearance:=INF
	var seated:=true
	var seeds:=0
	for site in PLANT.FRUIT.size():
		var spec:Vector3=PLANT.FRUIT[site][0]
		var off:Vector2=PLANT.FRUIT[site][1]
		var at:=RISE.sample_surface(spec.x+off.x,spec.z+off.y)-Vector3.UP*.012
		var cap:=RISE.sample_surface(spec.x,spec.z)+Vector3.UP*spec.y
		var first:=-1
		var tip:=Vector3.ZERO
		var rings:=0
		for i in data.vertices.size():
			if not data.roots[i].is_equal_approx(Vector2(at.x,at.z)):continue
			if data.settings[i].y<0.:
				if first<0:first=i
				continue
			var p:=data.vertices[i]
			if first<0:
				rings+=1
				if data.colors[i].a>.69:tip+=p
				# An arch free of the centre of the fruit, even as the
				# flexible stem bends toward the shoulder in a gust.
				var rel:=p-(cap-Vector3.UP*.079)
				if rel.y<.066:
					var wind:=absf(data.colors[i].a-.70)*.026
					clearance=minf(clearance,Vector2(rel.x,rel.z).length()*.88-wind)
		if first<0 or rings<6:
			healthy=false
			continue
		healthy=healthy and tip.distance_to((cap-Vector3.UP*.003)*6.)<.0001
		for i in range(first,first+body_vertices):
			var p:=data.vertices[i]
			healthy=healthy and absf(data.colors[i].a-.70)<.0001 and is_equal_approx(data.settings[i].x,at.y)
			if not is_equal_approx(data.colors[i].r,.32):continue
			var normal:=data.normals[i]
			var surface:=false
			var below:=false
			for k in range(first+body_vertices,data.vertices.size()):
				if not data.roots[k].is_equal_approx(Vector2(at.x,at.z)):break
				var offset:=data.vertices[k]-p
				if offset.length()>.008:continue
				var height:=normal.dot(offset)
				surface=surface or height>.001
				below=below or height<-.001
			seated=seated and surface and below
			seeds+=1
	_check(healthy,"Four stems enter the caps with identical growth, sway and anchors")
	_check(clearance>.075,"Arched stems miss the lower red flesh, margin from centre %s"%clearance)
	_check(seated and seeds==68,"All %d pips cross the skin with a visible tip and a buried foot"%seeds)
	plants.free()
	quit(1 if failures else 0)
