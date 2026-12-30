extends "res://tests/sandboxed_test.gd"
## Check the actual swept mesh as well as the boat frames. Run with the
## private guarded runner after mounting runnels and the arch.

const ARCH := preload("res://features/hollow/glen/rain/root_arch.gd")
const RILL := preload("res://features/hollow/glen/rain/runnels.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 15:
			push_error("FAIL: " + label)

## A triangle can enter the clearance strip even if none of its vertices
## lie inside it. Check its edges where they cross the strip's boundaries.
func _triangle_clear(a: Vector3, b: Vector3, c: Vector3, lo: float, hi: float, floor_y: float) -> bool:
	for p: Vector3 in [a, b, c]:
		if p.x >= lo and p.x <= hi and p.y < floor_y:
			return false
	for edge: Vector2i in [Vector2i(0, 1), Vector2i(1, 2), Vector2i(2, 0)]:
		var vertices: Array[Vector3] = [a, b, c]
		var p := vertices[edge.x]
		var q := vertices[edge.y]
		if absf(q.x-p.x) < 0.000001:
			continue
		for x: float in [lo, hi]:
			var t := (x-p.x)/(q.x-p.x)
			if t > 0.0 and t < 1.0 and lerpf(p.y, q.y, t) < floor_y:
				return false
	return true

func _run() -> void:
	var rill := RILL.new()
	root.add_child(rill)
	rill.setup()
	var arch := ARCH.new()
	rill.add_child(arch)
	arch.setup(rill)
	var count := arch.get_child_count()
	arch.setup(rill)
	_check(count == 2 and arch.get_child_count() == count, "One mesh per arch, setup is idempotent")
	_check(arch.find_children("*", "CollisionObject3D", true, false).is_empty(), "Arch has no collision")
	_check(not arch.is_processing() and not arch.is_physics_processing(), "No autonomous processing")
	arch.set_arch_visible(ARCH.LEFT, false)
	var west := arch.get_node("WestRoot") as MeshInstance3D
	var east := arch.get_node("EastRoot") as MeshInstance3D
	_check(not west.visible and east.visible, "Cutaways are independent")
	arch.set_arch_visible(ARCH.LEFT, true)
	arch.set_season(2)
	var triangles := 0
	_check(absf(ARCH.root_point(ARCH.LEFT, 0.25).y - ARCH.root_point(ARCH.RIGHT, 0.25).y) > 0.04,
		"The two roots have distinct gestures")
	for side: int in [ARCH.LEFT, ARCH.RIGHT]:
		var centre := ARCH.arch_centre(side)
		var lo := centre.x-ARCH.CLEAR_HALF_WIDTH
		var hi := centre.x+ARCH.CLEAR_HALF_WIDTH
		var floor_y := RILL.LEVEL_HIGH+ARCH.CLEAR_HEIGHT
		var item := arch.get_node("WestRoot" if side < 0 else "EastRoot") as MeshInstance3D
		var arrays := item.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kinds: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var moss_vertices := 0
		var loose_vertices := 0
		var wrap_vertices := 0
		for kind: Vector2 in kinds:
			if absf(kind.x - 2.0) < 0.05:
				moss_vertices += 1
			elif absf(kind.x - 5.0) < 0.05:
				loose_vertices += 1
			elif kind.x > 7.5:
				wrap_vertices += 1
		_check(moss_vertices > 700 and loose_vertices > 250 and wrap_vertices > 500,
			"Continuous moss, broad wraps and curled ends are present")
		for j in 19:
			var u := float(j + 1) / 20.0
			var t := lerpf(0.055, 0.945, u)
			var moss := ARCH._moss_point(side, u, 0.0)
			var radius := moss.distance_to(ARCH.root_point(side, t))
			_check(moss.is_finite() and radius > ARCH.root_radius(t)*0.70 and radius < ARCH.root_radius(t)*1.55,
				"Moss follows the bark continuously")
		triangles += int(ix.size()/3.0)
		for i in range(0, ix.size(), 3):
			_check(_triangle_clear(v[ix[i]], v[ix[i+1]], v[ix[i+2]], lo, hi, floor_y),
				"High-water clearance triangle %d (%s, %s, %s)" % [i, v[ix[i]], v[ix[i+1]], v[ix[i+2]]])
		var top := ARCH.crown_mark(side)
		_check(top.y > floor_y and top.is_finite(), "Crown mark is on top")
		var camera := ARCH.camera_mark(side)
		_check(absf(camera.basis.determinant()-1.0) < 0.001, "Camera frame is rigid")
		for j in 33:
			var f := ARCH.underpass_pose(side, float(j)/32.0, 1.0)
			var p := f.origin
			if absf(p.z-centre.z) < 0.43:
				# Conservative X projection of the folded boat's 0.37 × 0.59 m footprint.
				var extent := 0.185*absf(f.basis.x.x) + 0.295*absf(f.basis.z.x)
				_check(absf(p.x-centre.x)+extent < ARCH.CLEAR_HALF_WIDTH,
					"The boat fits within the measured clear strip")
		# The central acorn cup has a 0.26 m radius, clear of either root.
		var cup := Vector2(0.0, -3.73)
		for p: Vector3 in v:
			_check(Vector2(p.x, p.z).distance_to(cup) > 0.26, "Central cup is clear")
	_check(triangles < 30000, "Root arches stay within the mesh budget")
	arch.free()
	rill.free()
	print("Root arch checks ", checks, " failures ", failures, " triangles ", triangles)
	quit(1 if failures else 0)
