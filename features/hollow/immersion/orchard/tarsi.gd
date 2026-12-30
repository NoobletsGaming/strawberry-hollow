extends Node3D
## Six jointed tarsi. The shared mesh contains three poses in thorax space.
## Its two shape deltas and two normal fields are blended by one instance
## uniform. The toes stay on the flower during a sip.

const SHADER_CODE := """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

instance uniform vec4 gesture = vec4(0.0);

void vertex() {
	float air = gesture.x;
	float sip = gesture.y * (1.0 - air);
	VERTEX += CUSTOM0.xyz * air + CUSTOM1.xyz * sip;
	NORMAL = normalize(NORMAL * (1.0 - air - sip) + CUSTOM2.xyz * air + CUSTOM3.xyz * sip);
	// A small alternating beat belongs to the airborne tips only.
	VERTEX.x += 0.0016 * UV.x * UV.y * gesture.z * sign(VERTEX.x);
	VERTEX.z += 0.0025 * UV.x * UV.y * gesture.w;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.52;
	SPECULAR = 0.32;
}
"""

const RADIUS := 0.081
const SOLE_Y := -0.081
const DIRECTIONS := [Vector3(0.6402, 0.0, -0.7682), Vector3(0.9992, 0.0, 0.0400),
	Vector3(0.6999, 0.0, 0.7142)]
const ROOT_Z := [-0.037, -0.002, 0.035]
const SHAFT_RADII := [0.0065, 0.0068, 0.0064, 0.0054, 0.0041, 0.0038,
	0.0037, 0.0033, 0.0026, 0.0022, 0.0020]
const SHAFT_TONES := ["51291b", "754024", "94552b", "98582b", "6a351c", "a96931",
	"78401f", "975527", "63351b", "a16630", "7f4822"]
const CLAW_RADII := [0.0013, 0.0012, 0.0009, 0.00055, 0.00017]
const CLAW_TONES := ["75401d", "a76b2b", "c48b3e", "975623", "75401d"]

static var _shared_mesh: ArrayMesh
static var _shared_material: ShaderMaterial
var _surface: MeshInstance3D
var _motion := Vector4.ZERO


## The root is the centre of the thorax. The +Y side faces the sky.
func setup() -> void:
	if _surface != null:
		return
	if not _shared_mesh:
		_shared_mesh = _make_mesh()
	if not _shared_material:
		var shader := Shader.new()
		shader.code = SHADER_CODE
		_shared_material = ShaderMaterial.new()
		_shared_material.shader = shader
	_surface = MeshInstance3D.new()
	_surface.name = "SixTarsi"
	_surface.mesh = _shared_mesh
	_surface.material_override = _shared_material
	_surface.extra_cull_margin = 0.012
	_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_surface)
	_surface.set_instance_shader_parameter(&"gesture", _motion)


## Phase is in radians. Air folds the legs under the thorax. Sip bends the
## knees while keeping all six toes planted. Neither parameter moves the body.
func pose(phase: float, air: float, sip: float) -> void:
	var a := clampf(air, 0.0, 1.0) if is_finite(air) else 0.0
	var s := clampf(sip, 0.0, 1.0) if is_finite(sip) else 0.0
	var p := fposmod(phase, TAU) if is_finite(phase) else 0.0
	var next := Vector4(a, s, sin(p)*a, cos(p)*a)
	if next == _motion:
		return
	_motion = next
	if _surface:
		_surface.set_instance_shader_parameter(&"gesture", _motion)


## Paths share their joints in every pose. Mode 0 is planted, 1 is folded
## in flight, and 2 braces the forelegs as the head reaches the flower.
static func _leg_path(side: float, leg: int, mode: int) -> PackedVector3Array:
	var d: Vector3 = DIRECTIONS[leg].normalized()
	d.x *= side
	var root := Vector3(side*0.021, -0.021, ROOT_Z[leg])
	var knee := d*0.074
	knee.y = -0.033 + (0.002 if leg == 0 else 0.0)
	var ankle := d*0.064
	ankle.y = -0.064
	var pad := d*0.074
	pad.y = -0.0775
	if mode == 1:
		knee = d*0.058
		knee.y = -0.033
		ankle = d*0.046 + Vector3(0.0, -0.047, 0.010)
		pad = d*0.048 + Vector3(0.0, -0.053, 0.014)
	elif mode == 2:
		if leg == 0:
			knee += Vector3(side*0.001, 0.004, -0.008)
			ankle += Vector3(0.0, 0.002, -0.004)
		elif leg == 1:
			knee += Vector3(side*0.002, -0.002, 0.0)
		else:
			knee += Vector3(side*0.002, -0.003, 0.002)
	# Round the knee with a quadratic arc. Its tangents join the femur
	# and tibia without pinching the inside of the bend.
	var pre := knee.lerp(root, 0.30)
	var post := knee.lerp(ankle, 0.32)
	var path := PackedVector3Array([
		root,
		root.lerp(pre, 0.33),
		root.lerp(pre, 0.67) + Vector3.UP*0.001,
		pre,
		pre.lerp(knee, 0.25).lerp(knee.lerp(post, 0.25), 0.25),
		pre.lerp(knee, 0.50).lerp(knee.lerp(post, 0.50), 0.50),
		pre.lerp(knee, 0.75).lerp(knee.lerp(post, 0.75), 0.75),
		post,
		ankle,
		ankle.lerp(pad, 0.55),
		pad,
	])
	return path


## Two gently hooked claws finish each tarsus. Their tips touch the same
## plane at a radial distance of 0.081 in the planted and sipping poses.
static func _claw_path(side: float, leg: int, mode: int, hand: float) -> PackedVector3Array:
	var d: Vector3 = DIRECTIONS[leg].normalized()
	d.x *= side
	var lateral := Vector3(-d.z, 0.0, d.x)
	var pad := _leg_path(side, leg, mode)[-1]
	var tip := d*RADIUS + lateral*(hand*0.0007)
	tip.y = SOLE_Y
	if mode == 1:
		tip = pad + d*0.004 + lateral*(hand*0.0007) + Vector3.DOWN*0.002
	var start := pad + lateral*(hand*0.0008)
	return PackedVector3Array([
		start,
		start.lerp(tip, 0.27) + Vector3.UP*0.0018 + lateral*(hand*0.0011),
		start.lerp(tip, 0.57) + Vector3.UP*0.0017 + lateral*(hand*0.0014),
		start.lerp(tip, 0.84) + Vector3.UP*0.0008 + lateral*(hand*0.0008),
		tip,
	])


## Mesh construction only. The three pose frames are sampled once.
class TarsusMeshData:
	extends RefCounted
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	var air_delta := PackedFloat32Array()
	var sip_delta := PackedFloat32Array()
	var air_normal := PackedFloat32Array()
	var sip_normal := PackedFloat32Array()

	func vertex(points: Array, dirs: Array, colour: Color, flex: float, beat: float) -> int:
		var index := vertices.size()
		var rest: Vector3 = points[0]
		vertices.append(rest)
		normals.append(dirs[0])
		colours.append(colour)
		uv.append(Vector2(flex, beat))
		for mode in [1, 2]:
			var delta: Vector3 = points[mode] - rest
			var normal: Vector3 = dirs[mode]
			var dest: PackedFloat32Array = air_delta if mode == 1 else sip_delta
			var ndest: PackedFloat32Array = air_normal if mode == 1 else sip_normal
			dest.append(delta.x)
			dest.append(delta.y)
			dest.append(delta.z)
			ndest.append(normal.x)
			ndest.append(normal.y)
			ndest.append(normal.z)
			if mode == 1:
				air_delta = dest
				air_normal = ndest
			else:
				sip_delta = dest
				sip_normal = ndest
		return index

	func frames(path: PackedVector3Array) -> Array:
		var result := []
		var u := Vector3.ZERO
		for i in path.size():
			var tangent := (path[mini(i+1, path.size()-1)] - path[maxi(0, i-1)]).normalized()
			if i == 0:
				u = tangent.cross(Vector3.BACK).normalized()
				if u.length_squared() < 0.1:
					u = tangent.cross(Vector3.RIGHT).normalized()
			else:
				u = (u - tangent*u.dot(tangent)).normalized()
			var v := u.cross(tangent).normalized()
			result.append([u, v, tangent])
		return result

	func tube(paths: Array, radii: Array, tones: Array, sides: int, oval: float,
			flex_from: float, flex_to: float, beat: float) -> void:
		var first := vertices.size()
		var bases := []
		for path in paths:
			bases.append(frames(path))
		var count: int = paths[0].size()
		for i in count:
			var t := float(i)/float(count-1)
			for j in sides:
				var angle := TAU*float(j)/float(sides)
				var c := cos(angle)
				var s := sin(angle)
				var points := []
				var dirs := []
				for mode in 3:
					var path: PackedVector3Array = paths[mode]
					var u: Vector3 = bases[mode][i][0]
					var v: Vector3 = bases[mode][i][1]
					var tangent: Vector3 = bases[mode][i][2]
					var prev := maxi(0, i-1)
					var next := mini(count-1, i+1)
					var slope := (float(radii[next])-float(radii[prev])) / maxf(0.00001, path[next].distance_to(path[prev]))
					var radial := u*c + v*s*oval
					points.append(path[i] + radial*float(radii[i]))
					dirs.append((u*c + v*s/oval - tangent*clampf(slope, -0.8, 0.8)).normalized())
				var rest_normal: Vector3 = dirs[0]
				var light := clampf(rest_normal.y*0.5 + 0.5, 0.0, 1.0)
				var colour := Color(str(tones[i])).lerp(Color("d49848"), 0.12*light*light).srgb_to_linear()
				vertex(points, dirs, colour, lerpf(flex_from, flex_to, t), beat)
		for i in count-1:
			for j in sides:
				var a := first + i*sides + j
				var b := first + i*sides + (j+1)%sides
				indices.append_array(PackedInt32Array([a, b, b+sides, a, b+sides, a+sides]))
		# Cap both ends. Most caps are buried in the preceding joint.
		for end in 2:
			var i := 0 if end == 0 else count-1
			var points := []
			var dirs := []
			for mode in 3:
				var path: PackedVector3Array = paths[mode]
				var tangent: Vector3 = bases[mode][i][2]
				points.append(path[i])
				dirs.append(-tangent if end == 0 else tangent)
			var cap := vertex(points, dirs, Color(str(tones[i])).srgb_to_linear(), flex_from if end == 0 else flex_to, beat)
			for j in sides:
				var a := first + i*sides + j
				var b := first + i*sides + (j+1)%sides
				indices.append_array(PackedInt32Array([cap, b, a] if end == 0 else [cap, a, b]))

	func finish() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = indices
		arrays[Mesh.ARRAY_CUSTOM0] = air_delta
		arrays[Mesh.ARRAY_CUSTOM1] = sip_delta
		arrays[Mesh.ARRAY_CUSTOM2] = air_normal
		arrays[Mesh.ARRAY_CUSTOM3] = sip_normal
		var flags := (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
			| (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) \
			| (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT) \
			| (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		return mesh


static func _make_mesh() -> ArrayMesh:
	var data := TarsusMeshData.new()
	for side: float in [-1.0, 1.0]:
		for leg in 3:
			var beat := 1.0 if (leg + (1 if side < 0.0 else 0))%2 == 0 else -1.0
			var paths := []
			for mode in 3:
				paths.append(_leg_path(side, leg, mode))
			data.tube(paths, SHAFT_RADII, SHAFT_TONES, 6, 0.86, 0.0, 0.89, beat)
			for hand: float in [-1.0, 1.0]:
				var claws := []
				for mode in 3:
					claws.append(_claw_path(side, leg, mode, hand))
				data.tube(claws, CLAW_RADII, CLAW_TONES, 4, 1.0, 0.89, 1.0, beat)
			# One short, swept bristle on each tibia catches the warm rim.
			var bristles := []
			for mode in 3:
				var path: PackedVector3Array = paths[mode]
				var start := path[7] + Vector3.UP*0.0020
				bristles.append(PackedVector3Array([start,
					start + Vector3(side*0.0018, 0.0038, 0.0017),
					start + Vector3(side*0.0038, 0.0057, 0.0040)]))
			data.tube(bristles, [0.00065, 0.00042, 0.00010],
				["845027", "b67b35", "c48d42"], 3, 1.0, 0.56, 0.70, beat)
	return data.finish()
