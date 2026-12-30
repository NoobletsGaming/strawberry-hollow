extends Node3D
## The original Life Oak assembly, with a low fan of roots growing out to
## meet this particular bank. The gathering place in front stays open.

const TREE := preload("res://features/world_editor/placement_assets/life_oak_tree/life_oak_tree.tscn")
const GRAIN := preload("res://features/hollow/trail/scenery/grain.gdshader")
const LEAF := preload("res://features/hollow/trail/scenery/crown.gdshader")
const FORM := preload("res://features/hollow/art/forms.gd")
const SPRING := preload("res://features/hollow/trail/scenery/spring_growth.gd")
const BOUGHS := preload("res://features/hollow/trail/scenery/bough_village.gd")
const ROOT_WALL := preload("res://features/hollow/trail/scenery/root_wall.gd")
const RIBS := 20
const SEEDS := 44
const CROWN_TWIGS := [
	[Vector3(3.30,9.30,-38.70),Vector3(3.60,10.40,-39.40),Vector3(4.00,11.20,-40.20)],
	[Vector3(1.50,10.60,-40.30),Vector3(1.70,11.50,-39.50),Vector3(2.15,12.15,-38.80)],
	[Vector3(3.60,14.20,-40.50),Vector3(4.20,14.80,-39.60),Vector3(5.10,15.40,-39.20)],
	[Vector3(2.00,12.70,-41.00),Vector3(2.80,13.40,-42.00),Vector3(3.50,14.00,-42.40)],
	[Vector3(0.40,13.45,-40.67),Vector3(0.65,14.20,-39.90),Vector3(1.35,14.75,-39.45)],
]
var _wood := SurfaceTool.new()
var _vertices := 0
var _pollen := MultiMesh.new()
var _time := 0.0
var _village: BOUGHS

static func dress_root_wall(wall: Node3D) -> void:
	ROOT_WALL.dress(wall)

func grow() -> void:
	var tree := TREE.instantiate() as Node3D
	tree.name = "TreeOfLife"
	tree.position = Vector3(0, 2.20, -41.23)
	tree.scale = Vector3.ONE * 1.40
	add_child(tree)
	# One continuous projection crosses the trunk's UV seams. The same colour
	# and scale are carried down onto the separate root fan below.
	var bark := ShaderMaterial.new()
	bark.shader = GRAIN
	for item in tree.find_children("*", "MeshInstance3D", true, false):
		var trunk := item as MeshInstance3D
		var old := trunk.mesh.surface_get_material(0) as StandardMaterial3D
		if old and "Bark" in old.resource_name:
			trunk.set_surface_override_material(0, bark)
	_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		_root([Vector3(side * 1.48, 6.34, -39.36), Vector3(side * 2.6, 4.62, -37.96),
			Vector3(side * 3.38, 3.32, -37.45), Vector3(side * 4.88, 2.62, -36.93),
			Vector3(side * 5.59, 2.05, -36.48)], 1.11)
		_root([Vector3(side * 2.70, 4.30, -38.38), Vector3(side * 2.33, 3.58, -37.33),
			Vector3(side * 1.51, 2.92, -36.88), Vector3(side * 0.34, 2.14, -36.57)], 0.54)
		_root([Vector3(side * 4.9, 2.42, -37.52), Vector3(side * 5.38, 2.39, -36.52),
			Vector3(side * 5.67, 2.16, -34.50), Vector3(side * 6.04, 0.21, -32.54)], 0.78)
		if side < 0.0:
			# The western limb passes beneath the bridge and the loom deck,
			# then rises beside the dwelling. No wood crosses the walkway.
			_root([Vector3(-1.18,5.92,-39.95),Vector3(-3.66,5.93,-36.82),
				Vector3(-5.06,5.91,-35.32),Vector3(-6.85,6.07,-35.05),
				Vector3(-8.40,7.44,-34.80)],0.58)
		else:
			_root([Vector3(1.18,5.92,-39.95),Vector3(3.66,5.93,-36.82),
				Vector3(4.62,6.50,-35.22),Vector3(6.40,7.50,-34.20)],0.58)
		# Lower limbs carry the first sprays into the walking view. Their broad
		# shoulders grow out of the trunk above the room and hearth.
		_root([Vector3(side * 0.76, 4.92, -39.15), Vector3(side * 1.84, 5.44, -38.73),
			Vector3(side * 3.20, 6.12, -37.82), Vector3(side * 4.24, 6.67, -36.99)], 0.46)
		_root([Vector3(side * 3.06, 6.02, -37.94), Vector3(side * 3.82, 6.71, -37.72),
			Vector3(side * 4.62, 7.55, -37.13), Vector3(side * 5.24, 8.04, -36.66)], 0.25)
		if side < 0.0:
			_root([Vector3(-5.55,5.98,-35.24),Vector3(-6.20,6.04,-34.95),
				Vector3(-6.92,6.13,-34.65),Vector3(-7.55,6.40,-34.35)],0.23)
		else:
			_root([Vector3(5.50,6.66,-35.88),Vector3(6.07,6.45,-35.27),
				Vector3(6.76,6.37,-34.91),Vector3(7.47,6.66,-34.49)],0.23)
		_root([Vector3(side*0.50,7.0,-40.1), Vector3(side*1.90,8.20,-39.8),
			Vector3(side*3.30,9.30,-38.7), Vector3(side*5.20,10.0,-38.2),
			Vector3(side*7.20,10.4,-38.0)], 0.65)
		_root([Vector3(side*0.80,9.4,-40.7), Vector3(side*1.50,10.6,-40.3),
			Vector3(side*3.0,11.9,-39.8), Vector3(side*4.1,12.7,-39.1)], 0.47)
		_root([Vector3(side*1.20,10.8,-41.3), Vector3(side*2.0,12.7,-41.0),
			Vector3(side*3.6,14.2,-40.5), Vector3(side*4.7,15.1,-40.0)], 0.44)
		_honey(side)
	# A curving leader continues the bole above the root arch. The source
	# trunk ends here, so its upper face sits inside this new growth.
	_root([Vector3(0.0,5.72,-40.40), Vector3(-0.43,7.65,-40.48),
		Vector3(0.27,9.67,-40.81), Vector3(-0.25,11.66,-41.05),
		Vector3(0.40,13.45,-40.67), Vector3(0.09,15.05,-40.25)], 1.16)
	# Younger boughs divide unevenly along the leader. Each ends beneath a
	# cluster of leaves and flowers, and opens a window onto the sky.
	_root([Vector3(-0.24,7.30,-40.48), Vector3(-1.48,8.27,-40.30),
		Vector3(-2.60,8.80,-39.80), Vector3(-3.65,9.17,-39.11)], 0.39)
	_root([Vector3(0.18,8.70,-40.64), Vector3(1.48,9.67,-40.05),
		Vector3(2.20,10.37,-39.33), Vector3(2.66,11.15,-39.08)], 0.35)
	_root([Vector3(-0.19,10.39,-40.95), Vector3(-1.41,11.30,-40.38),
		Vector3(-2.20,12.02,-39.64), Vector3(-3.06,12.44,-39.18)], 0.33)
	_root([Vector3(0.17,11.61,-41.04), Vector3(1.02,12.40,-40.64),
		Vector3(1.54,13.32,-40.28), Vector3(2.30,13.72,-40.00)], 0.28)
	_root([Vector3(-0.09,12.40,-40.96), Vector3(-0.94,13.15,-40.59),
		Vector3(-1.57,14.10,-40.07), Vector3(-2.04,14.60,-39.78)], 0.25)
	# The front fork grows across the old trunk's upper edge. It breaks the
	# straight outline seen from the landing and carries low flowering shoots.
	_root([Vector3(0.05,5.52,-39.06), Vector3(-0.15,6.62,-38.75),
		Vector3(0.15,7.76,-38.64), Vector3(0.08,8.66,-38.61)], 0.79)
	_root([Vector3(-0.12,6.44,-38.81), Vector3(-0.72,7.20,-38.61),
		Vector3(-1.46,7.95,-38.33), Vector3(-2.06,8.45,-38.14)], 0.37)
	_root([Vector3(0.10,7.33,-38.69), Vector3(0.77,7.91,-38.43),
		Vector3(1.46,8.38,-38.00), Vector3(2.09,8.70,-37.68)], 0.31)
	_high_forks()
	var coat := ShaderMaterial.new()
	coat.shader = GRAIN
	coat.set_shader_parameter(&"root_uv", 1.0)
	_wood.set_material(coat)
	_wood.generate_normals()
	_wood.generate_tangents()
	var flare := MeshInstance3D.new()
	flare.name = "RootFan"
	flare.mesh = _wood.commit()
	add_child(flare)
	_wood.clear()
	_crown_shoulder()
	_sprigs()
	_bough_sprays()
	_flowering_canopy()
	_leaf_crown()
	_flower_clouds()
	_village = BOUGHS.new()
	_village.name = "BoughVillage"
	add_child(_village)
	_village.grow()
	# The original crown is a set of solid lobes. The branching crown above
	# supplies the visible leaves and blossoms for this particular Tree.
	var old_crown := tree.get_node_or_null("AuthoredScaleAssembly/CrownLobes") as Node3D
	if old_crown:
		old_crown.hide()
	if SPRING.enabled():
		var ground_cover := SPRING.new()
		ground_cover.name = "SpringGrowth"
		add_child(ground_cover)
		ground_cover.grow()
	_seeds()
	_lamp(Vector3(-1.48, 4.71, -33.78), Color("ffd793"), 2.62, 6.80)
	_lamp(Vector3(2.90, 4.82, -35.56), Color("ffb35f"), 2.04, 4.23)
	_lamp(Vector3(0.76, 4.09, -27.77), Color("ffecbc"), 1.02, 4.26)
	_lamp(Vector3(-1.28, 3.52, -17.68), Color("c8eefc"), 0.84, 3.73)
	_lamp(Vector3(-0.52, 3.76, -6.33), Color("ffe7ad"), 1.04, 4.63)

func _sprigs() -> void:
	# The flowering tree grows new pink sprays from the sheltered root fan.
	# Broad leaves and the small five-petalled flowers share the window's hues.
	var bloom := FORM.new()
	for s: float in [-1.0, 1.0]:
		for cluster in 4:
			var root := Vector3(s*(3.05 + cluster*0.52), 2.22, -36.31 + 0.12*sin(cluster*2.4+s))
			for j in 3:
				var tip := root + Vector3(s*(j-1)*0.17, 0.37 + 0.14*j + 0.06*sin(cluster*2.1),
					0.06 + 0.035*cos(j+cluster))
				var bend := root.lerp(tip, 0.59) + Vector3(-s*0.054, 0, -0.025)
				bloom.path(root, bend, tip, 0.018, 0.009, Color("70813a"), 7, 7)
				for side: float in [-1.0, 1.0]:
					var start := root.lerp(tip, 0.36 if side < 0.0 else 0.57)
					var leaf := Vector3(side*0.115, 0.123, 0.025)
					var tilt := atan2(-leaf.x, leaf.y)
					bloom.oval(start+leaf*0.51, Vector3(0.043,0.087,0.017),
						Color("83a348") if side < 0 else Color("6f913a"), Basis(Vector3.BACK,tilt), 10, 7, 0.45)
					bloom.path(start+Vector3.BACK*0.014, start+leaf*0.52+Vector3.BACK*0.021,
						start+leaf*0.90+Vector3.BACK*0.012, 0.0032, 0.001, Color("b2b85b"), 5, 5)
				var face := Basis(Vector3.UP, 0.24*sin(cluster*1.7+j)) * Basis(Vector3.RIGHT, -0.22)
				for petal in 5:
					var a := TAU*petal/5.0 + cluster*0.31
					var radial := Vector3(sin(a),cos(a),0)
					var orient := face * Basis(Vector3.BACK,-a)
					var colour := Color("e889a3") if j%2 == 0 else Color("f1a1ae")
					bloom.oval(tip+face*(radial*0.061), Vector3(0.041,0.063,0.026), colour,
						orient, 12, 8, 0.12)
				bloom.oval(tip+face*Vector3(0,0,0.027), Vector3(0.030,0.030,0.020),
					Color("f1c55b"), face, 12, 7)
	bloom.finish(self, "BlossomsAtTheRoots")

func _village_clear(p: Vector3, extent: float) -> bool:
	# Homes, doorways and the bridge occupy clear spaces on their boughs.
	for site: Vector3 in [BOUGHS.BEND,BOUGHS.LOOM,BOUGHS.EAST,BOUGHS.HIGH]:
		if p.distance_to(site+Vector3.UP*0.56) < extent+0.66:
			return false
	var nearest := Geometry3D.get_closest_point_to_segment(p,BOUGHS.START,BOUGHS.END)
	return p.distance_to(nearest) > extent+0.38

func _flower_paint() -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.83
	paint.metallic_specular = 0.16
	return paint

func _high_forks() -> void:
	# The high crown spreads sideways before its tips turn up. The forks start
	# inside the older wood, and the open spaces leave the dwellings visible.
	for side: float in [-1.0, 1.0]:
		_root([Vector3(side*5.20,10.00,-38.20),Vector3(side*6.20,11.03,-38.72),
			Vector3(side*7.34,11.91,-39.10),Vector3(side*8.48,12.52,-39.23)],0.29)
		_root([Vector3(side*6.20,10.20,-38.10),Vector3(side*7.43,10.64,-37.55),
			Vector3(side*8.98,11.16,-36.96),Vector3(side*10.23,11.48,-36.72)],0.28)
		_root([Vector3(side*8.44,11.00,-37.16),Vector3(side*8.82,11.67,-36.62),
			Vector3(side*9.12,12.31,-36.32),Vector3(side*9.52,12.72,-36.23)],0.14)
		_root([Vector3(side*2.00,12.70,-41.00),Vector3(side*3.45,13.49,-41.47),
			Vector3(side*5.16,14.21,-41.39),Vector3(side*6.84,14.65,-40.91)],0.26)
		_root([Vector3(0.40,13.45,-40.67),Vector3(side*1.29,14.49,-41.37),
			Vector3(side*2.05,15.48,-41.73),Vector3(side*2.83,16.16,-41.93)],0.23)
		for twig in CROWN_TWIGS:
			var points: Array[Vector3] = []
			for p: Vector3 in twig:
				points.append(Vector3(side*p.x,p.y,p.z))
			_root(points,0.19)

func _shoulder_point(rows: Array[Vector3], row: int, angle: float) -> Vector3:
	# Each ring covers the flat end of the original bole, then narrows into
	# the living leader. Shallow lobes continue the direction of the trunk.
	var section := rows[row]
	var t := float(row)/float(rows.size()-1)
	var high := smoothstep(0.22,0.74,t)
	var lobe := 1.0 + (0.026+0.14*high)*sin(5.0*angle+1.8*t) \
		+ (0.017+0.08*high)*sin(3.0*angle-2.1*t)
	var centre := Vector3(0.24*t+0.32*sin(PI*t),section.x,lerpf(-41.49,-40.77,t))
	return centre+Vector3(section.y*cos(angle)*lobe,
		0.025*sin(4.0*angle+0.73*t)+high*(0.37*sin(2.0*angle+0.7)+0.18*sin(5.0*angle-1.8*t)),
		section.z*sin(angle)*lobe)

func _crown_shoulder() -> void:
	var rows: Array[Vector3] = [Vector3(9.45,2.82,2.63),Vector3(10.23,3.16,3.08),
		Vector3(10.67,3.30,3.19),Vector3(11.12,2.82,2.63),Vector3(11.68,2.23,2.13),
		Vector3(12.25,1.52,1.52),Vector3(12.80,0.81,0.91),Vector3(13.23,0.35,0.42)]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var origin := Vector3(0,2.20,-41.23)
	var ribs := 48
	for row in rows.size():
		for j in ribs+1:
			var a := TAU*float(j)/float(ribs)
			var p := _shoulder_point(rows,row,a)
			var below := _shoulder_point(rows,maxi(0,row-1),a)
			var above := _shoulder_point(rows,mini(rows.size()-1,row+1),a)
			var tangent := _shoulder_point(rows,row,a+0.001)-p
			var normal := (above-below).cross(tangent).normalized()
			surface.set_normal(normal)
			surface.add_vertex(p-origin)
			if row > 0 and j > 0:
				var k := row*(ribs+1)+j
				var prev := k-ribs-1
				for v: int in [prev-1,prev,k-1,prev,k,k-1]:
					surface.add_index(v)
	var bark := ShaderMaterial.new()
	bark.shader = GRAIN
	surface.set_material(bark)
	var shoulder := MeshInstance3D.new()
	shoulder.name = "LivingBoleShoulder"
	shoulder.position = origin
	shoulder.mesh = surface.commit()
	add_child(shoulder)

func _petal(form: FORM, centre: Vector3, face: Basis, radius: float, tint: Color) -> void:
	# These flowers are small even beside a fairy. A curved, cupped surface
	# keeps their silhouettes soft without a full sphere for every petal.
	var ink := tint.srgb_to_linear()
	for j in 5:
		var t := float(j)/4.0
		var width := pow(maxf(0.0,sin(PI*t)),0.66)*radius*0.36
		for i in 3:
			var s := float(i)-1.0
			var p := Vector3(s*width,radius*(0.10+0.90*t),
				radius*sin(PI*t)*(0.16-0.065*absf(s)))
			var n := Vector3(s*0.23,(t-0.52)*0.35,1.0).normalized()
			form.put(centre+face*p,face*n,ink.darkened(0.11*(1.0-t)),Vector2(float(i)/2.0,t))
		if j > 0:
			form.connect_strip(form.vertices.size()-6,2)

func _blossoms(form: FORM, tip: Vector3, face: Basis, seed: float, count: int) -> void:
	# Each tiny flower has its own stalk and angle. Younger buds sit amongst
	# open flowers, leaving gaps through which the wood remains visible.
	for j in count:
		var turn := 2.39996*float(j)+seed
		var spread := 0.047*sqrt(float(j))
		var offset := face*Vector3(cos(turn)*spread,sin(turn)*spread*0.78,
			0.026+0.026*sin(turn*1.7+seed))
		var end := tip+offset
		form.path(tip,tip.lerp(end,0.55)+Vector3.UP*0.008,end,
			0.0035,0.0018,Color("819047"),3,5)
		var angle := face*Basis(Vector3.UP,0.52*sin(turn*1.3))*Basis(Vector3.RIGHT,0.42*cos(turn*1.9))
		var r := 0.039+0.010*(0.5+0.5*sin(turn*2.1))
		if j%4 == 3:
			form.oval(end,Vector3(r*0.46,r*0.72,r*0.46),Color("d85d82"),angle,7,5,0.15)
			form.oval(end-angle*Vector3(0,r*0.49,0),Vector3(r*0.40,r*0.28,r*0.40),
				Color("839346"),angle,6,4)
			continue
		for petal in 5:
			var a := TAU*float(petal)/5.0+turn*0.25
			var tint := Color("e984a0") if (j+petal)%3 else Color("f4b1bc")
			_petal(form,end,angle*Basis(Vector3.BACK,-a),r,tint)
		form.oval(end+angle*Vector3(0,0,r*0.19),Vector3.ONE*r*0.23,
			Color("edc05c"),angle,7,5)

func _crown_site(site: Vector3, side: float) -> Vector3:
	if side < 0.0:
		if is_equal_approx(site.x,6.40):
			return Vector3(-8.40,7.44,-34.80)
		if is_equal_approx(site.x,6.76):
			return Vector3(-6.92,6.13,-34.65)
		if is_equal_approx(site.x,7.47):
			return Vector3(-7.55,6.40,-34.35)
	return Vector3(site.x*side,site.y,site.z)

func _bough_sprays() -> void:
	var spray := FORM.new()
	for side: float in [-1.0,1.0]:
		var count := 5 if side < 0.0 else 4
		for i in count:
			var along := float(i)/float(maxi(1,count-1))
			var root := Vector3(side*lerpf(4.58,6.10,along),lerpf(6.49,7.32,along),
				lerpf(-35.24,-34.37,along))
			if side < 0.0:
				var a := Vector3(-5.06,5.91,-35.32)
				var b := Vector3(-6.85,6.07,-35.05)
				var c := Vector3(-8.40,7.44,-34.80)
				root = a.lerp(b,along*2.0) if along < 0.5 else b.lerp(c,along*2.0-1.0)
			if not _village_clear(root,0.68):
				continue
			var end := root+Vector3(side*(0.56+0.16*sin(i*2.1)),0.45+0.28*cos(i*1.9),0.13*sin(i*2.7+side))
			spray.path(root,root.lerp(end,0.57)+Vector3.UP*0.17,end,0.028,0.008,Color("876035"),9,8,0.05)
			for j in 3:
				var at := root.lerp(end,0.47+0.23*j)
				var tip := at+Vector3(side*(0.12+0.07*j),0.14+0.12*sin(i*2.3+j*1.9),0.10*cos(i+j))
				spray.path(at,at.lerp(tip,0.5)+Vector3.UP*0.05,tip,0.010,0.004,Color("75803b"),5,6)
				var leaf := Vector3(side*(0.085 if j%2 else -0.075),0.095,0.015)
				var tilt := atan2(-leaf.x,leaf.y)
				spray.oval(at+leaf*0.56,Vector3(0.037,0.078,0.020),
					Color("829b3f") if j%2 else Color("a0ad4e"),Basis(Vector3.BACK,tilt),10,7,0.42)
				var face := Basis(Vector3.UP,0.55*sin(i+j))*Basis(Vector3.RIGHT,-0.28)
				_blossoms(spray,tip,face,float(i*3+j),5)
	spray.finish(self,"BlossomsAlongTheBoughs",_flower_paint())

func _flowering_canopy() -> void:
	var spray := FORM.new()
	var ends := [Vector3(1.84,5.44,-38.73),Vector3(3.20,6.12,-37.82),
		Vector3(4.24,6.67,-36.99),Vector3(4.62,7.55,-37.13),
		Vector3(5.24,8.04,-36.66),Vector3(6.40,7.50,-34.20),
		Vector3(6.76,6.37,-34.91),Vector3(7.47,6.66,-34.49)]
	for side: float in [-1.0,1.0]:
		for k in ends.size():
			var root := _crown_site(ends[k],side)
			if not _village_clear(root,0.64):
				continue
			for fork in 3:
				var turn := TAU*float(fork)/3.0+float(k)*0.81
				var dir := Vector3(side*(0.31+0.18*cos(turn)),0.19+0.17*sin(turn),0.22*sin(turn+0.6))
				var tip := root+dir
				spray.path(root,root.lerp(tip,0.54)+Vector3.UP*0.085,tip,0.022,0.008,Color("845b35"),8,7)
				var face := Basis(Vector3.UP,0.65*sin(turn))*Basis(Vector3.RIGHT,-0.50+0.2*cos(turn))
				_blossoms(spray,tip,face,float(k*3+fork),6)
	spray.finish(self,"LowFloweringCrown",_flower_paint(),false)

func _blade(form: FORM, at: Vector3, axes: Basis, length: float, width: float, tint: Color, detailed: bool) -> void:
	# A cupped blade with a light midrib, bent tip and gently uneven edges.
	# The narrow silhouette reads as leaves even against the distant canopy.
	var pigment := tint.srgb_to_linear()
	var lean := sin(at.dot(Vector3(6.3,3.7,5.1)))
	var rows := 8 if detailed else 6
	var columns := 4 if detailed else 2
	for j in rows+1:
		var t := float(j)/float(rows)
		var curve := sin(PI*t)
		var span := width*pow(maxf(0.0,curve),0.61)*(0.96+0.04*sin(t*TAU*2.0))
		for i in columns+1:
			var across := float(i)/float(columns)
			var s := 2.0*across-1.0
			var z := 0.020*curve-0.028*t*t-s*s*span*0.25
			var p := Vector3(s*span*(1.0+s*0.11*lean)+width*0.12*curve*lean,length*t,z)
			var n := Vector3(s*0.33,0.04-0.32*t,1.0).normalized()
			var color := pigment.lerp(pigment.lightened(0.12),0.38 if absf(s) < 0.01 else 0.0)
			form.put(at+axes*p,axes*n,color,Vector2(across,t))
		if j > 0:
			form.connect_strip(form.vertices.size()-2*(columns+1),columns)

func _leaf_spray(variant: int, material: Material, detailed := false) -> ArrayMesh:
	var form := FORM.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9307 + variant * 271
	var leaf_colours := [Color("788e3d"), Color("a3ae50"), Color("647f3d"), Color("8e9e46")]
	var shoots := 6+variant
	for shoot in shoots:
		var a := TAU * shoot / float(shoots) + variant * 0.38 + 0.19*sin(shoot*2.7)
		var ray := Vector3(cos(a), 0.34 + 0.29*sin(a*2.0), sin(a)*0.84)
		var base := Vector3(0, -0.16, 0)
		var tip := ray * rng.randf_range(0.46, 0.72) + Vector3.UP * 0.12
		var bend := base.lerp(tip, 0.56) + Vector3.UP * 0.16
		form.path(base, bend, tip, 0.018, 0.004, Color("866139"), 5, 5, 0.04)
		for j in 4:
			var t := 0.35 + 0.19*j
			var at := base.lerp(tip,t) + Vector3.UP*(0.12*sin(PI*t))
			var side := -1.0 if j%2 == 0 else 1.0
			var leaf_ray := Vector3(-sin(a)*side+0.27*cos(a), 0.34, cos(a)*side+0.27*sin(a)).normalized()
			var reach := rng.randf_range(0.25, 0.34)*(1.0-0.07*j)
			var across := leaf_ray.cross(Vector3.BACK).normalized()
			var orient := Basis(Quaternion(leaf_ray,0.49*sin(a*1.7+j*2.1))) \
				* Basis(across,leaf_ray,across.cross(leaf_ray).normalized())
			_blade(form,at,orient,reach,reach*0.30,leaf_colours[(shoot+j+variant)%4],detailed)
		if (shoot+variant)%3 != 0:
			var face := Basis(Vector3.UP,0.54*cos(a))*Basis(Vector3.RIGHT,0.39+0.26*sin(a))
			_blossoms(form,tip,face,float(shoot+variant*7),5)
	return form.mesh(material)

func _leaf_crown() -> void:
	# Three hand-shaped sprays are reused across the branching crown. Variation
	# in their tilt and size keeps the edge open and the view through it clear.
	var paint := ShaderMaterial.new()
	paint.shader = LEAF
	var sites := [
		Vector3(1.84,5.44,-38.73), Vector3(3.20,6.12,-37.82), Vector3(4.24,6.67,-36.99),
		Vector3(4.62,7.55,-37.13), Vector3(5.24,8.04,-36.66), Vector3(6.40,7.50,-34.20),
		Vector3(6.76,6.37,-34.91), Vector3(7.47,6.66,-34.49),
		Vector3(1.90,8.20,-39.80), Vector3(3.30,9.30,-38.70), Vector3(5.20,10.0,-38.20),
		Vector3(7.20,10.4,-38.0), Vector3(1.50,10.6,-40.3), Vector3(3.0,11.9,-39.8),
		Vector3(4.1,12.7,-39.1), Vector3(2.0,12.7,-41.0), Vector3(3.6,14.2,-40.5),
		Vector3(4.7,15.1,-40.0),
	]
	var leader_sites := [Vector3(-0.43,7.65,-40.48), Vector3(0.27,9.67,-40.81),
		Vector3(-0.25,11.66,-41.05), Vector3(0.40,13.45,-40.67), Vector3(0.09,15.05,-40.25),
		Vector3(-3.65,9.17,-39.11), Vector3(2.66,11.15,-39.08), Vector3(-3.06,12.44,-39.18),
		Vector3(2.30,13.72,-40.00), Vector3(-2.04,14.60,-39.78),
		Vector3(0.08,8.66,-38.61), Vector3(-2.06,8.45,-38.14), Vector3(2.09,8.70,-37.68),
		Vector3(-0.72,7.20,-38.61), Vector3(0.77,7.91,-38.43)]
	var high_sites := [Vector3(8.48,12.52,-39.23),Vector3(10.23,11.48,-36.72),
		Vector3(9.52,12.72,-36.23),Vector3(6.84,14.65,-40.91),Vector3(2.83,16.16,-41.93),
		Vector3(7.34,11.91,-39.10),Vector3(8.98,11.16,-36.96),Vector3(5.16,14.21,-41.39)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 47621
	for variant in 3:
		var transforms: Array[Transform3D] = []
		for side: float in [-1.0, 1.0]:
			for i in sites.size():
				if i % 3 != variant:
					continue
				var p := _crown_site(sites[i],side)
				var turn := Basis(Vector3.UP, rng.randf_range(-0.85,0.85)) * Basis(Vector3.BACK, rng.randf_range(-0.32,0.32))
				var size := rng.randf_range(1.28,1.72) * (0.73 if i == 0 else 1.0)
				if p.y > 9.0:
					size *= 1.21
				if _village_clear(p,0.70*size):
					transforms.append(Transform3D(turn.scaled(Vector3.ONE*size), p))
		for i in leader_sites.size():
			if i % 3 != variant:
				continue
			var p: Vector3 = leader_sites[i]
			var turn := Basis(Vector3.UP, rng.randf_range(-0.8,0.8)) * Basis(Vector3.BACK, rng.randf_range(-0.4,0.4))
			var size := rng.randf_range(1.3,1.7) * (1.20 if p.y > 9.0 else 1.0)
			if _village_clear(p,0.70*size):
				transforms.append(Transform3D(turn.scaled(Vector3.ONE*size), p))
		for side: float in [-1.0, 1.0]:
			for i in high_sites.size():
				if i%3 != variant:
					continue
				var site: Vector3 = high_sites[i]
				var p := Vector3(side*site.x,site.y,site.z)
				var turn := Basis(Vector3.UP,rng.randf_range(-0.9,0.9)) * Basis(Vector3.BACK,rng.randf_range(-0.4,0.4))
				var size := rng.randf_range(1.93,2.36)
				if _village_clear(p,0.70*size):
					transforms.append(Transform3D(turn.scaled(Vector3.ONE*size),p))
		for side: float in [-1.0, 1.0]:
			for i in CROWN_TWIGS.size():
				if i%3 != variant:
					continue
				var end: Vector3 = CROWN_TWIGS[i][2]
				var p := Vector3(side*end.x,end.y,end.z)
				var turn := Basis(Vector3.UP,rng.randf_range(-1.1,1.1)) * Basis(Vector3.BACK,rng.randf_range(-0.4,0.4))
				var size := rng.randf_range(1.95,2.42)
				if _village_clear(p,0.70*size):
					transforms.append(Transform3D(turn.scaled(Vector3.ONE*size),p))
		# Only the lowest sprays can be approached from the clearing. Keep the
		# upper crown's mesh light, even when every branch is in view at once.
		for detailed: bool in [false,true]:
			var instances: Array[Transform3D] = []
			for at: Transform3D in transforms:
				var close := at.origin.y < 8.75 and at.origin.z > -40.0
				if close == detailed:
					instances.append(at)
			if instances.is_empty():
				continue
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = _leaf_spray(variant, paint, detailed)
			batch.instance_count = instances.size()
			for j in instances.size():
				batch.set_instance_transform(j, instances[j])
			var leaves := MultiMeshInstance3D.new()
			leaves.name = "LeafAndBlossom%d%s" % [variant, "Near" if detailed else "Far"]
			leaves.multimesh = batch
			leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(leaves)

func _cloud_mesh(paint: Material) -> ArrayMesh:
	# Flowering tips carry small corymbs. The stalks fork in different directions
	# and the cups turn toward the sky, with a few unopened buds at the edge.
	var form := FORM.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 62691
	var root := Vector3(0,-0.16,0)
	for i in 7:
		var angle := i*2.39996
		var radius := 0.13+0.46*sqrt(float(i)/6.0)
		var end := Vector3(cos(angle)*radius,0.20+rng.randf_range(0.02,0.17),sin(angle)*radius*0.78)
		form.path(root,root.lerp(end,0.60)+Vector3.UP*0.10,end,0.018,0.005,Color("88713a"),5,5)
		for j in 4:
			var turn := angle+j*TAU/4.0+0.28*sin(i+j)
			var offset := Vector3(cos(turn)*0.119,0.047+0.034*sin(turn*1.7),sin(turn)*0.093)
			var centre := end+offset
			form.path(end,end.lerp(centre,0.52)+Vector3.UP*0.025,centre,0.004,0.0018,Color("8e9040"),3,5)
			var face := Basis(Vector3.UP,rng.randf_range(-0.92,0.92)) \
				* Basis(Vector3.RIGHT,rng.randf_range(-1.32,-0.38))
			var size := rng.randf_range(0.068,0.085)
			if (i+2*j)%9 == 0:
				form.oval(centre,Vector3(size*0.43,size*0.63,size*0.42),Color("d86283"),face,7,5,0.16)
				continue
			var tint: Color = [Color("ea7798"),Color("f59fb3"),Color("e78da6")][(i+j)%3]
			for petal in 5:
				var a := TAU*float(petal)/5.0+turn*0.21
				_petal(form,centre,face*Basis(Vector3.BACK,-a),size,tint)
			form.oval(centre+face*Vector3(0,0,size*0.19),Vector3.ONE*size*0.20,
				Color("eab95e"),face,6,4)
	return form.mesh(paint)

func _flower_clouds() -> void:
	# One additional batch fills only the upper, unoccupied branch tips. The
	# entrances and the low village remain open to the walk and the camera.
	var tips := [Vector3(3.30,9.30,-38.70),Vector3(7.20,10.40,-38.00),
		Vector3(4.10,12.70,-39.10),Vector3(3.60,14.20,-40.50),
		Vector3(8.48,12.52,-39.23),Vector3(9.52,12.72,-36.23),
		Vector3(6.84,14.65,-40.91),Vector3(2.83,16.16,-41.93)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 73012
	var places: Array[Transform3D] = []
	for side: float in [-1.0,1.0]:
		for site: Vector3 in tips:
			var p := Vector3(side*site.x,site.y+0.10,site.z)
			var size := rng.randf_range(1.08,1.44)
			var turn := Basis(Vector3.UP,rng.randf_range(-1.2,1.2))*Basis(Vector3.BACK,rng.randf_range(-0.22,0.22))
			if _village_clear(p,0.82*size):
				places.append(Transform3D(turn.scaled(Vector3.ONE*size),p))
		for twig in CROWN_TWIGS:
			var tip: Vector3 = twig[2]
			var p := Vector3(side*tip.x,tip.y+0.10,tip.z)
			var size := rng.randf_range(1.06,1.36)
			var turn := Basis(Vector3.UP,rng.randf_range(-1.2,1.2))
			if _village_clear(p,0.82*size):
				places.append(Transform3D(turn.scaled(Vector3.ONE*size),p))
	for p: Vector3 in [Vector3(0.27,9.67,-40.81),Vector3(-0.25,11.66,-41.05),
			Vector3(0.40,13.45,-40.67)]:
		if _village_clear(p,1.10):
			places.append(Transform3D(Basis(Vector3.UP,rng.randf_range(-1.0,1.0)),p+Vector3.UP*0.10))
	var paint := ShaderMaterial.new()
	paint.shader = LEAF
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _cloud_mesh(paint)
	batch.instance_count = places.size()
	for i in places.size():
		batch.set_instance_transform(i,places[i])
	var clouds := MultiMeshInstance3D.new()
	clouds.name = "HighFloweringSprays"
	clouds.multimesh = batch
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(clouds)

func _root(points: Array[Vector3], thick: float) -> void:
	# Carry the previous cross-section around the bend to avoid a twist.
	var crosswise := Vector3.RIGHT
	var steps := 6 * (points.size() - 1)
	var start := _vertices
	for i in steps + 1:
		var index := mini(floori(i / 6.0), points.size() - 2)
		var t := i / 6.0 - index
		var a := points[index]
		var b := points[index + 1]
		var before := points[maxi(0, index - 1)]
		var after := points[mini(points.size() - 1, index + 2)]
		var p := a.cubic_interpolate(b, before, after, t)
		var tangent := (a.cubic_interpolate(b, before, after, t + 0.001) - p).normalized()
		if absf(crosswise.dot(tangent)) > 0.985:
			crosswise = Vector3.UP if absf(tangent.y) < 0.95 else Vector3.BACK
		var up := tangent.cross(crosswise).normalized()
		crosswise = up.cross(tangent)
		var fraction := float(i) / float(steps)
		for j in RIBS + 1:
			var u := float(j) / float(RIBS)
			var angle := u * TAU
			var section := 1.0 + 0.068 * cos(angle * 5.0 + fraction * 3.4) \
				+ 0.048 * cos(angle * 3.0 - fraction * 2.1)
			var axis := crosswise * cos(angle) + up * sin(angle)
			_wood.set_uv(Vector2(u * 2.0, fraction * 3.0))
			var shoulder := 0.26 + 0.74*smoothstep(0.0,0.16,fraction)
			_wood.add_vertex(p + axis * thick * section * (1.0 - 0.88 * fraction) * shoulder)
			_vertices += 1
			if i > 0 and j > 0:
				var k := start + i * (RIBS + 1) + j
				var prev := k - RIBS - 1
				for v: int in [prev - 1, k - 1, prev, prev, k - 1, k]:
					_wood.add_index(v)

func _honey(side: float) -> void:
	# The little pricks of light under the limbs are visible through the
	# arch before the player can see the entire trunk.
	var seed := SphereMesh.new()
	seed.radial_segments = 12
	seed.rings = 7
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("ffe09a")
	glow.emission_enabled = true
	glow.emission = Color("ffbb43")
	glow.emission_energy_multiplier = 1.35
	seed.material = glow
	# The western limb curves under the bridge before rising beside the loom.
	# Anchor the lamps inside that wood as well as on the eastern limb.
	var sites := [Vector3(3.31,5.98,-37.23),Vector3(3.72,5.99,-36.72),Vector3(4.03,6.15,-36.19),
		Vector3(4.43,6.38,-35.58),Vector3(4.94,6.67,-35.04)] if side > 0.0 else [
		Vector3(-3.20,5.94,-36.82),Vector3(-3.80,5.94,-36.65),Vector3(-4.65,5.92,-35.72),
		Vector3(-5.35,5.97,-35.22),Vector3(-6.22,6.03,-35.07)]
	for i in 5:
		var at: Vector3 = sites[i]
		var drop := at - Vector3.UP * (0.74 + 0.33 * sin(i * 2.41 + side))
		_root([at, at.lerp(drop, 0.73) + Vector3.RIGHT * 0.034, drop], 0.018)
		var bead := MeshInstance3D.new()
		bead.mesh = seed
		bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bead.position = drop - Vector3.UP * 0.09
		bead.scale = Vector3(0.153, 0.247, 0.153) * (0.9 + 0.16 * cos(i))
		add_child(bead)

func _lamp(at: Vector3, tint: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.light_specular = 0.22
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.61
	add_child(lamp)

func _seeds() -> void:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 6
	mesh.rings = 3
	var honey := StandardMaterial3D.new()
	honey.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	honey.albedo_color = Color("ffeaa1")
	mesh.material = honey
	_pollen.transform_format = MultiMesh.TRANSFORM_3D
	_pollen.mesh = mesh
	_pollen.instance_count = SEEDS
	var motes := MultiMeshInstance3D.new()
	motes.name = "DriftingPollen"
	motes.multimesh = _pollen
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(motes)

func set_hour(hour: float) -> void:
	if is_instance_valid(_village):
		_village.set_hour(hour)

func advance(delta: float) -> void:
	_time += delta
	if is_instance_valid(_village):
		_village.advance(delta)
	for i in SEEDS:
		var phase := i * 7.16 + _time * 0.64
		var p := Vector3(3.47 * sin(i * 2.41), 4.46 + 1.52 * sin(i * 4.2), -35.43 + 2.15 * cos(i * 2.3))
		p += Vector3(0.48 * cos(phase), 0.56 * sin(phase * 1.37), 0.25 * cos(phase * 0.47))
		var size := Vector3.ONE * (0.017 + 0.012 * sin(phase * 2.37))
		_pollen.set_instance_transform(i, Transform3D(Basis.from_scale(size), p))
