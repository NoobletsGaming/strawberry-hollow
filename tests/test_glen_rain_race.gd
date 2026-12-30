extends "res://tests/sandboxed_test.gd"
## The actual folded outline must clear both arches at every permitted fill.
const TRACK := preload("res://features/hollow/glen/rain/race.gd")
const ARCH := preload("res://features/hollow/glen/rain/root_arch.gd")
const PAPER := preload("res://features/hollow/glen/rain/fold_boat.gd")
const CHANNEL := TRACK.R
const CLOCK := TRACK.W
const STEPS := 720
var failures := 0
var checks := 0

func _init() -> void:
	_run.call_deferred()

func _check(success: bool,note: String) -> void:
	checks += 1
	if not success:
		if failures < 5:
			push_error(note)
		failures += 1

func _run() -> void:
	var worst := .0
	for lane in [-1,1]:
		var side := 0 if lane<0 else 1
		var arch := ARCH.arch_centre(lane)
		for fill in range(CLOCK.LIFT,CLOCK.DEEP+1):
			var level := float(fill)/CLOCK.DEEP
			var water := CHANNEL.water_mark(lane,level)
			var last := TRACK.frame(side,level,0.0)
			var passed := 0
			for i in STEPS+1:
				var tick := float(i)/STEPS
				var at := TRACK.frame(side,level,tick,6.0*tick)
				var p := at.origin
				_check(at.is_finite() and absf(at.basis.determinant()-1.0) < 0.0001,"One rigid transform")
				if i > 0:
					worst = maxf(worst,last.basis.z.angle_to(at.basis.z))
					_check(last.origin.distance_to(p)<.027,"Continuous drift %s / %s"%[last.origin,p])
					_check(last.basis.z.angle_to(at.basis.z)<.055,"No sudden turn at %.3f"%tick)
				last = at
				for pt: Vector3 in PAPER.R:
					var edge: Vector3 = at*pt
					if absf(edge.z-arch.z)<.14:
						passed += 1
						_check(absf(edge.x-arch.x)<ARCH.CLEAR_HALF_WIDTH and edge.y<CHANNEL.LEVEL_HIGH+ARCH.CLEAR_HEIGHT,
							"Moving paper through the root")
					if edge.z < -5.87:
						_check(absf(edge.x) < TRACK.L.RAFT_X-TRACK.L.RAFT_HALF.x-.008,
							"Give the landing room %s"%edge)
				if tick>.34:
					var norm := Vector2((p.x-water.x)/CHANNEL.POOL_RADIUS.x,(p.z-water.z)/CHANNEL.POOL_RADIUS.y)
					_check(norm.length()<.66 and p.y-.014 <= water.y+.001 and p.y>water.y+.003,"Turn on the surface")
				if i in [0,83,204,472,716]:
					var d := {"rain":{"cast":14192},"minute":14193+tick*(CLOCK.TOW-1)}
					var restored: Dictionary = JSON.parse_string(JSON.stringify(d))
					var moved := TRACK.frame(side,level,CLOCK.phase(restored),6.0*tick)
					_check(moved.origin.distance_to(p)<.0003 and moved.basis.z.distance_to(at.basis.z)<.0003,
						"Same bow and position on reload")
			_check(passed>0 and last.basis.z.z>.98,"Under the arch, then facing upstream")
	print("Skiff course checks ",checks," failures ",failures," max angle step ",worst)
	quit(1 if failures else 0)
