extends Node3D
## A single folding stool made of hazel, with a pressed, ribbed leaf on
## top. The sheet sits on the middle vein. Both ends stay inside the lip.
const SC := preload("res://features/hollow/glen/land/sculpt.gd")
const TISSUE := preload("res://features/hollow/glen/rain/fold_mat.gdshader")
const ROWS := 34
const COLS := 24
const HEIGHT := .485
const LEAF := Color("728b42")
const TINT := Color("a1ad58")
const VEIN := Color("a6ae62")
const HAZEL := Color("a26336")
const FLAX := Color("d4a355")

var _season := 0
var _material: ShaderMaterial

## Alpha identifies the material in the combined mesh. The shader stays
## opaque, so the leaf and its woven supports can share one draw.
func _tint(colour: Color, tissue: float) -> Color:
	var linear := colour.srgb_to_linear()
	linear.a = tissue
	return linear

func _edge(t: float) -> float:
	return .395*pow(maxf(.002,sin(t*PI)),.49)*(.98+.031*cos(t*PI*5.0))

func _surface(t: float,u: float,top := true) -> Vector3:
	var w := _edge(t)
	var x := w*u
	var z := lerpf(-.534,.54,t)
	var lip := smoothstep(.22,.39,absf(x))+.71*smoothstep(.345,.54,absf(z))
	var y := -.009+(.031+.008*sin(t*19.4))*lip
	y += .0019*cos(82.0*z+absf(x)*28.1)
	if not top:
		y -= .022
	return Vector3(x,y,z)

func _press(out: SC.Surface,top: bool) -> void:
	var first := out.count
	for i in ROWS+1:
		var t := float(i)/ROWS
		for j in COLS+1:
			var u := 2.0*float(j)/COLS-1.0
			var p := _surface(t,u,top)
			var shade := clampf(.20+.26*absf(u)+.09*sin(9.0*t+absf(u)),0.0,1.0)
			var dye := LEAF.lerp(TINT,shade)
			out.vertex(p,Vector2(t,u),_tint(dye,1.0 if top else .72))
			if j>0 and i>0:
				var b := first+i*(COLS+1)+j
				if top:
					out.quad(b-COLS-2,b-1,b,b-COLS-1)
				else:
					out.quad(b-COLS-2,b-COLS-1,b,b-1)

## A small rounded turn joins the top and underside. The top surface and
## its contact with the paper retain their original heights.
func _lip(out: SC.Surface) -> void:
	const TURNS := 5
	for side: float in [-1.0,1.0]:
		var first := out.count
		for i in ROWS+1:
			var t := float(i)/ROWS
			var p := _surface(t,side)
			for j in TURNS+1:
				var f := float(j)/TURNS
				var q := p + Vector3(side*.007*sin(PI*f),-.022*f,0)
				var col := LEAF.lerp(TINT,.43-.20*f)
				out.vertex(q,Vector2(t,side),_tint(col,lerpf(1.0,.72,f)))
				if i>0 and j>0:
					var b := first+i*(TURNS+1)+j
					if side>0:
						out.quad(b-TURNS-2,b-1,b,b-TURNS-1)
					else:
						out.quad(b-TURNS-2,b-TURNS-1,b,b-1)
	for end: float in [0.0,1.0]:
		var first := out.count
		for i in COLS+1:
			var u := 2.0*float(i)/COLS-1.0
			var p := _surface(end,u)
			for j in TURNS+1:
				var f := float(j)/TURNS
				var q := p + Vector3(0,-.022*f,(2.0*end-1.0)*.005*sin(PI*f))
				out.vertex(q,Vector2(end,u),_tint(LEAF.lerp(TINT,.40-.17*f),lerpf(1.0,.72,f)))
				if i>0 and j>0:
					var b := first+i*(TURNS+1)+j
					if end<.5:
						out.quad(b-TURNS-2,b-1,b,b-TURNS-1)
					else:
						out.quad(b-TURNS-2,b-TURNS-1,b,b-1)

func _veins(s: RefCounted) -> void:
	for sign_here: float in [-1.,1.]:
		for i in 9:
			var t := .18+.080*i
			var u := t-.033
			s.tube(s.herbs,[_surface(t,0.0),_surface(u,sign_here*.49),_surface(t-.103,sign_here*.85),
				_surface(t-.138,sign_here)],[.0024,.0026,.0014,.0004],_tint(VEIN,.46),6,4,.05)
	s.tube(s.herbs,[_surface(0.0,.0),_surface(.07,.0),_surface(.57,.0),_surface(.96,.0),Vector3(0,-.047,.62)],
		[.001,.004,.005,.007,.009],_tint(TINT,.46),9,8,.03)

## Optional presentation hook. It does not change the paper or hand frames.
func set_season(season: int) -> void:
	_season = clampi(season,0,3)
	if _material != null:
		_material.set_shader_parameter(&"season",_season)

func setup() -> void:
	if get_child_count()>0:
		return
	name = "SeedPaperAndTwoTwigs"
	var s := SC.new()
	_press(s.herbs,true)
	_press(s.herbs,false)
	_lip(s.herbs)
	_veins(s)
	for j in [-1.,1.]:
		for k in [-1.,1.]:
			var centre := Vector3(.207*j,-HEIGHT*.54,.012*k)
			s.tube(s.herbs,[Vector3(.227*j,-HEIGHT-.056,.32*k),centre,Vector3(.18*j,-.047,-.30*k)],
				[.041,.034,.027],_tint(HAZEL,.20),11,5,.118)
			s.tube(s.herbs,[Vector3(0,-.055,k*.27),Vector3(.171*j,-.051,k*.27),Vector3(.302*j,-.039,k*.27)],
				[.03,.032,.024],_tint(HAZEL,.20),10,4,.03)
		for h in 4:
			var ring := []
			var sizes := []
			for i in 15:
				var angle := i*TAU/14.0
				ring.append(Vector3(j*.207+.045*cos(angle),-HEIGHT*.54+.014*(h-1.5),.055*sin(angle)))
				sizes.append(.007)
			s.tube(s.herbs,ring,sizes,_tint(FLAX,.20),6,2,.075)
	_material = ShaderMaterial.new()
	_material.shader = TISSUE
	_material.set_shader_parameter(&"season",_season)
	var part := MeshInstance3D.new()
	part.mesh = s.herbs.finish(_material)
	part.name = "LeafDesk"
	add_child(part)

func place(lane: int) -> void:
	setup()
	position = Vector3(lane*1.66,HEIGHT,-3.23)
	rotation = Vector3(.0,lane*1.09,.0)
	show()
