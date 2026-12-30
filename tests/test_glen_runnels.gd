extends "res://tests/sandboxed_test.gd"
## Geometry and frame agreement for the two independently fed rain channels.

const RILL := preload("res://features/hollow/glen/rain/runnels.gd")

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + detail)

## Check the stitched ground independently of its shader and camera.
func _check_ground(mesh: Mesh) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var edges := {}
	for p: Vector3 in vertices:
		_check(p.is_finite(), "Bark vertices are finite")
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		var valid := a >= 0 and b >= 0 and c >= 0 and a < vertices.size() and b < vertices.size() and c < vertices.size()
		_check(valid, "Bark indices address real vertices")
		if not valid:
			continue
		_check((vertices[b]-vertices[a]).cross(vertices[c]-vertices[a]).y > 0.0, "Bark triangles face upward")
		for pair: Vector2i in [Vector2i(a,b), Vector2i(b,c), Vector2i(c,a)]:
			var key := Vector2i(mini(pair.x,pair.y), maxi(pair.x,pair.y))
			edges[key] = int(edges.get(key, 0))+1
	for key: Vector2i in edges:
		var a := vertices[key.x]
		var b := vertices[key.y]
		var boundary := (absf(absf(a.x)-2.15) < 0.0001 and absf(a.x-b.x) < 0.0001) or \
			(absf(a.z+7.4) < 0.0001 and absf(a.z-b.z) < 0.0001) or \
			(absf(a.z) < 0.0001 and absf(b.z) < 0.0001)
		_check(int(edges[key]) == (1 if boundary else 2), "Fine shore and coarse bank share their edges")

## The accelerated nearest search must agree with a full segment scan.
func _check_nearest(lines: Array) -> void:
	for ix in 19:
		for iz in 29:
			var p := Vector2(lerpf(-2.15,2.15,float(ix)/18.0), lerpf(-7.4,0.0,float(iz)/28.0))
			for k in 3:
				var line: PackedVector3Array = lines[k]
				var best := INF
				for j in line.size()-1:
					var a := Vector2(line[j].x,line[j].z)
					var b := Vector2(line[j+1].x,line[j+1].z)
					var d := b-a
					var u := clampf((p-a).dot(d)/maxf(0.000001,d.length_squared()),0.0,1.0)
					best = minf(best,p.distance_squared_to(a+d*u))
				var hit := RILL._nearest(p,line,k == 0)
				_check(absf(hit.x-sqrt(best)) < 0.00002, "Nearest search matches all segments")

func _run() -> void:
	var rill := RILL.new()
	root.add_child(rill)
	rill.setup()
	var children := rill.get_child_count()
	rill.setup()
	_check(rill.get_child_count() == children, "Setup builds once")
	_check(rill.find_children("*", "CollisionObject3D", true, false).is_empty(), "No collision is added")
	_check(not rill.is_processing() and not rill.is_physics_processing(), "No autonomous processing")
	_check(RILL.bounds().position.is_equal_approx(Vector3(-2.15, -0.05, -7.4)), "Bounds start at the floor")
	_check(RILL.source_point(0.0).distance_to(Vector3(0, 0.74, -1.17)) < 0.0001, "Inlet is below the leaf tip")
	_check(RILL.WICK_BASIN.distance_to(RILL.STONE_CENTRE) > 0.50, "Wick has its own space")
	_check(absf(RILL._grade_source(1.0)-RILL._grade_fork(0.0)) < 0.00001, "Inlet and fork meet")
	_check(absf(RILL._grade_fork(0.18)-RILL.channel_point(RILL.LEFT,0.18).y) < 0.00001, "Original boat grade resumes at the fork")
	var last_source := RILL._grade_source(0.0)
	var last_fork := RILL._grade_fork(0.0)
	for i in range(1, 101):
		var sy := RILL._grade_source(float(i)/100.0)
		var fy := RILL._grade_fork(float(i)/100.0)
		_check(sy <= last_source + 0.00001 and fy <= last_fork + 0.00001, "Water grade never rises downstream")
		last_source = sy
		last_fork = fy
	var e := 0.0001
	var source_slope := (RILL._grade_source(1.0)-RILL._grade_source(1.0-e))/(0.55*e)
	var fork_slope := (RILL._grade_fork(e)-RILL._grade_fork(0.0))/((1.88/0.56)*e)
	_check(absf(source_slope-fork_slope) < 0.001, "Water slopes meet at the fork")
	for line: PackedVector3Array in rill._paths:
		for p: Vector3 in line:
			_check(rill.surface_height(Vector2(p.x,p.z)) < p.y-0.012, "Continuous water above the bark bed")
	_check_nearest(rill._paths)
	# The low outer ledges leave the two handle hinges visible. The wick starts
	# in the west channel, where the water supports the rolled mat.
	for side: int in [RILL.LEFT, RILL.RIGHT]:
		var ledge := rill.surface_height(Vector2(0.665*side,-1.761))
		_check(ledge > 0.20 and ledge < 0.38, "Handle ledge stays above floor and below hinge")
		for dx: float in [-0.025, 0.0, 0.025]:
			for dz: float in [-0.035, 0.0, 0.035]:
				var under := Vector2(float(side)*(0.665+dx), -1.761+dz)
				_check(rill.surface_height(under) < 0.38, "The whole handle clears the bank")
	var wick_bed := rill.surface_height(Vector2(RILL.WICK_BASIN.x,RILL.WICK_BASIN.z))
	_check(wick_bed < RILL.WICK_BASIN.y-0.035, "Wick origin clears the bark")
	var bark := rill.get_node("HollowBark") as MeshInstance3D
	_check_ground(bark.mesh)
	var stone := rill.get_node("TurningStone") as MeshInstance3D
	var stone_vertices: PackedVector3Array = stone.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for angle: float in [-RILL.MAX_ANGLE, 0.0, RILL.MAX_ANGLE]:
		rill.present(angle, 0.0, 0.0, 0.0, 0.0)
		for side: int in [RILL.LEFT, RILL.RIGHT]:
			var local_grip := rill.stone_pose().affine_inverse()*rill.stone_grip(side)
			var closest := INF
			for p: Vector3 in stone_vertices:
				closest = minf(closest, p.distance_to(local_grip))
			_check(closest < 0.045, "Both vine grip marks touch the turning stone")
	for side: int in [RILL.LEFT, RILL.RIGHT]:
		var previous := RILL.channel_point(side, 0.0)
		for i in 49:
			var t := float(i) / 48.0
			var p := RILL.channel_point(side, t)
			_check(p.is_finite() and (i == 0 or p.z < previous.z), "Channel runs downstream")
			_check(p.x * float(side) > 0.0, "Channels remain on their own bank")
			_check(p.y <= previous.y + 0.0001, "Channel falls toward the pool")
			previous = p
			if t >= 0.18:
				_check(RILL.half_width(t) >= 0.2299, "Boat has 0.46 m of nominal clear width")
			for level: float in [0.0, 0.5, 1.0]:
				var frame := RILL.channel_pose(side, t, level)
				_check(absf(frame.basis.determinant() - 1.0) < 0.001, "Rigid channel frame")
				_check(frame.origin.is_equal_approx(RILL.channel_surface(side, t, level)), "Frame follows live water")
				if t >= 0.18:
					var a := RILL.channel_point(side, maxf(0.0, t - 0.001))
					var b := RILL.channel_point(side, minf(1.0, t + 0.001))
					var across := Vector3(-(b.z - a.z), 0.0, b.x - a.x).normalized()
					for offset: float in [-0.20, 0.0, 0.20]:
						var q := frame.origin + across * offset
						_check(rill.surface_height(Vector2(q.x, q.z)) < q.y - 0.012,
							"The moving boat clears the channel bed")
		for level: float in [0.0, 0.5, 1.0]:
			var water := RILL.water_mark(side, level)
			_check(water.y >= RILL.LEVEL_LOW - 0.0001 and water.y <= RILL.LEVEL_HIGH + 0.0001, "Pool level is bounded")
			for j in 16:
				var a := TAU * float(j) / 16.0
				var q := Vector2(water.x + 0.60 * cos(a), water.z + 0.60 * sin(a))
				_check(rill.surface_height(q) < water.y - 0.02, "Pool fits a 0.60 m radius")
			for q: Vector3 in [RILL.pool_landing(side, level), RILL.pool_exit(side, level)]:
				_check(rill.surface_height(Vector2(q.x, q.z)) < q.y - 0.02, "Pool landing and exit are wet")
	rill.set_season(3)
	rill.present(RILL.MAX_ANGLE * 2.0, 1.0, 0.0, 1.0, 0.0)
	var west := rill.get_node("WestRill") as MeshInstance3D
	var east := rill.get_node("EastRill") as MeshInstance3D
	var frog_pool := rill.get_node("FrogPool") as MeshInstance3D
	var nursery := rill.get_node("NurseryPool") as MeshInstance3D
	var inlet := rill.get_node("RainInlet") as MeshInstance3D
	_check(is_equal_approx(rill.stone_pose().basis.get_euler().y, RILL.MAX_ANGLE), "Stone angle clamps to the left")
	_check(west.visible and not east.visible, "Flows are independent")
	_check(is_equal_approx(frog_pool.position.y, RILL.LEVEL_HIGH), "West level rises independently")
	_check(is_equal_approx(nursery.position.y, RILL.LEVEL_LOW), "East level stays low")
	var grip := rill.stone_grip(RILL.LEFT)
	_check((rill.stone_pose().affine_inverse() * grip).distance_to(Vector3(-0.27, 0.085, 0.0)) < 0.0001, "Grip follows the stone")
	rill.present(-RILL.MAX_ANGLE * 2.0, 0.0, 0.75, 0.0, 1.0)
	_check(is_equal_approx(rill.stone_pose().basis.get_euler().y, -RILL.MAX_ANGLE), "Stone angle clamps to the right")
	_check(not west.visible and east.visible, "The other branch can run alone")
	rill.present(0.0, 0.0, 0.0, 0.0, 0.0)
	_check(not inlet.visible, "No incoming water when both branches stop")
	var triangles := 0
	for node: Node in rill.get_children():
		if node is MeshInstance3D:
			var mesh: Mesh = (node as MeshInstance3D).mesh
			for i in mesh.get_surface_count():
				var arrays := mesh.surface_get_arrays(i)
				var indices: Variant = arrays[Mesh.ARRAY_INDEX]
				var count: int = indices.size() if indices != null and indices.size() > 0 else arrays[Mesh.ARRAY_VERTEX].size()
				triangles += int(float(count) / 3.0)
	_check(triangles < 50000, "Static art stays within its triangle budget")
	rill.free()
	print("Rain rill checks ", checks, " failures ", failures, " triangles ", triangles)
	quit(1 if failures else 0)
