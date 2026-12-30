extends Node3D
## Three curled leaves on one low patch of earth. The squirrel and the camera
## use the same local frames as the player's fingertips.
const VERGE := preload("res://features/hollow/glen/land/living_verge.gd")
const MAP := VERGE.MAP
const KEEPS := preload("res://features/hollow/glen/visitors/hazel/keepsakes.gd")
const FORMS := KEEPS.FORMS
const DIST := .268
const LABELS := ["Dewdrop","Fern","Mushroom"]
const FOUND := ["A pink petal.","A smooth stone, still warm.","Somebody’s little shell."]
const CLUE := ["The drop of dew is quivering.","A fern tip keeps twitching.","Did that little mushroom just nod?"]
var roots: Array[Node3D] = []
var flaps: Array[Node3D] = []
var contents: Array[Node3D] = []
var pose: Array[float] = [.0,.0,.0]
var _keeps := KEEPS.new()
var _form := FORMS.new()

static func ground(base: Transform3D, x: float, z: float) -> Transform3D:
	var p := base*Vector3(x,0,z)
	p.y = MAP.turf_height(Vector2(p.x,p.z))+.006
	return Transform3D(base.basis,p)

static func under(i: int) -> Transform3D:
	return ground(VERGE.cache_pose(),float(i-1)*DIST,.0)

static func animal(i: int) -> Transform3D:
	return ground(VERGE.cache_pose(),float(i-1)*DIST,-.300)

func setup() -> void:
	if not roots.is_empty():
		return
	name = "ThreeFoldedLeaves"
	for i in 3:
		var pocket := _keeps.make_cache(self)
		var group: Node3D = pocket.root
		var flap: Node3D = pocket.flap
		group.transform = under(i)
		roots.append(group)
		flaps.append(flap)
		var object := _form.pivot(group,Vector3(0,.019,0))
		contents.append(object)
		_inside(i,object)
		_sign(i,flap)
	close()

func _inside(i: int, item: Node3D) -> void:
	match i:
		0:
			var pink := _form.material(Color("ef9da2"))
			for j in 3:
				var petal := _form.oval(item,Vector3(.010*j,.002*j,.0),Vector3(.035,.006,.022),pink)
				petal.rotation = Vector3(-.16,.63*j,.15)
		1:
			var stone := _form.oval(item,Vector3.ZERO,Vector3(.033,.015,.024),_form.material(Color("87a5aa"),.31))
			stone.rotation.y = .65
		2:
			var shell := _form.material(Color("fac997"))
			var rim := _form.material(Color("f4ab7c"))
			for j in 5:
				var half := .025-.0035*j
				var hump := _form.oval(item,Vector3((j-1.5)*.012,.005,0),Vector3(.014,half*.79,half),shell if j%2 else rim)
				hump.rotation.z = .19

func _sign(i: int, parent: Node3D) -> void:
	var at := _keeps._leaf_point(.50,.0)+Vector3.UP*.004
	if i == 0:
		var blue := _form.material(Color("77c6cc"),.17)
		var white := _form.material(Color("fff6d4"),.21)
		for n in 2:
			var p := at+Vector3(.024 if n == 0 else -.018,.011,.026 if n == 0 else .003)
			_form.oval(parent,p,Vector3.ONE*(.014+.006*n),blue)
			_form.oval(parent,p+Vector3(-.006,.009,.009),Vector3.ONE*.005,white)
	elif i == 1:
		var pale := _form.material(Color("c8d66c"))
		var stem := _form.material(Color("8caa4a"))
		_form.tube(parent,[at,at+Vector3(.006,.056,.0),at+Vector3(.036,.082,-.009)],[.003,.002,.001],stem,5,2)
		for j in 6:
			var side := -1 if j%2 == 0 else 1
			var l := _form.oval(parent,at+Vector3((.003*j)+side*.011,.021+.010*j,0),
				Vector3(.022-.0018*j,.006,.009),pale if side>0 else stem)
			l.rotation.z = side*.42
	else:
		var stem := _form.material(Color("ffe4aa"))
		_form.oval(parent,at+Vector3(0,.025,0),Vector3(.010,.031,.011),stem)
		_form.oval(parent,at+Vector3(0,.047,0),Vector3(.033,.018,.030),_form.material(Color("cb5243")))
		for p: Vector3 in [Vector3(-.018,.060,.005),Vector3(.012,.062,-.009),Vector3(.010,.057,.021)]:
			_form.oval(parent,at+p,Vector3.ONE*.005,stem)

func close() -> void:
	for i in roots.size():
		pose[i] = .0
		flaps[i].rotation = Vector3.ZERO
		contents[i].visible = false

func project() -> Array:
	var points := []
	for node in roots:
		points.append(node.to_global(Vector3(0,.065,0)))
	return points

func rustle(delta: float, age: float, correct: int, opened: Dictionary) -> void:
	for i in 3:
		var raised := opened.has(i)
		pose[i] = move_toward(pose[i],1 if raised else 0,delta*2.95)
		var hint := .0
		if correct == i and not raised:
			# Two soft nudges, then silence. The same clue can be read in
			# the caption, and there is no need to catch it in time.
			var t := fmod(age,3.1)
			hint = .14*pow(maxf(0,sin(t*12.0)),2) if t < .91 else .0
		flaps[i].rotation.x = -1.93*smoothstep(.0,1.0,pose[i])-hint
		contents[i].visible = pose[i] > .20 and i != correct
