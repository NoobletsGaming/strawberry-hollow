extends Node3D
## Glazed acorn crockery and a little waterwheel. One indexed mesh per
## moving part. Every dish has a rolled rim and an inside you can see.
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const CASE_POS := Vector3(40.4,2.2,-40.9)
const TABLE := Vector3(35.5,2.20,-32.10)
const MILL := Vector3(46.2,2.20,-35.40)
const CLOTH := Color("e87561")
const PALE := Color("ffdfae")
const WOOD := Color("9e5436")
const CRUST := Color("d27b39")
const MINT := Color("609b84")
var _pottery: Array[ShaderMaterial] = []
var _timber: Array[ShaderMaterial] = []
var _show_wheel := 1.0
var _show_tea := 1.0
var _frame: Node3D
var _mill: Node3D
var _bridge: MeshInstance3D
var _jet: MeshInstance3D
var _supper: MeshInstance3D
var _glow: OmniLight3D
var _mesh := SCULPT.Surface.new()
var _shapes := SCULPT.new()

func _batch(parent: Node3D, label: String, pos: Vector3) -> MeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = preload("res://features/hollow/glen/glaze.gdshader")
	if _frame:
		_timber.append(material)
	else:
		_pottery.append(material)
	var view := MeshInstance3D.new()
	view.mesh = _mesh.finish(material)
	view.name = label
	if _frame:
		view.position = pos-MILL
		_frame.add_child(view)
	else:
		view.position = pos
		parent.add_child(view)
	_mesh = SCULPT.Surface.new()
	return view

func _lathe(p: Vector3, rings: Array, color: Color, flat := 1.0, sides := 24) -> void:
	var base := _mesh.count
	for r in rings.size():
		var row: Vector2 = rings[r]
		for i in sides:
			var a := TAU * i / sides
			var tone := color.lerp(PALE,0.045 * (1.0 + cos(a * 6.0)))
			_mesh.vertex(p + Vector3(cos(a) * row.x,row.y,flat * sin(a) * row.x),Vector2.ZERO,tone)
			if r > 0:
				var j := base + (r - 1) * sides + i
				var k := base + (r - 1) * sides + (i + 1) % sides
				_mesh.quad(j,k,k + sides,j + sides)

func _drop(p: Vector3, size: Vector3, tint: Color, sides := 18) -> void:
	var rings := []
	for j in 9:
		var a := PI * (float(j) / 8.0 - 0.5)
		rings.append(Vector2(maxf(0.001,cos(a)) * size.x,sin(a)*size.y))
	_lathe(p,rings,tint,size.z / size.x,sides)

func _hoop(p: Vector3, radius: float, width: float, tint: Color, vertical := false) -> void:
	var pts := []
	var sizes := []
	for i in 17:
		var a := TAU * i / 16.0
		pts.append(p + (Vector3(cos(a),sin(a),0) if vertical else Vector3(cos(a),0,sin(a))) * radius)
		sizes.append(width)
	_shapes.tube(_mesh,pts,sizes,tint,7,2)

func _cup(p: Vector3, tint: Color) -> void:
	_drop(p,Vector3(0.16,0.018,0.16),PALE)
	_lathe(p,[Vector2(.001,0),Vector2(.051,.02),Vector2(.09,.083),Vector2(.10,.16),
		Vector2(.084,.154),Vector2(.073,.082),Vector2(.001,.048)],tint)
	_hoop(p+Vector3(0,.157,0),.095,.011,PALE)
	_hoop(p+Vector3(.107,.094,0),.043,.012,tint,true)
	_drop(p+Vector3(0,.137,0),Vector3(.082,.003,.082),Color("aa5728"))

func _tea() -> void:
	# A cushion of checkered cloth over the hewn slab.
	_lathe(Vector3.ZERO,[Vector2(.66,-.04),Vector2(.50,.13),Vector2(.53,.33),
		Vector2(.69,.37),Vector2(.70,.47),Vector2(.63,.50),Vector2(.001,.50)],WOOD,.86)
	_hoop(Vector3(0,.425,0),.683,.023,CRUST)
	for i in 15:
		for j in 15:
			var x := (i-7)*.08
			var z := (j-7)*.08
			if x*x+z*z > .315:
				continue
			var k := _mesh.count
			var tint := CLOTH.lerp(PALE,(i%2+j%2)*.39)
			for off in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
				var u: Vector2 = Vector2(x,z)+off*.04
				_mesh.vertex(Vector3(u.x,.508+.005*cos(18*u.x+u.y),u.y),u,tint)
			_mesh.quad(k,k+1,k+2,k+3)
	var pot := Vector3(.14,.69,-.14)
	_drop(pot,Vector3(.206,.19,.206),MINT)
	_drop(pot+Vector3(0,.17,0),Vector3(.16,.046,.16),PALE)
	_hoop(pot+Vector3(0,.16,0),.15,.013,CRUST)
	_drop(pot+Vector3(0,.234,0),Vector3(.045,.04,.045),CRUST)
	_hoop(pot+Vector3(.19,.026,0),.13,.025,MINT,true)
	_shapes.tube(_mesh,[pot+Vector3(-.08,-.06,0),pot+Vector3(-.24,-.02,0),pot+Vector3(-.34,.14,0),
		pot+Vector3(-.39,.154,0)],[.103,.074,.039,.052],MINT,14)
	# The tea visit supplies the two movable cups and their saucers.
	_batch(self,"TwoPlaces",TABLE)
	var plate := Vector3(-.058,.532,.31)
	_drop(plate,Vector3(.192,.017,.152),PALE)
	for side in [-1,1]:
		var bun := plate+Vector3(side*.073,.076,0)
		_drop(bun,Vector3(.084,.076,.095),CRUST)
		_drop(bun+Vector3(0,.051,0),Vector3(.06,.032,.072),Color("ffcb72"))
		_drop(bun+Vector3(-.022,.084,.021),Vector3(.034,.029,.032),Color("cd433f"))
	_supper = _batch(self,"JamBuns",TABLE)

func _wheel() -> void:
	var axle := Vector3(0,.74,0)
	for x in [-.51,.51]:
		_shapes.tube(_mesh,[Vector3(x,-.04,-.2),Vector3(x,.61,-.19),Vector3(x,.98,-.2)],
			[.165,.087,.108],WOOD,12,4,.06)
		_drop(Vector3(x,.94,-.2),Vector3(.16,.114,.16),MINT)
	_shapes.tube(_mesh,[Vector3(-.62,.59,-.25),Vector3(0,.74,-.26),Vector3(.61,.68,-.25)],
		[.10,.13,.087],CRUST,14)
	_batch(self,"LittleRill",MILL)
	_hoop(Vector3.ZERO,.524,.049,WOOD,true)
	_hoop(Vector3.ZERO,.411,.031,CRUST,true)
	for n in 10:
		var a := TAU*n/10.0
		var v := Vector3(cos(a),sin(a),0)
		_shapes.tube(_mesh,[Vector3.ZERO,v*.39,v*.53],[.054,.03,.028],CRUST)
		var edge := v*.54
		_shapes.tube(_mesh,[edge+Vector3(0,0,-.16),edge,edge+Vector3(0,0,.16)],[.06,.075,.051],PALE)
	_drop(Vector3.ZERO,Vector3(.158,.158,.21),WOOD)
	_drop(Vector3(0,0,.18),Vector3(.095,.095,.06),Color("efac46"))
	_mill = _batch(self,"AcornWheel",MILL+axle)
	_shapes.tube(_mesh,[Vector3(.74,.06,-.36),Vector3(.66,1.31,-.26),Vector3(.34,1.56,0),Vector3(-.21,1.49,0)],
		[.147,.111,.123,.089],Color("68a05d"),13,6,.10)
	_bridge = _batch(self,"FoldedLeaf",MILL)
	_shapes.tube(_mesh,[Vector3(-.21,1.49,0),Vector3(-.35,1.415,0),Vector3(-.50,1.216,.01),Vector3(-.70,.02,.08)],
		[.046,.067,.052,.028],Color("84ded5"),10)
	_jet = _batch(self,"FirstTrickle",MILL)
	_glow = OmniLight3D.new()
	_glow.position = Vector3(.24,1.35,.38)
	_glow.light_color = Color("ffc164")
	_glow.omni_range = 2.6
	_glow.light_energy = 1.3
	_frame.add_child(_glow)

func setup() -> void:
	_tea()
	_frame = Node3D.new()
	_frame.name = "WheelAndSluice"
	_frame.position = MILL
	_frame.rotation.y = -1.13
	add_child(_frame)
	_wheel()
	var solid := StaticBody3D.new()
	solid.name = "WoodAndGlaze"
	add_child(solid)
	for point in [TABLE,MILL,CASE_POS]:
		var shape := CollisionShape3D.new()
		var stump := CylinderShape3D.new()
		stump.radius = .39 if point == MILL else .50
		stump.height = 1.32 if point == MILL else .66
		shape.shape = stump
		shape.position = point + Vector3.UP * stump.height * .5
		solid.add_child(shape)

func _mask(eye: Vector3, target: Vector3, centre: Vector3, radius: float) -> float:
	var ray := target-eye
	var along := (centre-eye).dot(ray) / maxf(.01,ray.length_squared())
	if along < -.16 or along > .94:
		return 1.0
	var span := centre.distance_to(eye+ray*clampf(along,0.0,1.0))
	return smoothstep(radius*.66,radius,span)

func clear_view(delta: float, eye: Vector3, target: Vector3, set_table := false) -> void:
	var body := target+Vector3.UP*.86
	_show_tea = 1.0 if set_table else move_toward(_show_tea,_mask(eye,body,TABLE+Vector3.UP*.48,.84),delta*6.6)
	_show_wheel = move_toward(_show_wheel,_mask(eye,body,MILL+Vector3.UP*.93,1.10),delta*6.6)
	for m in _pottery:
		m.set_shader_parameter(&"show_amount",_show_tea)
	for m in _timber:
		m.set_shader_parameter(&"show_amount",_show_wheel)

func advance(delta: float, step: int, served: bool) -> void:
	_supper.visible = not served
	_bridge.visible = step >= 1
	_jet.visible = step >= 2
	_glow.visible = step >= 3
	if step >= 2:
		_mill.rotation.z += delta * 0.71
