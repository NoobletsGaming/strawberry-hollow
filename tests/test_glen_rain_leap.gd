extends "res://tests/sandboxed_test.gd"
## The greeting leap clears the actual folded paper, including the hind toes.
## The boat and frog are sampled in the same frame as race.greeting().

const TRACK := preload("res://features/hollow/glen/rain/race.gd")
const PAPER := preload("res://features/hollow/glen/rain/fold_boat.gd")
const FROG := preload("res://features/hollow/glen/visitors/rain/acorn_frog.gd")
const TIMES := [0.0, 0.37, 1.19, 1.781, 2.73, 5.617]
const STEPS := 80
const CLEARANCE := 0.002
var failures := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		if failures < 5:
			printerr("FAIL: " + detail)
		failures += 1

## The 18 triangles used by the fully folded floor and walls. Decorative
## strokes are deliberately excluded because they sit on these surfaces.
func _paper_faces() -> Array[PackedVector3Array]:
	var faces: Array[PackedVector3Array] = []
	for i in 6:
		var j := (i + 1) % 6
		var a: Vector3 = PAPER._bottom(i, 4)
		var b: Vector3 = PAPER._bottom(j, 4)
		var c: Vector3 = PAPER._rim(i, 4)
		var d: Vector3 = PAPER._rim(j, 4)
		faces.append(PackedVector3Array([Vector3(0, -0.014, 0), b, a]))
		faces.append(PackedVector3Array([a, b, d]))
		faces.append(PackedVector3Array([a, d, c]))
	return faces

## Highest paper surface at an XZ point, or -INF outside the folded sheet.
## Checking the sign also catches a foot that has gone entirely below it.
func _surface_y(p: Vector3, faces: Array[PackedVector3Array]) -> float:
	var highest := -INF
	for face: PackedVector3Array in faces:
		var a := face[0]
		var b := face[1] - a
		var c := face[2] - a
		var det := b.x * c.z - b.z * c.x
		if absf(det) < 0.00000001:
			continue
		var x := p.x - a.x
		var z := p.z - a.z
		var u := (x * c.z - z * c.x) / det
		var v := (b.x * z - b.z * x) / det
		if u >= 0.0 and v >= 0.0 and u + v <= 1.0:
			highest = maxf(highest, a.y + u * b.y + v * c.y)
	return highest

func _overlap_xz(a: AABB, b: AABB) -> bool:
	return (a.position.x <= b.end.x and a.end.x >= b.position.x
		and a.position.z <= b.end.z and a.end.z >= b.position.z)

## Vertices are taken from the actual sculpted foot meshes. Return the lowest
## signed vertical separation over their projected overlap with the paper.
func _gap(frog: FROG, boat: Transform3D, faces: Array[PackedVector3Array]) -> float:
	var to_boat := boat.affine_inverse() * frog.frog_frame()
	var sheet := AABB(Vector3(-0.186, -1, -0.296), Vector3(0.372, 2, 0.592))
	var lowest := INF
	for limb: Dictionary in frog._limbs:
		for key: String in ["hind", "fore"]:
			var foot := limb[key] as Node3D
			var skin := foot.get_child(0) as MeshInstance3D
			var frame := to_boat * foot.transform * skin.transform
			var box: AABB = frame * skin.mesh.get_aabb()
			if not _overlap_xz(box, sheet):
				continue
			var vertices: PackedVector3Array = skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for vertex: Vector3 in vertices:
				var point := frame * vertex
				if point.x < sheet.position.x or point.x > sheet.end.x or point.z < sheet.position.z or point.z > sheet.end.z:
					continue
				var height := _surface_y(point, faces)
				if height > -INF:
					lowest = minf(lowest, point.y - height)
	return lowest

func _run() -> void:
	var frog := FROG.new()
	root.add_child(frog)
	var faces := _paper_faces()
	var best := INF
	for side in 2:
		var lane := TRACK.sign_for(side)
		for fill in range(TRACK.W.LIFT, TRACK.W.DEEP + 1):
			var level := float(fill) / TRACK.W.DEEP
			var land := TRACK.dive_point(lane, level)
			var end := TRACK.swim_end(lane, level)
			_check(end.z > land.z, "Swimming continues away from the bow")
			frog.setup(land, end)
			frog.cup_pose(Transform3D.IDENTITY, false)
			frog.ride_pose(Transform3D.IDENTITY, 0.0)
			for time: float in TIMES:
				var boat := TRACK.frame(side, level, 1.0, time)
				var raft: Transform3D = TRACK.L._raft_pose(lane, level, time)
				var perch := raft * Vector3(0.013, 0.140, -0.035)
				frog.inspect(Transform3D(Basis(Vector3.UP, -1.81 * lane), perch), 1.0)
				var gaze := Vector3(lane * 1.76, 0.84, -4.86)
				for i in STEPS + 1:
					var u := float(i) / STEPS
					var age := 1.89 + 0.59 * u
					frog.pose(time, smoothstep(1.61, 2.025, age), u, 0.0, 0.0 if i == STEPS else -1.0, gaze)
					var gap := _gap(frog, boat, faces)
					best = minf(best, gap)
					_check(gap >= CLEARANCE, "Foot through paper: side %s fill %s time %s leap %s gap %s" % [side, fill, time, u, gap])
				# Check the swim away from the splash as well as the leap.
				for i in 21:
					var age := float(i) * 1.6 / 20.0
					frog.pose(time, 1.0, 1.0, smoothstep(0.17, 1.51, age), age if age < 1.0 else -1.0, gaze)
					var gap := _gap(frog, boat, faces)
					best = minf(best, gap)
					_check(gap >= CLEARANCE, "Swimming foot through paper")
	# Negative control uses the previous water mark. Sample the last part of
	# the leap, since the kick and boat bob change the moment of contact.
	for side in 2:
		var lane := TRACK.sign_for(side)
		var level := 5.0 / TRACK.W.DEEP
		var old_land := TRACK.R.water_mark(lane, level) + Vector3(-0.27 * lane, 0, -0.20)
		frog.setup(old_land, TRACK.swim_end(lane, level))
		var old_gap := INF
		for time: float in [0.0, 1.781]:
			var raft: Transform3D = TRACK.L._raft_pose(lane, level, time)
			frog.inspect(Transform3D(Basis(Vector3.UP, -1.81 * lane), raft * Vector3(0.013, 0.140, -0.035)), 1.0)
			for i in 11:
				var u := 0.90 + float(i) * 0.01
				frog.pose(time, smoothstep(1.61, 2.025, 1.89 + 0.59 * u), u, 0.0,
					0.0 if i == 10 else -1.0, Vector3(lane * 1.76, 0.84, -4.86))
				old_gap = minf(old_gap, _gap(frog, TRACK.frame(side, level, 1.0, time), faces))
		_check(old_gap < 0.0, "Old landing must reproduce the foot overlap")
	_check(best < INF, "The sweep sampled the folded sheet under the feet")
	frog.free()
	print("Rain leap checks ", checks, " failures ", failures, " least sampled paper clearance ", best)
	quit(1 if failures else 0)
