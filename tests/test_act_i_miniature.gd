extends "res://tests/sandboxed_test.gd"
## Measure the disposable study in the normal Act I composition.

var failures := 0
var study: Node3D

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func _run() -> void:
	var level := (load("res://levels/act_i/act_i.tscn") as PackedScene).instantiate() as Node3D
	root.add_child(level)
	current_scene = level
	study = level.get_node("MiniatureStudy") as Node3D
	for _i in 12:
		await physics_frame
	check(study.global_position.distance_to(Vector3(217,-2,-79)) < 0.0001, "landing anchor")
	check(study.to_global(Vector3(-1.2,0.58,0)).distance_to(Vector3(215.8,-1.42,-79)) < 0.0001, "ribbon knot")
	check(study.to_global(Vector3(-1.2,0.52,0)).distance_to(Vector3(215.8,-1.48,-79)) < 0.0001, "ribbon tip")
	check(study.get_node_or_null("CatchingRoot") != null, "root collision")
	var floor_body := study.get_node("MossFloor") as StaticBody3D
	var routes := {
		"direct": [Vector2(0,0),Vector2(55,20),Vector2(115,45),Vector2(185,45),Vector2(220,55)],
		"detour": [Vector2(0,0),Vector2(55,30),Vector2(115,60),Vector2(185,55),Vector2(220,55)]
	}
	var space := study.get_world_3d().direct_space_state
	for route: String in routes:
		var marks: Array = routes[route]
		var distance := 0.0
		var samples := 0
		for i in marks.size()-1:
			var a: Vector2 = marks[i]
			var b: Vector2 = marks[i+1]
			var length := a.distance_to(b)
			distance += length
			var count := ceili(length / 1.0)
			for j in count+1:
				var p := a.lerp(b, float(j)/count)
				var origin := study.to_global(Vector3(p.x*0.01,0.04,-p.y*0.01))
				var end := study.to_global(Vector3(p.x*0.01,-0.04,-p.y*0.01))
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin,end))
				check(not hit.is_empty() and hit.get("collider") == floor_body, route+" floor "+str(p))
				if not hit.is_empty():
					check(absf((hit.position as Vector3).y - (-1.999)) < 0.0004, route+" height")
				samples += 1
		print("MINIATURE ", route, " length_cm=", distance, " samples=", samples, " seconds_at_4.5cm_s=", distance/4.5)
	var chibi := study.get_node("LandingChibi") as Node3D
	var pip := study.get_node("SeatPip") as Node3D
	var seat := study.get_node("SeatChibi") as Node3D
	var head := chibi.get_node("Head") as MeshInstance3D
	var crown: float = head.position.y + head.scale.y * 0.5
	var shoe := chibi.get_node("LeftShoe") as MeshInstance3D
	var sole: float = shoe.position.y - shoe.scale.y * 0.5
	check(absf((crown-sole)*100.0-5.0) < 0.01, "Chibi soles to crown")
	var pip_head := pip.get_node("Head") as MeshInstance3D
	var pip_shoe := pip.get_node("LeftShoe") as MeshInstance3D
	check(absf((pip_head.scale.y/2.1)/(head.scale.y/2.1)-0.8) < 0.001, "Pip head scale")
	check(absf((pip_shoe.position.y-pip_shoe.scale.y*0.5-sole)*100.0) < 0.01, "Pip sole plane")
	# The heads differ in height, so compare their horizontal centres.
	var delta := (seat.get_node("Head") as Node3D).global_position - (pip.get_node("Head") as Node3D).global_position
	check(absf(Vector2(delta.x,delta.z).length()*100.0-12.0) < 0.01, "seat separation")
	for name in ["SeatChibi","SeatPip"]:
		var foot := study.get_node(name+"/LeftShoe") as MeshInstance3D
		check(absf((foot.position.y-foot.scale.y*0.5-0.001)*100.0) < 0.02, name+" foot contact")
	print("MINIATURE measured Chibi height cm=", (crown-sole)*100.0,
		" horizontal seat separation cm=",Vector2(delta.x,delta.z).length()*100.0)
	# Sweep a vertical body clearance along the two walks. Ground and
	# characters are excluded, as the floor is tested above.
	var meshes: Array[MeshInstance3D] = []
	for child in study.get_children():
		if child is MeshInstance3D and child.mesh != null:
			meshes.append(child)
	var obstruction_count := 0
	for route: String in routes:
		var marks: Array = routes[route]
		for i in marks.size()-1:
			var a: Vector2 = marks[i]
			var b: Vector2 = marks[i+1]
			var count := ceili(a.distance_to(b) / 2.0)
			for j in count+1:
				var p := a.lerp(b,float(j)/count)
				# The final two centimetres are the intentional seated contact.
				if p.distance_to(Vector2(220,55)) <= 2.1:
					continue
				var low := study.to_global(Vector3(p.x*0.01,0.006,-p.y*0.01))
				var high := study.to_global(Vector3(p.x*0.01,0.052,-p.y*0.01))
				for mesh in meshes:
					var local_low := mesh.to_local(low)
					var local_high := mesh.to_local(high)
					if not mesh.mesh.get_aabb().intersects_segment(local_low,local_high):
						continue
					var faces := mesh.mesh.get_faces()
					for k in range(0,faces.size(),3):
						if Geometry3D.segment_intersects_triangle(local_low,local_high,faces[k],faces[k+1],faces[k+2]) != null:
							obstruction_count += 1
							print("MINIATURE obstruction ",route," at ",p," mesh=",mesh.get_path())
							break
	print("MINIATURE clearance intersections=",obstruction_count)
	check(obstruction_count == 0, "5cm body clearance")
	print("MINIATURE anchor=",study.global_position," seat spacing=12cm; Chibi=5cm Pip=4cm; failures=",failures)
	quit(1 if failures else 0)
