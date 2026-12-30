extends Node3D
## Quiet, collision-free dressing at the two raft approaches. Mount at the
## glen origin. The tied reeds lie outside the moving hull's entire envelope.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const LANE := preload("res://features/hollow/glen/land/raft_lane.gd")
const STREAM := preload("res://features/hollow/glen/land/stream_dressing.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const REEDS := preload("res://features/hollow/glen/land/reed_bank.gd")
const GROUND := preload("res://features/hollow/glen/land/ground.gd")
const TURF := preload("res://features/hollow/glen/land/reach_turf.gdshader")
const CONTACT := preload("res://features/hollow/glen/contact.gdshader")
const MOOR_Z := [-32.62, -35.98]

var _built := false
var _season := 0
var _turf: ShaderMaterial
var _paint: StandardMaterial3D

## Frames and targets are in the same route space as the raft lane. No new
## walking surfaces, collision shapes, interaction state or processing exist.
static func approach_pose(index: int) -> Transform3D:
	return LANE.shore_pose(index)

static func _anchor(index: int) -> Vector3:
	return REEDS.root_point(index)

## The tied knot is a focus for the little landing, and the free end is a
## visible mooring point. Neither crosses the hull's path.
static func focus_pose(index: int) -> Transform3D:
	var i := clampi(index, 0, 1)
	var at := REEDS.tie_point(i) + Vector3.UP * 0.035
	var toward := LANE.position(float(i)) - at
	return Transform3D(Basis.looking_at(toward.normalized(), Vector3.UP), at)

static func mooring_point(index: int) -> Vector3:
	var i := clampi(index, 0, 1)
	var z := float(MOOR_Z[i])
	var side := float(LANE.SHORE_SIDE[i])
	return Vector3(MAP.stream_x(z) + side * (MAP.stream_width(z) + 0.08), MAP.water_y(z) + 0.09, z)

func setup() -> void:
	if _built:
		return
	_built = true
	var s := SCULPT.new()
	var worn := SCULPT.Surface.new()
	var fibres := SCULPT.Surface.new()
	var shade := SCULPT.Surface.new()
	for i in 2:
		_worn_shore(worn, i)
	REEDS.build(s, worn, fibres, shade)
	_turf = ShaderMaterial.new()
	_turf.shader = TURF
	_paint = StandardMaterial3D.new()
	_paint.vertex_color_use_as_albedo = true
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_paint.roughness = 0.83
	var contact := ShaderMaterial.new()
	contact.shader = CONTACT
	contact.set_shader_parameter("resin", Color(0.11, 0.075, 0.025, 0.35))
	_mesh(worn.finish(_turf), "MossAndShore")
	_mesh(s.herbs.finish(_paint), "ReedsAndBankPlants")
	var detail := _mesh(fibres.finish(_paint), "MossFibreDetail")
	detail.visibility_range_end = 18.0
	detail.visibility_range_end_margin = 3.0
	detail.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	_mesh(shade.finish(contact), "SoftContacts")
	set_season(_season)

func set_season(season: int) -> void:
	_season = clampi(season, 0, 3)
	if _turf == null:
		return
	_turf.set_shader_parameter("season_tint", GROUND.SEASONS[_season])
	if _paint != null:
		var tint: Vector3 = GROUND.SEASONS[_season]
		_paint.albedo_color = Color(tint.x, tint.y, tint.z)

func _mesh(mesh: Mesh, label: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

## A bent, tapered trace follows the real bank. Its perimeter sinks into the
## existing terrain and its colour matches the underlying turf at the seam.
func _worn_shore(out: SCULPT.Surface, index: int) -> void:
	var side := float(LANE.SHORE_SIDE[index])
	var centre_z := float(LANE.SHORE_Z[index])
	var drift := 0.52 if index == 0 else -0.60
	var last := -1
	const ROWS := 20
	const COLS := 12
	for row in ROWS + 1:
		var t := float(row) / ROWS
		var z0 := centre_z + drift * smoothstep(0.12, 1.0, t)
		var width := (0.018 + 0.32 * pow(maxf(0.0, sin(PI * t)), 0.70))
		width *= 1.0 + 0.12 * sin(13.0 * t + float(index) * 2.1)
		var start := out.count
		for col in COLS + 1:
			var u := 2.0 * float(col) / COLS - 1.0
			var z := z0 + width * u
			var x := MAP.stream_x(z) + side * (MAP.stream_width(z) + lerpf(0.62, 1.94, t))
			var p := Vector2(x, z)
			var fade := smoothstep(0.0, 0.13, t) * (1.0 - smoothstep(0.64, 1.0, t))
			fade *= 1.0 - smoothstep(0.40, 1.0, absf(u))
			var y := STREAM._ground_y(p) + lerpf(-0.018, 0.009, fade)
			var wear := STREAM._wear(p)
			wear = lerpf(wear, maxf(wear, 0.86), fade)
			out.vertex(Vector3(x, y, z), Vector2(wear, t))
		if last >= 0:
			for col in COLS:
				if side > 0.0:
					out.quad(last + col + 1, start + col + 1, start + col, last + col)
				else:
					out.quad(last + col, start + col, start + col + 1, last + col + 1)
		last = start
