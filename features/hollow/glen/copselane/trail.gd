extends MeshInstance3D
## A sprig of the familiar colour by the bed, and on a later morning a
## broken trail of petals along the real prints. Nothing is removed from home.
const PRESS := preload("res://features/hollow/glen/copselane/pressed.gd")
const LEAVES := preload("res://features/hollow/glen/copselane/turn.gd")
const B := PRESS.SEEDS
var motif := ""
var carried := false

func setup() -> void:
	name = "SheBroughtItBack"
	var mat := ShaderMaterial.new()
	mat.shader = PRESS.PAINT
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()

func remember(code: String, later: bool) -> void:
	if motif==code and carried==later:
		return
	motif = code
	carried = later
	visible = B.valid(code)
	if not visible:
		mesh = null
		return
	var spread := PRESS.Page.new()
	var marks := B.gene(code,B.MARKS)
	var shape := B.gene(code,B.SHAPE)
	var phase := float(B.gene(code,B.SCENT))*.97
	var at := [Vector2(.471,-.114),Vector2(-.485,-.18),Vector2(.4,.236),Vector2(-.348,.289)]
	for i in at.size():
		for j in 2:
			var a := 2.39996*i+phase+j*.57
			_drop(spread,Vector2(at[i])+Vector2.from_angle(a)*.073*j,a+.54,marks,shape)
	if later:
		for i in 11:
			var t := .018+.082*i
			var dir := (LEAVES.trail_point(t+.01)-LEAVES.trail_point(t)).normalized()
			var mark := LEAVES.trail_point(t)
			var side := .24+.087*cos(phase+2.3*i)
			mark += dir.orthogonal()*side*(-1. if i%3==0 else 1.)
			_drop(spread,mark,i*2.399+phase,marks,shape)
	mesh = spread.finish()

func _drop(b: PRESS.Page,centre: Vector2,a: float,tint: int,family: int) -> void:
	var along := Vector2.from_angle(a)
	var width: float = [.027,.019,.024,.035,.018,.019][family]
	var size: float = [.083,.079,.074,.07,.088,.092][family]
	var u: Color = PRESS.GRAIN.DARK[tint]
	var v: Color = PRESS.GRAIN.LIGHT[tint]
	var first := b.n
	for i in 8:
		var t := float(i)/7.
		var wave := maxf(.0,sin(PI*t))
		for j in 5:
			var across := .5*j-1.
			var p := centre + along*size*(t-.5)
			p += along.orthogonal()*width*(across*(.01+sqrt(wave)*(.55+.8*t))+.21*wave)
			var y := LEAVES._ground(p)+.006+.006*across*across*wave+.023*pow(t,4.)
			var tint_here := u.lerp(v,.12+.75*t)
			if j==2 and tint in [1,5]:
				tint_here = v
			if tint==4 and i in [3,5] and j in [1,3]:
				tint_here = u.darkened(.5)
			b.v(Vector3(p.x,y,p.y),Vector2(across,t),3.,tint_here)
			if i>0 and j>0:
				var k := first+(i-1)*5+j-1
				b.strip(k,k+5)
