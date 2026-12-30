extends "res://tests/sandboxed_test.gd"
## Sampling the actual vertices protects the open walking path and the
## small contact points where stems meet leaves, even in a gust.
const TUFTS := preload("res://features/hollow/immersion/tufts.gd")
const BANK := preload("res://features/hollow/immersion/rise.gd")
const YEAR := preload("res://features/hollow/immersion/underfoot/understory.gd")
const FORM := preload("res://features/hollow/art/forms.gd")
var faults := 0
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(valid: bool, message: String) -> void:
	checks += 1
	if not valid:
		faults+=1
		if faults<4:push_error(message)


func _blade(tufts: TUFTS, size: float, turn: float, wide: float, length: float) -> void:
	var mesh := FORM.new()
	var base := BANK.sample_surface(-.81,-.82) - Vector3.UP*.02
	var dx := Vector3(cos(turn),0.,sin(turn))
	var width := size*wide
	tufts._frond(mesh,base,dx,size*length,size*.81,width,width*.58,Color("88a536"))
	var root := true
	var smooth := true
	var bounded := true
	for i in mesh.vertices.size():
		var p:Vector3=mesh.vertices[i]
		var uv:Vector2=mesh.coords[i]
		var n:Vector3=mesh.normals[i]
		if i<3:
			root = root and is_zero_approx(uv.x) and p.y < BANK.sample_surface(p.x,p.z).y-.01
		bounded = bounded and uv.x<.26 and p.distance_to(base)<size*1.5
		smooth = smooth and p.is_finite() and n.is_finite() and is_equal_approx(n.length(),1.)
	var crown:float=mesh.vertices[8].distance_to(mesh.vertices[6])
	var tip:float=mesh.vertices[14].distance_to(mesh.vertices[12])
	_expect(root and bounded,"A short rooted blade, even under the strongest gust")
	_expect(smooth and crown>width*1.9 and tip<.19*width,"The leaf widens into a rolled crown")
	var winding:=true
	for i in range(0,mesh.triangles.size(),3):
		var a:int=mesh.triangles[i]
		var b:int=mesh.triangles[i+1]
		var c:int=mesh.triangles[i+2]
		var face:Vector3=(mesh.vertices[b]-mesh.vertices[a]).cross(mesh.vertices[c]-mesh.vertices[a])
		winding = winding and face.dot(mesh.normals[a]+mesh.normals[b]+mesh.normals[c])<.000000001
	_expect(winding,"One winding around the full fold")


func _run() -> void:
	var tufts:=TUFTS.new()
	for size:float in [.077,.164]:
		for i in 15:
			for width:float in [.09,.179]:
				for length:float in [.31,.93]:
					_blade(tufts,size,float(i)*.47,width,length)
	var season:=YEAR.new()
	var fern:=YEAR.Geometry.new()
	var root_at:=BANK.sample_surface(-.68,-.91)
	var path:=PackedVector3Array()
	for j in 25:path.append(root_at+Vector3.UP*(j*.056))
	season._wake_fern(fern,path,root_at,Vector3.RIGHT,2)
	_expect(fern.vertices.size()==120,"Four small opposing pairs")
	var coupled:=true
	var valid:=true
	for leaf in 8:
		var ring := floori(float(leaf)*.5)+1
		var first:=leaf*15
		coupled = coupled and fern.vertices[first+1].is_equal_approx(path[ring])
		coupled = coupled and absf(fern.colors[first+1].a - .70*ring/24.)<.000001
		for i in 15:
			var k:=first+i
			var n:=fern.normals[k]
			var p:=fern.vertices[k]
			valid = valid and n.is_finite() and is_equal_approx(n.length(),1.) and p.distance_to(path[ring])<.128
	_expect(coupled and valid,"Leaf pairs share the actual flex and growth origin of the spiral")
	season.free()
	tufts.free()
	print("MEADOW TIPS ",checks," checks, ",faults," failures")
	quit(int(faults>0))
