extends Node3D
## A clump up against the camera keeps the original 5 by 3 blades.
## At branch distance, sample six triangles around the midrib. At skyline
## distance use just the two wings. The same points, pigments, normals
## and wind coordinates are taken from the tree that is changing tier.
## Render one tier per bed. The stems, wind and transforms never move.
const SILHOUETTE := [1,6,8,13]
const FOLD := [1,3,5,7,9,11,13]
const FLAT_TRIS := [0,2,1,1,2,3]
const FOLD_TRIS := [0,2,3,0,3,1,1,3,4,3,5,4,3,2,5,4,5,6]
var _beds := []
var _last_eye := Vector3.INF
var _last_zoom := .0

static func _subset(source: Mesh, twigs: bool, faraway: bool) -> ArrayMesh:
	var base := source.surface_get_arrays(0)
	var pos: PackedVector3Array = base[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = base[Mesh.ARRAY_NORMAL]
	var tex: PackedVector2Array = base[Mesh.ARRAY_TEX_UV]
	var colors: PackedColorArray = base[Mesh.ARRAY_COLOR]
	var points := PackedVector3Array()
	var axes := PackedVector3Array()
	var coords := PackedVector2Array()
	var pigment := PackedColorArray()
	var indices := PackedInt32Array()
	var order := SILHOUETTE if faraway else FOLD
	var tris := FLAT_TRIS if faraway else FOLD_TRIS
	var stride := 132 if twigs else 15
	assert(pos.size() == (24*132 if twigs else 144*15))
	for sprig in range(0,pos.size(),stride):
		# A dark ribbon joins each of the eight leaves to its neighbour.
		if twigs and not faraway:
			var stem := points.size()
			for v in [0,2,4,6,8,10]:
				points.append(pos[sprig+v])
				axes.append(normals[sprig+v])
				coords.append(tex[sprig+v])
				pigment.append(colors[sprig+v])
			for index in [0,1,2,2,1,3,2,3,4,4,3,5]:
				indices.append(stem+index)
		var start := sprig+(12 if twigs else 0)
		for first in range(start,sprig+stride,15):
			var j := points.size()
			for vertex in order:
				var k: int = first+vertex
				var p := pos[k]
				# Preserve projected leaf area as the silhouette loses lobes.
				if faraway and (vertex == 6 or vertex == 8):
					p += (p-pos[first+7])*.245
				points.append(p)
				axes.append(normals[k])
				coords.append(tex[k])
				pigment.append(colors[k])
			for t in range(0,tris.size(),3):
				indices.append(j+tris[t])
				indices.append(j+tris[t+(1 if twigs else 2)])
				indices.append(j+tris[t+(2 if twigs else 1)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = axes
	arrays[Mesh.ARRAY_COLOR] = pigment
	arrays[Mesh.ARRAY_TEX_UV] = coords
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0,source.surface_get_material(0))
	return mesh

func plant(wood: Node3D) -> void:
	name = "CrownDistance"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var groups := {}
	for plant in wood.get_children():
		if not plant is MultiMeshInstance3D or not plant.multimesh:
			continue
		var mesh: Mesh = plant.multimesh.mesh
		if not mesh or not mesh.has_meta(&"cluster"):
			continue
		if not groups.has(mesh):
			var woody := bool(mesh.get_meta(&"cluster"))
			groups[mesh] = [mesh,_subset(mesh,woody,false),_subset(mesh,woody,true)]
		var bounds: AABB = plant.transform*plant.get_aabb()
		var shadow: int = plant.cast_shadow
		_beds.append([plant,groups[mesh],bounds.position,bounds.end,-1,shadow])
	wood.add_child(self)
	_process(0.)

func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var eye := to_local(camera.global_position)
	var zoom := clampf(.63/tan(deg_to_rad(camera.fov)*.5),.65,2.)
	if absf(zoom-_last_zoom) < .03 and eye.distance_squared_to(_last_eye) < .16:
		return
	_last_eye = eye
	_last_zoom = zoom
	for bed in _beds:
		var closest := eye.clamp(bed[2],bed[3])
		var distance := eye.distance_squared_to(closest)/(zoom*zoom)
		var old: int = bed[4]
		var inner := 17.7 if old==0 else 12.25
		var limit := 126.6 if old<2 else 96.04
		var choice := 0 if distance<inner else (1 if distance<limit else 2)
		if old == choice:
			continue
		bed[4] = choice
		var patch: MultiMeshInstance3D = bed[0]
		patch.multimesh.mesh = bed[1][choice]
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if choice==2 else bed[5]
