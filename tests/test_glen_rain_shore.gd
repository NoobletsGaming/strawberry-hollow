extends "res://tests/sandboxed_test.gd"
## Checks the pool shelf and the water mesh's hidden termination at the crest.

const RILL := preload("res://features/hollow/glen/rain/runnels.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + detail)

func _run() -> void:
	var rill := RILL.new()
	rill._paths = [rill._path(0), rill._path(RILL.LEFT), rill._path(RILL.RIGHT)]
	for side: int in [RILL.LEFT, RILL.RIGHT]:
		var centre := Vector2(float(side)*RILL.POOL_X, RILL.POOL_Z)
		for j in 96:
			var a := TAU*float(j)/96.0
			var dir := Vector2(cos(a), sin(a))
			var crest := centre + dir*RILL.POOL_RADIUS*RILL.POOL_WATER_EDGE*RILL._pool_wobble(a,side)
			# The opening toward the channel is intentionally wet.
			var inlet := crest.y > centre.y and absf(crest.x-centre.x) < 0.40
			if not inlet:
				_check(rill.surface_height(crest) > RILL.LEVEL_HIGH+0.02,
					"Pool water ends inside the raised bank")
			var bed := centre + dir*0.60
			_check(rill.surface_height(bed) < RILL.LEVEL_LOW-0.02, "The landing disk remains clear")
			if not inlet:
				var previous := RILL._pool_bank(centre+dir*RILL.POOL_RADIUS*0.64*RILL._pool_wobble(a,side),side)
				var prev_p := centre+dir*RILL.POOL_RADIUS*0.64*RILL._pool_wobble(a,side)
				for k in range(1, 41):
					var r := lerpf(0.64,RILL.POOL_CREST,float(k)/40.0)
					var p := centre+dir*RILL.POOL_RADIUS*r*RILL._pool_wobble(a,side)
					var h := RILL._pool_bank(p,side)
					var slope := absf(h-previous)/p.distance_to(prev_p)
					_check(slope < 1.85, "Inner bank rises gradually")
					previous = h
					prev_p = p
		for level: float in [0.0, 0.5, 1.0]:
			for mark: Vector3 in [RILL.pool_landing(side,level), RILL.pool_exit(side,level)]:
				_check(rill.surface_height(Vector2(mark.x,mark.z)) < mark.y-0.02,
					"Landing and exit stay wet")
	rill.free()
	if failures == 0:
		print("PASS: rain pool shelf, crest and landing clearance")
	quit(1 if failures else 0)
