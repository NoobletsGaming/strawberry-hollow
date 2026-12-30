extends RefCounted
## Let the cottage walls and ceilings shade the rooms. Window light and the
## small interior fixtures then keep their own direction and colour.

const OAK := """shader_type spatial;
varying vec3 point;
uniform vec3 dye : source_color;
uniform float floor_level = -1.0;
void vertex() { point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// The grain runs along the boards, with a small, slow change in direction.
	float crossgrain = point.z + 0.017 * sin(point.x * 2.1 + point.z * 3.4)
		+ 0.004 * sin(point.x * 5.8 - point.z * 1.7);
	if (floor_level < 0.0) {
		// Curved grain on the cut faces of the small tables.
		crossgrain += 0.042 * sin(point.x * 3.4 + point.z * 0.8);
	}
	float ribbon = sin(crossgrain * 59.0 + 1.7 * sin(point.x * 1.3 + point.z * 3.0));
	float pores = pow(0.5 + 0.5 * sin(crossgrain * 173.0 + 1.2 * sin(point.x * 4.0)), 8.0);
	float fine = sin(crossgrain * 480.0 + 0.7 * sin(point.x * 7.0));
	float detail = 1.0 - smoothstep(0.002, 0.012, fwidth(crossgrain));
	float shade = 1.0;
	if (floor_level >= 0.0) {
		float wall = min(5.0 - abs(point.x), min(-point.z, 8.0 + point.z));
		shade *= mix(0.76, 1.0, smoothstep(0.015, 0.42, wall));
		if (floor_level > 0.5 && point.x > 0.55 && point.z > -3.25) {
			float partition = min(abs(point.x - 0.65), abs(point.z + 3.22));
			shade *= mix(0.83, 1.0, smoothstep(0.02, 0.34, partition));
		} else if (floor_level < 0.5) {
			vec2 sofa = (point.xz - vec2(-2.60, -3.25)) / vec2(0.72, 1.30);
			vec2 table = (point.xz - vec2(2.55, -4.95)) / vec2(0.98, 0.91);
			shade *= mix(0.82, 1.0, smoothstep(0.55, 1.30, length(sofa)));
			shade *= mix(0.90, 1.0, smoothstep(0.55, 1.30, length(table)));
		}
	}
	float grey = dot(dye, vec3(0.2126, 0.7152, 0.0722));
	vec3 wood = mix(dye, vec3(grey), 0.18) * 0.82;
	ALBEDO = wood * shade * (0.98 + 0.021 * ribbon - 0.030 * pores * detail + 0.018 * fine * detail);
	ROUGHNESS = 0.78;
}
"""

static func setup(house: Node3D) -> void:
	if not is_instance_valid(house):
		return
	var finishes := house.get_node_or_null("InteriorFinish") as Node3D
	if not finishes:
		return
	for name: String in ["GroundCeiling", "WestSoffit", "EastSoffit", "UpperCeiling"]:
		var ceiling := finishes.get_node_or_null(name) as MeshInstance3D
		if ceiling:
			ceiling.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	var walls := house.get_node_or_null("WallFinishes") as Node3D
	if walls:
		# These thin wall panels leave the door and window openings clear.
		for node: Node in walls.get_children():
			var panel := node as MeshInstance3D
			if panel and str(panel.name).begins_with("Paper"):
				panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	for name: String in ["LoungeWindow", "KitchenWindow", "BedroomWindow"]:
		var window := finishes.get_node_or_null(name) as SpotLight3D
		if window:
			window.shadow_enabled = true
			window.light_color = Color("fff0d9")
	# The bedroom's light crosses the empty floor beside the bed and box.
	var bedroom := finishes.get_node_or_null("BedroomWindow") as SpotLight3D
	if bedroom:
		bedroom.position = Vector3(4.78, 5.06, -1.86)
		bedroom.look_at(house.to_global(Vector3(3.72, 3.02, -1.55)), Vector3.UP)
		bedroom.spot_angle = 34.0
		bedroom.spot_range = 4.2
		bedroom.light_energy = 0.85
	for setting: Array in [["DiningLight", 0.38], ["LoungeLight", 0.48], ["LandingLight", 0.42]]:
		var light := finishes.get_node_or_null(setting[0]) as SpotLight3D
		if light:
			light.light_color = Color("ffdfb5")
			light.light_energy = setting[1]
	var oak := Shader.new()
	oak.code = OAK
	# Surfaces that share an imported finish also share the local replacement.
	var finishes_by_level: Dictionary = {}
	for item: Array in [["Shell/floor_ground", 0.0], ["UpperFloor/floor_upper", 1.0],
			["UpperFloor/floor_east", 1.0], ["UpperFloor/floor_west", 1.0],
			["CommonRooms/dining_table", -1.0]]:
		var root := house.get_node_or_null(item[0]) as Node3D
		if root:
			var level: float = item[1]
			var cache: Dictionary = finishes_by_level.get(level, {})
			_finish_oak(root, oak, level, cache)
			finishes_by_level[level] = cache

static func _finish_oak(root: Node3D, shader: Shader, level: float, cache: Dictionary) -> void:
	for child: Node in root.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if not part or not part.mesh:
			continue
		for surface in part.mesh.get_surface_count():
			var source := part.get_active_material(surface) as StandardMaterial3D
			if not source:
				continue
			var finish: ShaderMaterial = cache.get(source)
			if not finish:
				finish = ShaderMaterial.new()
				finish.shader = shader
				finish.set_shader_parameter("dye", source.albedo_color)
				finish.set_shader_parameter("floor_level", level)
				cache[source] = finish
			part.set_surface_override_material(surface, finish)
