extends "res://tests/sandboxed_test.gd"
## Camera occlusion is disposable and independent of the walk collision.
const LAND := preload("res://features/hollow/glen/land/clearing.gd")
const LENS := preload("res://features/hollow/glen/trail_camera.gd")
const BANK := preload("res://features/hollow/glen/land/fern_bank.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ",label)
	else:
		failures += 1
		push_error(label)

func _run() -> void:
	var field := LAND.new()
	root.add_child(field)
	field.setup()
	field.advance(0.2,8,0,2)
	var arm := SpringArm3D.new()
	root.add_child(arm)
	arm.collision_mask = 37
	var lens := LENS.new()
	lens.mount(field,arm)
	var p := BANK.still_view()
	lens.advance(p,1)
	_expect(arm.collision_mask == 37 and lens.triangles == 0,"Remain dormant behind a closed gate")
	lens.advance(Vector3(31.66,2.2,-35.4),0)
	await physics_frame
	await physics_frame
	var core := Vector3(38.4,2.24,-37.85)
	for pos: Vector3 in [core,Vector3(31.48,2.24,-35.4),Vector3(47.94,2.24,-41.61)]:
		var first := PhysicsRayQueryParameters3D.create(pos+Vector3.UP*.93,pos-Vector3.UP*1.12,LENS.BIT)
		var result := field.get_world_3d().direct_space_state.intersect_ray(first)
		_expect(result.get("collider") == lens._body and result.position.y >= 2.194 and result.position.y < 2.38,"A camera sees the garden on the first frame %s" % pos)
	_expect(arm.collision_mask == (37|LENS.BIT),"Camera already protected before repair")
	var total := 0
	var peak := 0
	var calls := 0
	while lens._next < LENS.PATHS.size() and calls < 192:
		calls += 1
		var path: String = LENS.PATHS[lens._next]
		var before := Time.get_ticks_usec()
		var earlier := lens.triangles
		lens.advance(Vector3(38,2.2,-36),2)
		var us := Time.get_ticks_usec() - before
		if us > peak:
			print(path," peak ",us," us, ",lens.triangles-earlier," additional faces")
			peak = us
		total += us
	print("Shell time ",total," us across ",calls," frames, ",lens.triangles," faces")
	_expect(lens._next == LENS.PATHS.size(),"The full walk is covered during a normal approach")
	await physics_frame
	await physics_frame
	var query := PhysicsRayQueryParameters3D.create(p+Vector3.UP*.48,p-Vector3.UP*.68,LENS.BIT)
	var hit := field.get_world_3d().direct_space_state.intersect_ray(query)
	_expect(lens.triangles > 0 and hit.get("collider") == lens._body and arm.collision_mask == (37|LENS.BIT),"The lens sees the slope and keeps its other masks")
	_expect(lens._body.collision_mask == 0 and lens._body.collision_layer == LENS.BIT,"No foot or action collisions on the camera shell")
	arm.collision_mask |= 1024
	lens.advance(Vector3(20,2.2,-32),2)
	_expect(arm.collision_mask == 1061,"Walking out still respects an unrelated change")
	lens.advance(p,2)
	lens.release()
	_expect(arm.collision_mask == 1061,"Reset removes only the borrowed layer")
	arm.collision_mask |= LENS.BIT
	var other := LENS.new()
	other.mount(field,arm)
	other.advance(Vector3(36,2.2,-40),2)
	other.release()
	_expect(arm.collision_mask == (1061|LENS.BIT),"A layer already in use is left untouched")
	arm.queue_free()
	field.queue_free()
	await process_frame
	quit(1 if failures else 0)
