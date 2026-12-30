extends Node3D
## The mouse-height clover has a rolled edge and a lower skin. Light is
## warmer along the rim, with the middle vein following the folded leaf.
const S := preload("res://features/hollow/glen/land/sculpt.gd")
const HONEY := preload("res://features/hollow/glen/land/honey_leaf.gdshader")
const HUB := Vector3(.02,.714,-.37)
const STEPS := 48
const RING := [.14,.34,.57,.77,.90,.971,1.0,.974,.89,.67,.38,.14]
const EDGE := [.0,.0,.0,.0,.0,.005,.016,.026,.032,.037,.039,.041]

func build() -> void:
	var sculpt := S.new()
	var stem := Color("739337").srgb_to_linear()
	sculpt.tube(sculpt.herbs,[Vector3(-.47,-.063,-.42),Vector3(-.428,.29,-.49),
		Vector3(-.307,.565,-.475),HUB],[.036,.033,.027,.022],stem,18,8,.06)
	var matte := StandardMaterial3D.new()
	matte.roughness = .65
	matte.vertex_color_use_as_albedo = true
	var stalk := MeshInstance3D.new()
	stalk.mesh = sculpt.herbs.finish(matte)
	add_child(stalk)
	_heart(sculpt.foliage,Vector3(.20,-.101,.445),.308,Color("82ad28"))
	_heart(sculpt.foliage,Vector3(.544,.135,-.17),.356,Color("91b539"))
	_heart(sculpt.foliage,Vector3(-.416,.13,-.377),.380,Color("739627"))
	var material := ShaderMaterial.new()
	material.shader = HONEY
	var cap := MeshInstance3D.new()
	cap.mesh = sculpt.foliage.finish(material)
	add_child(cap)

func _heart(surface: S.Surface, axis: Vector3, breadth: float, colour: Color) -> void:
	var side := Vector3.UP.cross(axis).normalized()
	var last := -1
	var middle := surface.vertex(HUB+axis*.5+Vector3.UP*.072,Vector2(0,.50),Color(colour.srgb_to_linear(),.52))
	for ring in RING.size():
		var r: float = RING[ring]
		var start := surface.count
		for i in STEPS:
			var angle := float(i)*TAU/STEPS
			var x := sin(angle)*sin(angle)*sin(angle)*r
			var y := (13*cos(angle)-5*cos(2*angle)-2*cos(3*angle)-cos(4*angle)+17)/29
			var along := lerpf(.5,y,r)
			var crown := sin(PI*clampf(along,.0,1.0))*.078
			var curl := .052*x*x-.019*absf(x)+.015*x
			var world := HUB + axis*along + side*breadth*x
			world.y += crown - curl - float(EDGE[ring])
			var tint := colour.srgb_to_linear().lerp(Color("a7bc36").srgb_to_linear(),r*.38)
			tint *= .80+.20*along
			surface.vertex(world,Vector2(x,along),Color(tint,.46+.53*r))
		for i in STEPS:
			var next := (i+1)%STEPS
			if last < 0:
				surface.tri(middle,start+i,start+next)
			else:
				surface.quad(last+i,start+i,start+next,last+next)
		last = start
	middle = surface.vertex(HUB+axis*.5+Vector3.UP*.033,Vector2(0,.50),Color(colour.srgb_to_linear(),.52))
	for i in STEPS:
		surface.tri(middle,last+(i+1)%STEPS,last+i)
