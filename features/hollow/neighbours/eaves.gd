extends Node3D
## Two cups turned upside down after tea. Mount at identity directly under
## terrain.reed_bank. Its +Z faces out of the door. The nursery lift takes
## all non-collider children with it, so keep this node when the bank moves.
## Caller owns earned visibility and passes a flying bee near the door.
## Local swept bounds in metres: X [-0.52,-0.20], Y [0.32,0.71], Z [0.31,0.57].
const LOOM := preload("res://features/hollow/moss/loom.gd")
const HANG := [Vector3(-0.426,0.562,0.402),Vector3(-0.291,0.566,0.464)]
const RIBS := 24
const TURN := -0.43
var _cups: Array[MeshInstance3D] = []
var _time := 0.0
var settle := 0.0
var _flutter := 3.0
var _near := false


func setup() -> void:
	if not _cups.is_empty():
		return
	var m := LOOM.new()
	_yoke(m)
	_cup(m,0,0.097,1.0)
	_cup(m,1,0.061,0.91)


func _yoke(m: LOOM) -> void:
	# Wrap the last left straw in DryThatch, just in from its cut end.
	var straw := Vector3(-0.344,0.657,0.404)
	var tie := Vector3(0.025,-0.021,0)
	for i in 2:
		m.loop(straw+Vector3(0.006,0.007,0)*i,tie,Vector3.BACK*0.033,0.005,"d25c47")
	var bend := Vector3(-0.360,0.554,0.433)
	m.cord([straw+tie,Vector3(-0.333,0.594,0.420),bend],[0.006],"e4a94b")
	m.cord([HANG[0]+Vector3(-0.019,0.008,-0.008),HANG[0],bend,HANG[1],
		HANG[1]+Vector3(0.016,0.010,0.008)],[0.004,0.007,0.009,0.007,0.004],"91512b")
	for hook: Vector3 in HANG:
		m.oval(hook,Vector3(0.010,0.011,0.010),"9d492e","efad54",0,0.15,8)
	m.oval(bend,Vector3(0.014,0.012,0.012),"9c3627","f46845",0,0.18,9)
	m.piece(self,"LastStraw")


func _cup(m: LOOM, i: int, length: float, size: float) -> void:
	# The off-centre stalk tips the open lip towards the path. The amber
	# clapper hangs straight down, a little below the dark hollow.
	var stem := Vector3.DOWN*length
	var tilt := Basis(Vector3.RIGHT,-0.37-0.06*i)*Basis(Vector3.BACK,0.09-0.16*i)
	var rim := stem-tilt.y*(0.059*size)
	m.cord([Vector3.ZERO,stem],[0.0046,0.0040],"ffdc87",6)
	m.cord([rim+tilt.y*(0.041*size),stem-Vector3(0.004,0.004,0),stem],
		[0.008,0.005,0.004],"955229",6)
	_shell(m,rim,tilt,size)
	var drop := stem+Vector3.DOWN*(0.088*size)
	m.cord([stem+Vector3.DOWN*0.012,drop],[0.0027],"edc168",5)
	m.oval(drop,Vector3(0.012,0.016,0.012)*size,"df5628","ffe498",0,0.07,9)
	m.oval(drop+Vector3(-0.003,0.006,0.010)*size,Vector3.ONE*0.004*size,"ffd678","fff9cf",0,0,6)
	var cup := m.piece(self,"LongDrop" if i == 0 else "ShortDrop")
	cup.position = HANG[i]
	cup.basis = Basis(Vector3.UP,TURN)
	_cups.append(cup)


func _shell(m: LOOM, rim: Vector3, tilt: Basis, size: float) -> void:
	# Trace the inside of an acorn cap down to the rolled lip and back
	# over the scales. The two offset rows of raised tips catch the light.
	const PROFILE := [
		Vector2(0.001,0.039),Vector2(0.022,0.034),Vector2(0.038,0.019),
		Vector2(0.043,0.002),Vector2(0.045,0.000),Vector2(0.049,0.001),
		Vector2(0.050,0.005),Vector2(0.050,0.021),Vector2(0.047,0.022),
		Vector2(0.043,0.031),Vector2(0.038,0.032),Vector2(0.030,0.040),
		Vector2(0.017,0.045),Vector2(0.001,0.046)]
	const DYE := ["3a2017","52291c","7c4025","b95c27","ffc076","fff5c6","245139",
		"599653","ffdc7a","ba552e","ffc36e","b3552c","ef9346","913725"]
	for k in PROFILE.size():
		var p: Vector2 = PROFILE[k]
		var tint := Color(DYE[k])
		for j in RIBS:
			var a := TAU*j/RIBS
			var tooth := 1.0 if (k == 8 and j%3 == 0) or (k == 10 and j%3 == 1) else 0.0
			var radial := Vector3(cos(a),0,sin(a))
			var point := radial*(p.x+0.002*tooth)+Vector3.UP*(p.y-0.003*tooth)
			m._point(rim+tilt*point*size,tint.lightened(0.07*tooth))
		if k:
			m._row(RIBS)
	# Gold crosses on the same green as the two satchels. Bury both
	# ends of each stitch in the band and pass one strand over the other.
	for patch in 6:
		for side: float in [-1.0,1.0]:
			var thread: Array[Vector3] = []
			for n in 3:
				var a := TAU*patch/6.0+side*(n-1)*0.19
				var r := 0.052+0.001*side if n == 1 else 0.048
				var stitch := Vector3(r*sin(a),0.005+0.008*n,r*cos(a))
				thread.append(rim+tilt*stitch*size)
			m.cord(thread,[0.0034*size],"ffec97",6)


func advance(delta: float, near_door: bool) -> void:
	if delta <= 0.0 or _cups.is_empty():
		return
	var dt := minf(delta,0.1)
	settle = minf(1.0,settle+dt)
	_time = fmod(_time+dt,TAU*10.0)
	_flutter = minf(3.0,_flutter+dt)
	if near_door and not _near and _flutter > 2.2:
		_flutter = 0.0
	_near = near_door
	for i in 2:
		# A passing wing reaches the lighter cap a moment later. Both
		# pivot at their own knot, even while riding the nursery basket.
		var t := maxf(0.0,_flutter-0.075*i)
		var wave := exp(-2.25*t)*sin((8.7+1.4*i)*t)*(1.0-smoothstep(1.85,2.12,t))
		var breeze := 0.040*sin(2.1*_time+0.31*i)+0.017*sin(3.7*_time-0.42*i)
		var sway := breeze+(0.15+0.02*i)*wave
		var nod := 0.024*sin(2.7*_time+0.26*i)+0.061*wave
		_cups[i].basis = Basis(Vector3.UP,TURN)*Basis(Vector3.BACK,sway)*Basis(Vector3.RIGHT,nod)
