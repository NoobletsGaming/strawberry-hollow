extends "res://tests/sandboxed_test.gd"
## Keep the red lip, dimple and eight-point seed on their original moving
## surface. Check each site, including the staggered cups nearest the tip.
const UNDER := preload("res://features/hollow/immersion/underfoot/understory.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures<=5:
			push_error(label)


func _cup(layer: UNDER, site: int, key: Vector2i, centre: Vector2) -> void:
	var g := UNDER.Geometry.new()
	var cap := Vector3(.07,.12,-.23)
	var root := Vector3(-.21,-.16,.18)
	for v: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]:
		var offset := key + v
		g.vertex(layer._berry_point(cap,site,offset.x,offset.y),layer._berry_normal(cap,site,offset.x,offset.y),
			layer._berry_color(site,offset.x,offset.y),root,.70,-1.)
	layer._dent(g,cap,root,site,key.x,key.y,centre,[0,1,2,3])
	_expect(g.vertices.size()==21 and g.indices.size()==96,"Same cup and achene footprint")
	var origin := layer._berry_point(cap,site,key.x+centre.x,key.y+centre.y)
	var n := layer._berry_normal(cap,site,key.x+centre.x,key.y+centre.y)
	var peak := -.1
	var base := .1
	var track := true
	for j in g.vertices.size():
		var depth := n.dot(g.vertices[j]-origin)
		track = track and g.roots[j]==Vector2(root.x,root.z) and is_equal_approx(g.settings[j].x,root.y) \
			and is_equal_approx(g.colors[j].a,.70) and g.settings[j].y==(-1. if j<=12 else -2.)
		if j>=13:
			peak=maxf(peak,depth)
			base=minf(base,depth)
	_expect(track,"All points share wind and growth")
	_expect(base<-UNDER.DIMPLE_DEPTH-.0001 and peak>-.00235 and peak<-.0015,
		"The golden ridge catches light without leaving its dimple")
	var clean := g.wells == PackedInt32Array([12])
	for i in 8:
		var angle := -3.*PI/4.+TAU*i/8.
		var offset := Vector2(key)+centre+Vector2(.353*cos(angle),.345*sin(angle))
		var unmarked := layer._berry_color(site,offset.x,offset.y).srgb_to_linear()
		var facing := layer._berry_normal(cap,site,offset.x,offset.y)
		clean = clean and absf(g.colors[4+i].r-unmarked.r)<.00002 \
			and absf(g.colors[4+i].g-unmarked.g)<.00002 and g.normals[4+i].dot(facing)>.998
	_expect(clean,"Every outer cup edge stays within the skin colour and curvature")
	var upper := g.colors[9].get_luminance()
	var lower := g.colors[5].get_luminance()
	var bottom := g.colors[12].get_luminance()
	_expect(minf(upper,lower)>bottom and g.colors[12].r>g.colors[12].g,"Lip remains lighter than the centre")
	for j in range(0,60,3):
		var a := g.vertices[g.indices[j]]
		var b := g.vertices[g.indices[j+1]]
		var c := g.vertices[g.indices[j+2]]
		_expect((b-a).cross(c-a).dot(n)<0.,"Every dimple triangle shares the skin winding")


func _run() -> void:
	var layer := UNDER.new()
	for s in UNDER.FRUIT.size():
		var cells := layer._pip_cells(s)
		for key: Vector2i in cells:
			_cup(layer,s,key,cells[key])
	var summer := UNDER.Geometry.new()
	layer._summer(summer)
	var count := summer.indices.size()/3.
	_expect(count<6000.,"A single summer mesh within the existing budget")
	var attr: PackedByteArray=summer.finish().surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0]
	var marked := 0
	for i in range(2,attr.size(),4):
		if attr[i]==255:marked+=1
	_expect(marked==UNDER.FRUIT.size()*UNDER.PIPS_PER_BERRY and attr.size()==4*summer.vertices.size(),
			"Exactly one shaded centre per pip")
	layer.free()
	print("STRAWBERRY ",checks," checks, ",failures," failures, triangles ",count)
	quit(int(failures>0))
