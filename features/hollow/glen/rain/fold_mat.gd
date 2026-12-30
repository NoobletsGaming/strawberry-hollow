extends Node3D
## A single folding stool made of hazel, with a pressed, ribbed leaf on
## top. The sheet sits on the middle vein. Both ends stay inside the lip.
const SC := preload("res://features/hollow/glen/land/sculpt.gd")
const ROWS := 34
const COLS := 24
const HEIGHT := .485
const LEAF := Color("789545")
const TINT := Color("adc453")
const VEIN := Color("d2cd75")
const RIM := Color("648139")
const HAZEL := Color("a26336")
const FLAX := Color("d4a355")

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
			var dye := LEAF.lerp(TINT,.08+.52*absf(u)+.22*sin(14.0*t+absf(u)))
			if not top:
				dye = dye.darkened(.25)
			out.vertex(p,Vector2(t,u),dye.srgb_to_linear())
			if j>0 and i>0:
				var b := first+i*(COLS+1)+j
				if top:
					out.quad(b-COLS-2,b-1,b,b-COLS-1)
				else:
					out.quad(b-COLS-2,b-COLS-1,b,b-1)

func _veins(s: RefCounted) -> void:
	for sign_here: float in [-1.,1.]:
		var skin := []
		var sizes := []
		for j in ROWS+1:
			skin.append(_surface(float(j)/ROWS,sign_here)-Vector3.UP*.011)
			sizes.append(.0122)
		s.tube(s.herbs,skin,sizes,RIM.srgb_to_linear(),8,1,.017)
		for i in 9:
			var t := .18+.080*i
			var u := t-.033
			s.tube(s.herbs,[_surface(t,0.0),_surface(u,sign_here*.49),_surface(t-.103,sign_here*.85),
				_surface(t-.138,sign_here)*1.001],[.004,.0045,.0023,.0006],VEIN.srgb_to_linear(),7,4,.05)
	s.tube(s.herbs,[_surface(0.0,.0),_surface(.07,.0),_surface(.57,.0),_surface(.96,.0),Vector3(0,-.047,.62)],
		[.001,.006,.007,.009,.009],TINT.srgb_to_linear(),9,8,.03)

func setup() -> void:
	if get_child_count()>0:
		return
	name = "SeedPaperAndTwoTwigs"
	var s := SC.new()
	_press(s.herbs,true)
	_press(s.herbs,false)
	_veins(s)
	for j in [-1.,1.]:
		for k in [-1.,1.]:
			var centre := Vector3(.207*j,-HEIGHT*.54,.012*k)
			s.tube(s.herbs,[Vector3(.227*j,-HEIGHT-.056,.32*k),centre,Vector3(.18*j,-.047,-.30*k)],
				[.041,.034,.027],HAZEL.srgb_to_linear(),11,5,.118)
			s.tube(s.herbs,[Vector3(0,-.055,k*.27),Vector3(.171*j,-.051,k*.27),Vector3(.302*j,-.039,k*.27)],
				[.03,.032,.024],HAZEL.srgb_to_linear(),10,4,.03)
		for h in 4:
			var ring := []
			var sizes := []
			for i in 15:
				var angle := i*TAU/14.0
				ring.append(Vector3(j*.207+.045*cos(angle),-HEIGHT*.54+.014*(h-1.5),.055*sin(angle)))
				sizes.append(.007)
			s.tube(s.herbs,ring,sizes,FLAX.srgb_to_linear(),6,2,.075)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = .84
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var part := MeshInstance3D.new()
	part.mesh = s.herbs.finish(mat)
	part.name = "LeafDesk"
	add_child(part)

func place(lane: int) -> void:
	setup()
	position = Vector3(lane*1.66,HEIGHT,-3.23)
	rotation = Vector3(.0,lane*1.09,.0)
	show()
