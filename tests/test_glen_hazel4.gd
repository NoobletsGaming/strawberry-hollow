extends "res://tests/sandboxed_test.gd"
## The larger acorn still rests on the earth and remains in the paw grip.

const HAZEL := preload("res://features/hollow/glen/visitors/hazel/hazel.gd")
const KEEPS := preload("res://features/hollow/glen/visitors/hazel/keepsakes.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures+=1
		printerr("FAIL: "+detail)

func _run() -> void:
	var hazel := HAZEL.new()
	root.add_child(hazel)
	hazel.cache(Vector3(0,0,0.31))
	hazel.setup()
	var acorn: Node3D = hazel.get("_acorn")
	var cache: Node3D = hazel.get("_cache")
	var flap: Node3D = hazel.get("_flap")
	var keeps := KEEPS.new()
	var minimum := INF
	for child in acorn.find_children("*","MeshInstance3D",true,false):
		var mesh := child as MeshInstance3D
		var box := mesh.get_aabb()
		for corner in 8:
			var at := cache.to_local(mesh.to_global(box.get_endpoint(corner)))
			minimum=minf(minimum,at.y)
	_check(minimum>=-0.003 and minimum<0.014,"The resting acorn touches the earth")
	var crest: Vector3 = flap.transform*keeps._leaf_point(0.5,0.0)
	_check(crest.y>0.075,"The closed leaf clears the acorn")
	_check(keeps._leaf_point(0.5,-1.0).y<0.015 and keeps._leaf_point(0.5,1.0).y<0.015,
		"The leaf edges drape down toward the earth")
	for i in range(6,21):
		hazel.act("find",float(i)/20.0)
		var frame := hazel.acorn_frame()
		var paws := hazel.paws()
		for side in range(2):
			var sign_x := -1.0 if side==0 else 1.0
			var grip: Vector3 = frame*Vector3(sign_x*HAZEL.ACORN_GRIP,0,0)
			_check(paws[side].distance_to(grip)<0.001,"Both paws reach the larger acorn")
	hazel.free()
	if failures==0:
		print("PASS: Hazel's acorn, leaf clearance and paw contact")
	quit(1 if failures else 0)
