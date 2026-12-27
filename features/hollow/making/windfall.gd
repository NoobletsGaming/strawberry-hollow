extends MeshInstance3D
## One loose leaf visits the western seam. The body supplies footfalls in
## bridge space. The renderer follows them without influencing the player.
const BLADE := preload("res://features/hollow/making/hazel_leaf.gd")
var phase := &"still"
var resting := Vector3.ZERO
var tucked := Vector3.ZERO
var _lip := Vector3.ZERO
var _span := 0.0
var _half := 0.0
var _direction := 0
var _mask := 0
var _previous := Vector3.INF
var _aim := 0.0
var _travel := 0.0
var _gust := 0.0
var _time := 0.0
var _stir := 0.0
var _paper: ShaderMaterial


func setup(lip: Vector3, span: float, width: float, tie: Vector3) -> void:
	_lip = lip
	_span = span
	_half = width * 0.5
	resting = lip + Vector3(-0.30,0.013,span+0.29)
	# The left loop is centred 55 mm west and 77 mm towards home.
	tucked = tie + Vector3(-0.049,0.015,-0.071)
	_paper = ShaderMaterial.new()
	_paper.shader = preload("res://features/hollow/making/windfall.gdshader")
	mesh = BLADE.build(_paper)
	extra_cull_margin = 0.08
	_pose()


func _release() -> void:
	_direction = 0
	_mask = 0
	_previous = Vector3.INF
	_aim = 0.0
	phase = &"still"


# Called once per physics step with Chibi's grounded position only. A
# landing halfway across cannot start a sequence. Standing, backing up
# on the same four boards or losing the render cadence are all harmless.
func foot(feet: Vector3, grounded: bool) -> void:
	if phase == &"caught":
		return
	var p := feet-_lip
	var over := p.z >= 0.0 and p.z <= _span
	if not grounded or not p.is_finite() or absf(p.y) > 0.085 \
			or absf(p.x) > (_half if over else 0.72) or p.z < -1.85 or p.z > _span+1.85:
		_release()
		return
	if _previous.is_finite() and feet.distance_to(_previous) > 0.42:
		_release()
	_previous = feet
	if p.z <= -0.09:
		if _direction == -1 and _mask == 15:
			phase = &"caught"
			_aim = _span
			return
		_direction = 1
		_mask = 0
	elif p.z >= _span+0.09:
		if _direction == 1 and _mask == 15:
			_direction = -1
			_stir = 0.95
		if _direction == -1:
			phase = &"stir"
			_mask = 0
			_aim = 0.0
	elif over and _direction != 0:
		_mask |= 1 << clampi(floori(p.z*4.0/_span),0,3)
		if _direction == -1:
			phase = &"riding"
			var back := _span-p.z
			# A draught just ahead of Chibi. The stem cannot reach the
			# knot until she actually steps off the last panel.
			_aim = minf(_span-0.44,back+0.75*smoothstep(0.0,0.72,back))


func advance(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return
	if _aim == _travel and _gust <= 0.0 and _stir <= 0.0:
		return
	_time += delta
	_stir = maxf(0.0,_stir-delta)
	var drift := _aim-_travel
	_travel = move_toward(_travel,_aim,delta*(2.8 if drift < 0.0 else 6.6))
	var push := clampf(absf(drift)*6.0,0.0,1.0)
	_gust = move_toward(_gust,push,delta*(6.8 if push > _gust else 1.82))
	_pose()


func _pose() -> void:
	var p := _travel/_span
	var rip := sin(3.9*_time+2.1*_travel)
	var tuck := smoothstep(_span-0.68,_span,_travel)
	var start := smoothstep(0.0,0.48,_travel)
	var lifted := _gust*start*(1.0-tuck)
	var stir := sin(PI*_stir/0.95)
	var sway := 0.5+0.5*sin(6.4*_time+_travel)
	var at := resting.lerp(tucked,p)
	# Let the breeze carry the crown over the stream. When it drops,
	# the broad part comes back to rest on the selvedge.
	at.x = lerpf(at.x,_lip.x-0.405,start*(1.0-tuck))
	at.x -= lifted*(0.23+0.13*rip)
	at.y = lerpf(at.y,_lip.y+0.046,start*(1.0-tuck))
	at.y += lifted*(0.21+0.23*sway)+0.037*stir
	var yaw := lerpf(lerpf(4.04,1.48,start),2.69,tuck)+0.76*lifted*rip+0.32*stir
	var roll := lifted*(0.27+0.86*sin(7.6*_time))+0.31*stir
	var tilt := 0.10*tuck+lifted*(0.16+0.27*rip)+0.18*stir
	basis = Basis(Vector3.UP,yaw)*Basis(Vector3.BACK,tilt)*Basis(Vector3.RIGHT,roll)
	position = at
	_paper.set_shader_parameter("flex",0.038*lifted*sin(9.3*_time)+0.019*stir)
