extends "res://tests/sandboxed_test.gd"
## The face keeps one surface. The hinge, six contact points and the two
## warm drinks have to agree both at rest and on a moving flower.
const FLY := preload("res://features/hollow/immersion/orchard/hoverfly.gd")
const TRIP := preload("res://features/hollow/immersion/orchard/approach.gd")
var checks := 0
var faults := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		faults += 1
		if faults<6:
			push_error(why)


func _shape(fly: FLY) -> void:
	var data := fly.head.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	var behind := FLY.fold(.0)
	var tagged := 0
	var edges := 0
	var unchanged := true
	var free := true
	var inside := false
	for index in points.size():
		var at := points[index]
		if uv[index].y < -1.5:
			var folded := FLY.fold_point(at,behind)
			tagged += 1
			if at.y<-.05:
				edges += 1
			unchanged = unchanged and absf(uv[index].x)<.001 and at.z<0. and at.y<0.
			free = free and folded.y>-.049 and folded.z>-.032
			inside = inside or (folded/Vector3(.049,.046,.044)).length()<.92
		elif at.y<-.05:
			unchanged=false
	_expect(fly.head.mesh.get_surface_count()==1 and tagged>=88 and edges>18,
		"The lapping pad and the short stem use the face surface")
	_expect(unchanged and inside and free, "The hinge stays under the chin and leaves the feelers still")
	var fixed := true
	var earlier := .0
	var shortest := 1.
	for step in 201:
		var pose := FLY.fold(.005*step)
		var pin := FLY.fold_point(FLY.MOUTH_BASE,pose)
		var tip := FLY.fold_point(FLY.TASTE,pose)
		var length_ := tip.distance_to(pin)
		fixed = fixed and pin.distance_to(FLY.MOUTH_BASE)<.000001 and length_>=earlier-.000001
		shortest=minf(shortest,length_)
		earlier=length_
	_expect(fixed and shortest/earlier>.54 and shortest/earlier<.56,
		"The pad unfolds monotonically about its root with no inversion")
	_expect(FLY.fold_point(FLY.TASTE,FLY.fold(1.)).distance_to(FLY.TASTE)<.000001,
		"Full reach is the original point of contact")


func _check_path(fly: FLY) -> void:
	var trip := TRIP.new()
	var crown := Vector3(109.863,8.478,-40.51)
	trip.begin(crown,crown,false,11.44)
	var visiting := false
	var dips := 0
	var samples := 0
	var clear := true
	var jitter := .0
	var last := Vector3.INF
	var clearance := INF
	for frame in ceili(trip.length()*120.):
		var t := float(frame)/120.
		var tip := crown+Vector3(.002*sin(t),.002*cos(2.*t),.001*sin(3.*t))
		var offered: Array[Vector3] = [tip]
		if not trip.follow(offered):
			clear=false
		trip.apply(fly,t)
		var mouth := fly.mouth()
		var at := fly.transform*mouth
		if last.is_finite():
			jitter=maxf(jitter,last.distance_to(mouth))
		last=mouth
		if trip.sip>.999:
			if not visiting:
				dips+=1
			visiting=true
			samples+=1
			clear = clear and at.distance_to(tip)<.0005
		else:
			visiting=false
		if trip.air>.999:
			clearance=minf(clearance,at.distance_to(tip))
			clear = clear and fly._pad.is_equal_approx(FLY.fold(.0))
	_expect(dips==2 and samples>=40 and clear, "Two uninterrupted drinks on the moving crown")
	_expect(clearance>.01 and jitter<.008, "A tucked, continuous approach and departure")
	print("SIPPING samples=", samples, " air gap=",clearance, " largest head step=",jitter)


func _run() -> void:
	var fly := FLY.new()
	var other := FLY.new()
	root.add_child(fly)
	root.add_child(other)
	fly.setup()
	other.setup()
	_shape(fly)
	_check_path(fly)
	fly.pose(.0,.0,1.,.0)
	other.pose(.5,1.,1.,.0)
	_expect(fly.head.mesh==other.head.mesh and fly._pad!=other._pad
			and fly.mouth().y<other.mouth().y-.019, "Independent postures on a shared face")
	if DisplayServer.get_name()!="headless":
		_expect(fly.head.get_instance_shader_parameter(&"taste_pose")==fly._pad
				and other.head.get_instance_shader_parameter(&"taste_pose")==other._pad,
				"Rendered poses are per visitor")
	fly.free()
	other.free()
	print("SIPPING ",checks," checks, ",faults," failures")
	quit(1 if faults else 0)
