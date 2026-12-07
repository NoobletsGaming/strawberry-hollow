extends SceneTree

## Builds and saves res://levels/first_steps/blockout/grove_blockout.tscn with
## persisted Station_A..N markers, greybox sightline volumes, and walkable root
## collision so both runtime and generate_journal_map.gd read the exact layout.

const OUTPUT_SCENE := "res://levels/first_steps/blockout/grove_blockout.tscn"
const CONTROLLER_SCRIPT := preload("res://levels/first_steps/blockout/grove_blockout_controller.gd")

const STATIONS := {
	"Station_A": Vector3(-15.0, 2.0, 48.0),
	"Station_B": Vector3(-12.0, 3.0, 40.0),
	"Station_C": Vector3(-7.0, 3.5, 30.0),
	"Station_D": Vector3(3.0, 0.8, 24.0),
	"Station_E": Vector3(-5.0, 5.0, 13.0),
	"Station_F": Vector3(-20.0, 2.0, 16.0),
	"Station_G": Vector3(-23.0, 8.0, 1.0),
	"Station_H": Vector3(9.0, 0.4, 12.0),
	"Station_I": Vector3(14.0, 1.4, 0.0),
	"Station_J": Vector3(0.0, 2.0, -4.0),
	"Station_K": Vector3(-5.0, 3.0, -12.0),
	"Station_L": Vector3(1.0, 3.0, -17.0),
	"Station_M": Vector3(2.0, 1.5, -37.0),
	"Station_N": Vector3(24.0, 2.2, -12.0),
}

var _root: Node3D


func _initialize() -> void:
	call_deferred("_build")


func _build() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://levels/first_steps/blockout"))

	_root = CONTROLLER_SCRIPT.new() as Node3D
	_root.name = "GroveBlockout"

	var mat_bark := _mat(Color(0.39, 0.31, 0.24, 1.0), 0.90)
	var mat_bark_dark := _mat(Color(0.31, 0.25, 0.20, 1.0), 0.94)
	var mat_moss_top := _mat(Color(0.35, 0.48, 0.26, 1.0), 0.88)
	var mat_leaf := _mat(Color(0.28, 0.46, 0.24, 1.0), 0.82)
	var mat_canopy := _mat(Color(0.24, 0.38, 0.21, 1.0), 0.90)
	var mat_distant := _mat(Color(0.41, 0.45, 0.42, 1.0), 0.96)
	var mat_gauge_berry := _mat(Color(0.76, 0.16, 0.16, 1.0), 0.55)
	var mat_gauge_seed := _mat(Color(0.72, 0.59, 0.36, 1.0), 0.78)

	# 1. Station stakes
	var stations_node := _add_group("Stations")
	for station_name in STATIONS:
		var marker := Marker3D.new()
		marker.name = station_name
		marker.position = STATIONS[station_name]
		stations_node.add_child(marker)
		marker.owner = _root

	# 2. Scale gauges (hidden in neutral_mode)
	var gauges := _add_group("ScaleGauges")
	_add_sphere(gauges, "EyeBerryGauge", Vector3(-10.4, 3.85, 39.8), 0.38, mat_gauge_berry, false)
	_add_sphere(gauges, "TorsoSeedGauge", Vector3(-9.2, 3.74, 30.8), 0.24, mat_gauge_seed, false)

	# 3. Shelter proxy (A -> B)
	# Flank wall blocks direct sightline A(-15,48)->M(2,-37) while leaving A->B path open east of X=-13.8.
	# Canopy roof sits at Y >= 6.4 m (visual-only) so camera never jams at 1.9-3.7 m zoom.
	var shelter := _add_group("LeafShelterProxy")
	_add_box(shelter, "LeafCanopyRoof", Vector3(-13.8, 6.8, 44.5), Vector3(7.4, 0.35, 9.6), Vector3(-0.08, -0.32, 0.08), mat_leaf, false)
	_add_box(shelter, "LeafCurtainBack", Vector3(-19.8, 4.2, 51.2), Vector3(0.55, 4.4, 7.6), Vector3(0.0, 0.62, 0.12), mat_leaf, true)
	_add_box(shelter, "LeafCurlFlank", Vector3(-14.9, 4.2, 42.6), Vector3(5.6, 4.8, 0.70), Vector3(0.06, -0.26, 0.0), mat_leaf, true)

	# 4. Ancient Oak (M at (2, 1.5, -37)) — 40 H flared trial (~48 m base flare, 19 m core radius)
	var oak := _add_group("OldOakProxy")
	var oak_axis := Vector3(2.0, 1.5, -37.0)
	# Core barrel radius 17.5 m keeps L(1, -17) and K(-5, -12) with >= 2.5 m clear margin outside bark collision
	_add_cylinder(oak, "TrunkBarrel", oak_axis + Vector3(0.0, 28.0, 0.0), 14.0, 17.5, 56.0, mat_bark, true)
	# Flared outer buttresses on W/NW/E/NE sides for 40 H (48 m) silhouette without intruding into L/K
	_add_cylinder(oak, "ButtressFlareWest", oak_axis + Vector3(-12.5, 6.0, 4.5), 4.5, 10.5, 14.0, mat_bark, false)
	_add_cylinder(oak, "ButtressFlareEast", oak_axis + Vector3(13.0, 6.0, 5.0), 4.5, 10.5, 14.0, mat_bark, false)
	_add_cylinder(oak, "ButtressFlareNorth", oak_axis + Vector3(0.0, 7.0, -11.0), 6.0, 12.0, 16.0, mat_bark, false)
	# Divided asymmetric crown with open sky window visible from B
	_add_sphere(oak, "CrownLobeWest", oak_axis + Vector3(-14.0, 52.0, 4.0), 16.0, mat_canopy, false)
	_add_sphere(oak, "CrownLobeEast", oak_axis + Vector3(15.0, 50.0, 2.0), 15.0, mat_canopy, false)
	_add_sphere(oak, "CrownLobeNorth", oak_axis + Vector3(-1.0, 59.0, -10.0), 17.0, mat_canopy, false)
	# Long low east tassel limb extending from inside trunk out over I(14, 0), underside high & open (~9 m clear)
	_add_ramp_span(oak, "LowTasselLimb", Vector3(4.0, 16.0, -34.0), Vector3(16.5, 10.8, 1.5), 2.4, 2.0, mat_bark, false)

	# 5. Walk Root & Elevated Bridge (C -> E -> J)
	var walk_root := _add_group("WalkRootBridge")
	var bridge_pts: Array[Vector3] = [
		Vector3(-7.0, 3.50, 30.0),   # C flush on bank
		Vector3(-6.4, 4.18, 24.5),
		Vector3(-5.8, 4.68, 19.0),
		Vector3(-5.0, 5.00, 13.0),   # E crest (Y=5.0 over Y=0.9 floor -> 3.55 m underpass)
		Vector3(-3.8, 4.35, 7.5),
		Vector3(-2.0, 3.18, 1.8),
		Vector3(0.0, 2.00, -4.0),    # J flush on apron
	]
	_add_walkable_ribbon(walk_root, "CrestDeck", bridge_pts, 3.6, 0.55, mat_moss_top, mat_bark_dark)
	# Root origin tail tapering north from J/west side toward M without blocking J or K
	_add_ramp_span(walk_root, "BridgeOriginTail", Vector3(0.0, 2.0, -4.0), Vector3(-1.5, 2.8, -19.0), 2.8, 1.2, mat_bark, false)

	# 6. Sheltering Buttress framing K(-5, 3, -12) and L(1, 3, -17)
	var buttress := _add_group("ShelteringButtress")
	# West buttress stays west of K (-5, -12) and curves north to M; open exit stays clear on south & east
	_add_ramp_span(buttress, "ButtressArmWest", Vector3(-10.5, 3.6, -13.0), Vector3(-6.5, 5.2, -23.5), 3.4, 3.2, mat_bark, true)
	# East buttress frames L on its east side (X >= 5.5) leaving L(1, -17) and path to J completely open
	_add_ramp_span(buttress, "ButtressArmEast", Vector3(6.2, 3.2, -14.5), Vector3(8.5, 5.0, -24.5), 3.2, 3.0, mat_bark, true)
	# Raised flat moss-seat pad at K (-5, 3.0, -12) flush with terrain Y=3.0
	_add_cylinder(buttress, "MossSeatPadK", Vector3(-5.0, 2.82, -12.0), 2.4, 2.6, 0.36, mat_moss_top, true)

	# 7. Water Root (M -> I across east side without blocking H->I->J trail)
	var water_root := _add_group("WaterRootProxy")
	_add_ramp_span(water_root, "WaterRootUpper", Vector3(12.5, 3.4, -22.0), Vector3(17.5, 2.1, -6.0), 2.6, 1.4, mat_bark, true)
	_add_ramp_span(water_root, "WaterRootLower", Vector3(17.5, 2.1, -6.0), Vector3(16.8, 0.9, 6.0), 2.0, 1.0, mat_bark_dark, true)

	# 8. West Climb Spur (F -> G) & Walkable Return (G -> E)
	var west_spur := _add_group("WestClimbSpur")
	# Bark cliff body west of F(-20, 2, 16) rising to G(-23, 8, 1); F's dry east landing bowl remains clear
	_add_box(west_spur, "ClimbCliffMass", Vector3(-25.2, 4.9, 7.5), Vector3(5.8, 6.4, 15.0), Vector3(0.0, -0.18, 0.0), mat_bark_dark, true)
	_add_box(west_spur, "BalconyPadG", Vector3(-23.0, 7.6, 1.0), Vector3(6.8, 0.8, 6.8), Vector3.ZERO, mat_moss_top, true)
	# Smooth walkable ridge descending from G(-23, 8, 1) to bridge crest E(-5, 5, 13)
	var return_pts: Array[Vector3] = [
		Vector3(-21.0, 8.00, 2.3),
		Vector3(-15.5, 7.00, 6.0),
		Vector3(-10.0, 6.00, 9.6),
		Vector3(-5.0, 5.00, 13.0),
	]
	_add_walkable_ribbon(west_spur, "ReturnRidgeGtoE", return_pts, 3.2, 0.60, mat_moss_top, mat_bark)

	# 9. Distant perimeter trunks & convex screen beyond N
	var perimeter := _add_group("DistantTrunks")
	var far_trunks := [
		["FarTrunkNW", Vector3(-48.0, 16.0, -34.0), 4.2],
		["FarTrunkW", Vector3(-52.0, 16.0, 20.0), 3.8],
		["FarTrunkNE", Vector3(46.0, 16.0, -36.0), 4.4],
		["FarTrunkE", Vector3(52.0, 16.0, 18.0), 3.9],
		["ConvexScreenN", Vector3(31.0, 9.0, -25.0), 4.5],
	]
	for entry in far_trunks:
		_add_cylinder(perimeter, entry[0], entry[1], entry[2] * 0.85, entry[2], 34.0, mat_distant, false)

	var packed := PackedScene.new()
	var pack_err := packed.pack(_root)
	if pack_err != OK:
		push_error("Failed to pack GroveBlockout: %d" % pack_err)
		quit(1)
		return
	var save_err := ResourceSaver.save(packed, OUTPUT_SCENE)
	if save_err != OK:
		push_error("Failed to save %s: %d" % [OUTPUT_SCENE, save_err])
		quit(1)
		return
	print("Saved GroveBlockout scene to ", OUTPUT_SCENE)
	_root.free()
	quit(0)


func _add_group(group_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = group_name
	_root.add_child(n)
	n.owner = _root
	return n


func _mat(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m


func _add_box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, rot: Vector3, mat: Material, with_collision: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos
	mi.rotation = rot
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	mi.owner = _root
	if with_collision:
		var body := StaticBody3D.new()
		body.name = "Col"
		var col := CollisionShape3D.new()
		col.name = "Shape"
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
		mi.add_child(body)
		body.owner = _root
		col.owner = _root


func _add_sphere(parent: Node3D, node_name: String, pos: Vector3, radius: float, mat: Material, with_collision: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 18
	mesh.rings = 10
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	mi.owner = _root
	if with_collision:
		var body := StaticBody3D.new()
		body.name = "Col"
		var col := CollisionShape3D.new()
		col.name = "Shape"
		var shape := SphereShape3D.new()
		shape.radius = radius
		col.shape = shape
		body.add_child(col)
		mi.add_child(body)
		body.owner = _root
		col.owner = _root


func _add_cylinder(parent: Node3D, node_name: String, pos: Vector3, top_r: float, bot_r: float, height: float, mat: Material, with_collision: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bot_r
	mesh.height = height
	mesh.radial_segments = 24
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	mi.owner = _root
	if with_collision:
		var body := StaticBody3D.new()
		body.name = "Col"
		var col := CollisionShape3D.new()
		col.name = "Shape"
		var shape := CylinderShape3D.new()
		shape.radius = bot_r
		shape.height = height
		col.shape = shape
		body.add_child(col)
		mi.add_child(body)
		body.owner = _root
		col.owner = _root


func _add_ramp_span(parent: Node3D, node_name: String, p_a: Vector3, p_b: Vector3, width: float, thickness: float, mat: Material, with_collision: bool) -> void:
	var delta := p_b - p_a
	var span_len := delta.length()
	var mid := (p_a + p_b) * 0.5 - Vector3(0.0, thickness * 0.5, 0.0)
	var dir := delta.normalized()
	var up := Vector3.UP
	var right := dir.cross(up).normalized()
	var true_up := right.cross(dir).normalized()
	var basis := Basis(right, true_up, -dir).orthonormalized()

	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.transform = Transform3D(basis, mid)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, thickness, span_len + 0.35)
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	mi.owner = _root
	if with_collision:
		var body := StaticBody3D.new()
		body.name = "Col"
		var col := CollisionShape3D.new()
		col.name = "Shape"
		var shape := BoxShape3D.new()
		shape.size = Vector3(width, thickness, span_len + 0.35)
		col.shape = shape
		body.add_child(col)
		mi.add_child(body)
		body.owner = _root
		col.owner = _root


func _add_walkable_ribbon(parent: Node3D, prefix: String, pts: Array[Vector3], width: float, thickness: float, mat_top: Material, mat_soffit: Material) -> void:
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		_add_ramp_span(parent, "%s_Seg%d" % [prefix, i], a, b, width, thickness * 0.35, mat_top, true)
		_add_ramp_span(parent, "%s_Soffit%d" % [prefix, i], a - Vector3(0.0, thickness * 0.35, 0.0), b - Vector3(0.0, thickness * 0.35, 0.0), width * 0.88, thickness * 0.65, mat_soffit, true)
