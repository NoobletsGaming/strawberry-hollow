extends Node3D
## The stone keeps all three makers' marks. The same two-loop knot that
## ties the bed together fastens the lip of the spring and the flasks.
const LOOM := preload("res://features/hollow/moss/loom.gd")
const WATER := preload("res://features/hollow/silk/water.gdshader")
const WELL := Vector3(26.31,2.20,-35.10)
const CUP := Vector3(0.23,0.051,0.0)
const NECK := Vector3(0.264,0.129,0.0)
const HANDLE := Vector3(-0.012,-0.015,0.0)
const POOL := Vector3(0.0,0.224,0.0)
var spring: Node3D
var ewer: Node3D
var flask: Node3D
var shell: Node3D
var stream: Node3D
var _fill: Array[Node3D] = []
var _thread: Array[Node3D] = []
var _beads: Array[Node3D] = []
var _ripples: Array[Node3D] = []
var _fall: Node3D
var _water := ShaderMaterial.new()
var _ball := SphereMesh.new()
var _wool := LOOM.new()

func _part(parent: Node3D, title: String) -> Node3D:
	var holder := Node3D.new()
	holder.name = title
	parent.add_child(holder)
	return holder

func _dew(parent: Node3D, pt: Vector3, size: Vector3) -> Node3D:
	var bead := MeshInstance3D.new()
	bead.mesh = _ball
	bead.material_override = _water
	bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(bead)
	bead.position = pt
	bead.scale = size
	return bead

func build() -> void:
	_water.shader = WATER
	_ball.radial_segments = 14
	_ball.rings = 7
	spring = _part(self,"HazelSpring")
	spring.position = WELL
	_basin()
	shell = _part(self,"PipsNutShell")
	_wool.oval(CUP - Vector3.UP*0.028, Vector3(0.076,0.034,0.064),"7d4027","d79846")
	_wool.loop(CUP,Vector3.RIGHT*0.071,Vector3.BACK*0.058,0.007,"ffda84")
	_wool.oval(CUP,Vector3(0.066,0.004,0.055),"532c1c","854425")
	for j in 3:
		_wool.oval(Vector3(0.105+0.016*j,0.01,0), Vector3(0.007,0.017,0.017),"6f4228","ffd780")
	_wool.leaf(Vector3(0.128,0.01,0),Vector3(0.086,0.053,-0.029),Vector3.BACK*0.021,Vector3.UP*0.018,"95c634",1)
	_wool.piece(shell,"WrappedHandle")
	_fill.append(_dew(shell,CUP+Vector3.UP*0.006,Vector3.ONE))
	ewer = _pitcher("Sorrel",false)
	flask = _pitcher("Chibi",true)
	stream = _part(self,"FromHandToHand")
	for i in 7:
		_thread.append(_dew(stream,Vector3.ZERO,Vector3.ONE))
	for i in 5:
		_beads.append(_dew(stream,Vector3.ZERO,Vector3.ONE))
	stream.hide()
	flask.hide()

func _basin() -> void:
	var m := _wool
	m.oval(Vector3(0,-0.01,0),Vector3(0.48,0.092,0.394),"392e1f","738f45",0,0.78,20)
	m.oval(Vector3(0,0.122,0),Vector3(0.353,0.102,0.311),"4b4538","78a598",0,0.39,20)
	for j in 17:
		var a := TAU*j/17.0
		var stem := Vector3(0.307*cos(a),0.144+0.016*sin(3*a),0.246*sin(a))
		var high := 0.086+0.017*cos(j*1.45)
		m.oval(stem,Vector3(0.103,high,0.1),"584633","b7b18b",0.32*sin(a),0.78,9)
		if j % 2:
			m.oval(stem+Vector3.UP*high*0.69,Vector3(0.111,0.054,0.099),"56762d","a2bb41",0.24*cos(a),0.87,9)
	# A bent reed conducting water out of the bank. Leave the front
	# stones flat enough for a small hand to reach across.
	var reed := Vector3(-0.13,0.38,-0.084)
	m.cord([Vector3(-0.15,0.02,-0.25),Vector3(-0.15,0.32,-0.29),Vector3(-0.14,0.42,-0.21),reed],
		[0.068,0.052,0.041,0.039],"916739",10)
	for j in 2:
		m.loop(reed+Vector3(0,0.008*j,-0.024*j),Vector3.RIGHT*0.039,Vector3.UP*0.036,0.007,"eda759")
		m.loop(Vector3(0.11+0.062*j,0.186,0.323),Vector3.RIGHT*0.034,Vector3.UP*0.028,0.006,"f2bf63")
	m.cord([Vector3(0.062,0.21,0.32),Vector3(0.14,0.17,0.335),Vector3(0.144,0.113,0.343)],[0.007],"fde3a6")
	for j in 8:
		var a := PI+0.43*j
		var root := Vector3(0.30*cos(a),0.089,0.29*sin(a))
		var top := root+Vector3(cos(a)*0.21,0.27+0.14*sin(2.4*j),sin(a)*0.17)
		m.leaf(root,top,Vector3(-sin(a),0,cos(a))*0.073,Vector3.UP*0.13,"83bc4b",2)
		if j%3 == 1:
			for k in 5:
				var ray := TAU*k/5.0
				m.oval(top+Vector3(cos(ray),sin(ray),0)*0.032,Vector3(0.038,0.017,0.016),"e79c5d","fffbc6",ray,0,7)
			m.oval(top+Vector3.BACK*0.018,Vector3.ONE*0.024,"db7418","ffdd3a")
	m.piece(spring,"TheTwoLoops")
	_dew(spring,POOL,Vector3(0.527,0.046,0.423))
	_fall = _dew(spring,reed,Vector3.ONE*0.041)
	for j in 2:
		m.loop(Vector3.ZERO, Vector3.RIGHT*0.091,Vector3.BACK*0.071,0.0028,"cefde9")
		var ring := m.piece(spring,"WideningCircle")
		ring.position = Vector3(-0.126,0.246,-0.026)
		_ripples.append(ring)

func _pitcher(title: String, guest: bool) -> Node3D:
	var jug := _part(self,title+"Flask")
	var m := _wool
	var base := Vector3(0.112,-0.024,0)
	var body := "de8444" if guest else "ba3b51"
	var shadow := "833429" if guest else "692237"
	m.oval(base,Vector3(0.094,0.113,0.091),shadow,body,0.12,0.42,19)
	m.loop(HANDLE+Vector3.RIGHT*0.040,Vector3.RIGHT*0.040,Vector3.UP*0.060,0.012,"b88540")
	m.cord([base+Vector3.UP*0.017,Vector3(0.186,0.039,0),Vector3(0.218,0.107,0),NECK],
		[0.051,0.037,0.022,0.029],"79a653",11)
	m.loop(NECK,Vector3(0.012,-0.026,0),Vector3.BACK*0.028,0.006,"ffcd60")
	for j in 2:
		m.loop(base+Vector3.UP*(0.058+0.012*j),Vector3.RIGHT*(0.085-j*0.01),Vector3.BACK*(0.081-j*0.009),0.006,"ecc176")
		m.leaf(base+Vector3.UP*0.069,base+Vector3(0.061,0.098,0.09*(-1.0 if j else 1.0)),Vector3.RIGHT*0.037,Vector3.UP*0.057,"91b94c",1)
	for j in 9:
		var a := TAU*j/9.0
		m.oval(base+Vector3(cos(a)*0.091,0.004,sin(a)*0.088),Vector3(0.006,0.018,0.006),"d79056","ffe197",0.2*sin(a),0,6)
	m.piece(jug,"HoneysuckleSpout")
	_fill.append(_dew(jug,base+Vector3.UP*0.105,Vector3.ONE))
	return jug

func levels(clock: float, cup: float, jug: float, gift: float) -> void:
	for i in 3:
		var amount: float = cup if i == 0 else (jug if i == 1 else gift)
		_fill[i].visible = amount > 0.02
		var size := Vector3(0.124,0.024,0.101) if i == 0 else Vector3(0.091,0.047,0.085)
		_fill[i].scale = size*maxf(0.02,sqrt(amount))
	var drop := fposmod(clock*0.89,1.0)
	var fall := smoothstep(0.69,1.0,drop)
	_fall.position = Vector3(-0.13,0.38,-0.084).lerp(Vector3(-0.126,0.244,-0.026),fall)
	_fall.scale = Vector3(0.034,0.047,0.034)*maxf(0.02,sqrt(drop))
	for j in 2:
		var wave := fposmod(drop+0.5*j,1.0)
		_ripples[j].scale = Vector3.ONE * (0.02+wave)
		_ripples[j].visible = wave < 0.84

func flow(start: Vector3, end: Vector3, clock: float, width: float) -> void:
	stream.visible = width > 0.01
	if not stream.visible:
		return
	var last := start
	for i in _thread.size():
		var f := float(i+1)/_thread.size()
		var at := start.lerp(end,f)
		at.y += (start.y-end.y)*f*(1.0-f)*0.68
		var axis := at-last
		var radius := (0.016 + 0.002*sin(4.0*i+clock*19.0))*width
		var piece := _thread[i]
		piece.position = last.lerp(at,0.5)
		piece.quaternion = Quaternion(Vector3.UP,axis.normalized()) if axis.length_squared()>0.000001 else Quaternion.IDENTITY
		piece.scale = Vector3(radius, maxf(0.001,axis.length()*1.29),radius)
		last = at
	for j in _beads.size():
		var t := fposmod(clock*2.75+0.2*j,1.0)
		var a := j*2.4
		_beads[j].position = end+Vector3(cos(a)*0.064*t,0.066*sin(PI*t),sin(a)*0.064*t)
		_beads[j].scale = Vector3.ONE*maxf(0.001,0.023*width*(1.0-t))
